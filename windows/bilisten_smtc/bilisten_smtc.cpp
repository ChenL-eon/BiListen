// 阶段 9B：BiListen Windows SMTC（System Media Transport Controls）原生桥接 DLL。
//
// 设计要点：
// 1. 通过官方 ISystemMediaTransportControlsInterop::GetForWindow 绑定 BiListen 主窗口 HWND
//    （桌面 Win32 窗口无 UWP CoreWindow，不可直接用 GetForCurrentView）。
// 2. 专用 STA 工作线程负责创建与操作全部 WinRT 对象，并运行标准消息泵；
//    Dart 通过 dart:ffi 调用本 DLL 的纯 C 导出函数时绝不跨线程执行 WinRT 调用：
//    - 下行指令（元数据/播放状态/进度）拷贝参数后投递到无锁保护的 mutex 队列，立即返回，不卡 UI；
//    - 上行事件（按键/拖动进度条/初始化结果）由 WinRT 回调只写入内存事件队列，
//      由 Dart 侧 Timer 周期性调用 bilisten_smtc_poll_event 主动拉取。
//      因此绝不存在「非 Dart 线程触发 FFI 回调导致崩溃」的风险。
// 3. bilisten_smtc_stop() 幂等 join 工作线程、注销全部事件订阅、关闭 SMTC 面板并释放 COM，
//    随 App 退出彻底清理，无孤儿线程与残留媒体会话。

#include <windows.h>
#include <objbase.h>
#include <roapi.h>
#include <winstring.h>
#include <unknwn.h>
#include <SystemMediaTransportControlsInterop.h>

#include <winrt/base.h>
#include <winrt/Windows.Foundation.h>
#include <winrt/Windows.Media.h>
#include <winrt/Windows.Storage.h>
#include <winrt/Windows.Storage.Streams.h>

#include <atomic>
#include <chrono>
#include <cstdint>
#include <cstring>
#include <deque>
#include <functional>
#include <mutex>
#include <string>
#include <thread>
#include <vector>

namespace {

namespace wf = winrt::Windows::Foundation;
namespace wm = winrt::Windows::Media;
namespace wss = winrt::Windows::Storage::Streams;
namespace wst = winrt::Windows::Storage;

constexpr uint32_t kDllExport = 1;
// 事件队列最大容量保护（防止极端连点堆积内存）。
constexpr size_t kMaxPendingEvents = 256;
// 任务队列最大容量保护。
constexpr size_t kMaxPendingTasks = 256;

// 上行事件编码（与 Dart smtc_bridge.dart 严格一一对应）：
// 0 = 队列空（poll 返回值专用，不入队）
// 1 = Play（SMTC Play 按钮）
// 2 = Pause（SMTC Pause 按钮）
// 3 = Next（SMTC Next 按钮）
// 4 = Previous（SMTC Previous 按钮）
// 5 = Stop（SMTC Stop 按钮）
// 6 = Seek 请求（value = 目标位置毫秒）
// 7 = 初始化结果（value = 0 成功；非 0 为 HRESULT 错误码）
struct PendingEvent {
  int32_t code;
  int64_t value;
};

std::wstring Utf8ToWide(const char* utf8) {
  if (utf8 == nullptr || *utf8 == '\0') return L"";
  int len = MultiByteToWideChar(CP_UTF8, MB_ERR_INVALID_CHARS, utf8, -1, nullptr, 0);
  DWORD flags = MB_ERR_INVALID_CHARS;
  if (len <= 0) {
    flags = 0;
    len = MultiByteToWideChar(CP_UTF8, flags, utf8, -1, nullptr, 0);
  }
  if (len <= 0) return L"";
  std::wstring out(static_cast<size_t>(len - 1), L'\0');
  MultiByteToWideChar(CP_UTF8, flags, utf8, -1, out.data(), len);
  return out;
}

winrt::hstring ToHStringSafe(const char* utf8, size_t maxChars) {
  std::wstring w = Utf8ToWide(utf8);
  if (w.size() > maxChars) w.resize(maxChars);
  return winrt::hstring(w);
}

wf::TimeSpan MsToTimeSpan(int64_t ms) {
  if (ms < 0) ms = 0;
  return std::chrono::duration_cast<wf::TimeSpan>(std::chrono::milliseconds(ms));
}

class SmtcHost {
 public:
  static SmtcHost& Instance() {
    static SmtcHost instance;
    return instance;
  }

  bool Start(int64_t hwnd) {
    std::lock_guard<std::mutex> lock(mutex_);
    if (running_) {
      // 已在运行：若面板曾被 set_enabled(false) 关闭，补发一次开启任务。
      EnqueueTaskLocked([this]() { ApplyEnabledLocked(true); });
      return true;
    }
    if (hwnd <= 0) return false;

    wake_event_ = CreateEventW(nullptr, TRUE, FALSE, nullptr);
    if (wake_event_ == nullptr) return false;

    stop_requested_.store(false);
    running_ = true;
    worker_ = std::thread(&SmtcHost::WorkerMain, this, reinterpret_cast<HWND>(hwnd));
    return true;
  }

  void SetEnabled(bool enabled) {
    std::lock_guard<std::mutex> lock(mutex_);
    EnqueueTaskLocked([this, enabled]() { ApplyEnabledLocked(enabled); });
  }

  void SetMetadata(const char* title,
                   const char* artist,
                   const char* coverUrl,
                   int64_t durationMs,
                   bool canNext,
                   bool canPrevious,
                   const char* coverPath) {
    std::string t(title != nullptr ? title : "");
    std::string a(artist != nullptr ? artist : "");
    std::string c(coverUrl != nullptr ? coverUrl : "");
    std::string p(coverPath != nullptr ? coverPath : "");

    std::lock_guard<std::mutex> lock(mutex_);
    EnqueueTaskLocked([this, t, a, c, durationMs, canNext, canPrevious, p]() {
      if (!smtc_) return;
      try {
        auto updater = smtc_.DisplayUpdater();
        updater.Type(wm::MediaPlaybackType::Music);
        auto music = updater.MusicProperties();
        music.Title(ToHStringSafe(t.c_str(), 256));
        music.Artist(ToHStringSafe(a.c_str(), 128));

        bool thumbSet = false;
        // 优先使用 Dart 预下载好的本地封面文件（避免系统后台拉 B 站 CDN 无 Referer 被 403）。
        if (!p.empty()) {
          try {
            auto file = wst::StorageFile::GetFileFromPathAsync(
                            ToHStringSafe(p.c_str(), 1024))
                            .get();
            if (file != nullptr) {
              auto rs = wss::RandomAccessStreamReference::CreateFromFile(file);
              if (rs != nullptr) {
                updater.Thumbnail(rs);
                thumbSet = true;
              }
            }
          } catch (...) {
            // 本地封面读取失败回退远程 URL。
          }
        }
        if (!thumbSet && !c.empty()) {
          try {
            wf::Uri uri(ToHStringSafe(c.c_str(), 2048));
            auto thumb = wss::RandomAccessStreamReference::CreateFromUri(uri);
            updater.Thumbnail(thumb);
          } catch (...) {
            // 封面 URL 解析失败不影响文字元数据展示。
          }
        }
        updater.Update();

        smtc_.IsNextEnabled(canNext);
        smtc_.IsPreviousEnabled(canPrevious);

        // 注意：不在 SetMetadata 内写 TimelineProperties，避免封面补发或标题补全把进度重置为 0。
        // durationMs 仅保留接口兼容，真实时间线完全由 SetPlayback 负责。
        (void)durationMs;
      } catch (...) {
        // WinRT 非关键异常绝不外泄到 C ABI 边界。
      }
    });
  }

  void SetPlayback(int32_t statusCode, int64_t positionMs, int64_t durationMs) {
    std::lock_guard<std::mutex> lock(mutex_);
    EnqueueTaskLocked([this, statusCode, positionMs, durationMs]() {
      if (!smtc_) return;
      try {
        ApplyPlaybackStatusLocked(statusCode);
        wm::SystemMediaTransportControlsTimelineProperties timeline;
        timeline.StartTime(MsToTimeSpan(0));
        timeline.EndTime(MsToTimeSpan(durationMs));
        timeline.Position(MsToTimeSpan(positionMs));
        timeline.MinSeekTime(MsToTimeSpan(0));
        timeline.MaxSeekTime(MsToTimeSpan(durationMs));
        smtc_.UpdateTimelineProperties(timeline);
      } catch (...) {
      }
    });
  }

  int32_t PollEvent(int64_t* outValue) {
    if (outValue != nullptr) *outValue = 0;
    std::lock_guard<std::mutex> lock(mutex_);
    if (events_.empty()) return 0;
    PendingEvent ev = events_.front();
    events_.pop_front();
    if (outValue != nullptr) *outValue = ev.value;
    return ev.code;
  }

  void Stop() {
    HANDLE wakeHandle = nullptr;
    {
      std::lock_guard<std::mutex> lock(mutex_);
      if (!running_) return;
      stop_requested_.store(true);
      wakeHandle = wake_event_;
    }
    if (wakeHandle != nullptr) SetEvent(wakeHandle);

    if (worker_.joinable()) {
      worker_.join();
    }

    {
      std::lock_guard<std::mutex> lock(mutex_);
      running_ = false;
      if (wake_event_ != nullptr) {
        CloseHandle(wake_event_);
        wake_event_ = nullptr;
      }
      std::deque<Task> emptyTasks;
      tasks_.swap(emptyTasks);
      std::deque<PendingEvent> emptyEvents;
      events_.swap(emptyEvents);
    }
  }

 private:
  using Task = std::function<void()>;

  SmtcHost() = default;
  ~SmtcHost() { Stop(); }
  SmtcHost(const SmtcHost&) = delete;
  SmtcHost& operator=(const SmtcHost&) = delete;

  void EnqueueTaskLocked(Task task) {
    if (!running_) return;
    // 丢弃过期状态更新之外的无限堆积：队列满时拒绝新任务（状态流下一轮还会再发）。
    if (tasks_.size() >= kMaxPendingTasks) return;
    tasks_.push_back(std::move(task));
    if (wake_event_ != nullptr) SetEvent(wake_event_);
  }

  void PushEventLocked(int32_t code, int64_t value) {
    if (events_.size() >= kMaxPendingEvents) return;
    // 拖动进度条高频触发 Seek：合并队列尾部尚未消费的旧 Seek，只保留最新位置。
    if (code == 6 && !events_.empty() && events_.back().code == 6) {
      events_.back().value = value;
      return;
    }
    events_.push_back(PendingEvent{code, value});
  }

  void ApplyEnabledLocked(bool enabled) {
    if (!smtc_) return;
    try {
      smtc_.IsEnabled(enabled);
      if (!enabled) {
        smtc_.PlaybackStatus(wm::MediaPlaybackStatus::Stopped);
      }
    } catch (...) {
    }
  }

  void ApplyPlaybackStatusLocked(int32_t statusCode) {
    if (!smtc_) return;
    switch (statusCode) {
      case 1:
        smtc_.PlaybackStatus(wm::MediaPlaybackStatus::Playing);
        break;
      case 2:
        smtc_.PlaybackStatus(wm::MediaPlaybackStatus::Paused);
        break;
      default:
        smtc_.PlaybackStatus(wm::MediaPlaybackStatus::Stopped);
        break;
    }
  }

  HRESULT InitializeSmtcOnWorker(HWND hwnd) {
    HSTRING_HEADER header = {};
    HSTRING runtimeClass = nullptr;
    const wchar_t* kClassName = L"Windows.Media.SystemMediaTransportControls";
    uint32_t length = static_cast<uint32_t>(wcslen(kClassName));
    HRESULT hr = WindowsCreateStringReference(
        kClassName, length, &header, &runtimeClass);
    if (FAILED(hr)) return hr;

    IInspectable* factory = nullptr;
    hr = RoGetActivationFactory(runtimeClass, __uuidof(IInspectable),
                                reinterpret_cast<void**>(&factory));
    if (FAILED(hr) || factory == nullptr) return hr;

    ISystemMediaTransportControlsInterop* interop = nullptr;
    hr = factory->QueryInterface(
        __uuidof(ISystemMediaTransportControlsInterop),
        reinterpret_cast<void**>(&interop));
    factory->Release();
    if (FAILED(hr) || interop == nullptr) return hr;

    void* rawSmtc = nullptr;
    const GUID smtcIid = winrt::guid_of<wm::ISystemMediaTransportControls>();
    hr = interop->GetForWindow(hwnd, smtcIid, &rawSmtc);
    interop->Release();
    if (FAILED(hr) || rawSmtc == nullptr) return hr;

    smtc_ = wm::SystemMediaTransportControls{rawSmtc,
                                            winrt::take_ownership_from_abi};

    smtc_.IsEnabled(true);
    smtc_.IsPlayEnabled(true);
    smtc_.IsPauseEnabled(true);
    smtc_.IsNextEnabled(true);
    smtc_.IsPreviousEnabled(true);
    smtc_.PlaybackStatus(wm::MediaPlaybackStatus::Stopped);

    button_token_ = smtc_.ButtonPressed(
        wf::TypedEventHandler<wm::SystemMediaTransportControls,
                              wm::SystemMediaTransportControlsButtonPressedEventArgs>(
            [this](wm::SystemMediaTransportControls const&,
                   wm::SystemMediaTransportControlsButtonPressedEventArgs const&
                       args) {
              try {
                switch (args.Button()) {
                  case wm::SystemMediaTransportControlsButton::Play: {
                    std::lock_guard<std::mutex> lock(mutex_);
                    PushEventLocked(1, 0);
                    break;
                  }
                  case wm::SystemMediaTransportControlsButton::Pause: {
                    std::lock_guard<std::mutex> lock(mutex_);
                    PushEventLocked(2, 0);
                    break;
                  }
                  case wm::SystemMediaTransportControlsButton::Next: {
                    std::lock_guard<std::mutex> lock(mutex_);
                    PushEventLocked(3, 0);
                    break;
                  }
                  case wm::SystemMediaTransportControlsButton::Previous: {
                    std::lock_guard<std::mutex> lock(mutex_);
                    PushEventLocked(4, 0);
                    break;
                  }
                  case wm::SystemMediaTransportControlsButton::Stop: {
                    std::lock_guard<std::mutex> lock(mutex_);
                    PushEventLocked(5, 0);
                    break;
                  }
                  default:
                    break;
                }
              } catch (...) {
              }
            }));

    position_token_ = smtc_.PlaybackPositionChangeRequested(
        wf::TypedEventHandler<wm::SystemMediaTransportControls,
                              wm::PlaybackPositionChangeRequestedEventArgs>(
            [this](wm::SystemMediaTransportControls const&,
                   wm::PlaybackPositionChangeRequestedEventArgs const& args) {
              try {
                int64_t ms = args.RequestedPlaybackPosition().count() / 10000;
                std::lock_guard<std::mutex> lock(mutex_);
                PushEventLocked(6, ms);
              } catch (...) {
              }
            }));

    return S_OK;
  }

  void WorkerMain(HWND hwnd) {
    HRESULT coInit = CoInitializeEx(
        nullptr, COINIT_APARTMENTTHREADED | COINIT_DISABLE_OLE1DDE);
    const bool comInitialized = SUCCEEDED(coInit);

    int64_t initError = 0;
    try {
      HRESULT hr = InitializeSmtcOnWorker(hwnd);
      if (FAILED(hr)) initError = static_cast<int64_t>(hr);
    } catch (winrt::hresult_error const& e) {
      initError = static_cast<int64_t>(e.code());
    } catch (...) {
      initError = static_cast<int64_t>(E_FAIL);
    }

    {
      std::lock_guard<std::mutex> lock(mutex_);
      PushEventLocked(7, initError);
    }

    // STA 消息泵循环：处理任务队列、分发 WinRT/COM 消息、响应退出信号。
    while (!stop_requested_.load()) {
      std::vector<Task> batch;
      {
        std::lock_guard<std::mutex> lock(mutex_);
        while (!tasks_.empty()) {
          batch.push_back(std::move(tasks_.front()));
          tasks_.pop_front();
        }
      }
      for (auto& task : batch) {
        try {
          task();
        } catch (...) {
        }
      }
      batch.clear();

      if (stop_requested_.load()) break;

      HANDLE handles[1] = {wake_event_};
      DWORD waitResult = MsgWaitForMultipleObjects(
          wake_event_ != nullptr ? 1 : 0, handles, FALSE, 100, QS_ALLINPUT);

      if (waitResult == WAIT_OBJECT_0 + 1 || waitResult == WAIT_TIMEOUT) {
        MSG msg = {};
        while (PeekMessageW(&msg, nullptr, 0, 0, PM_REMOVE)) {
          if (msg.message == WM_QUIT) {
            stop_requested_.store(true);
            break;
          }
          TranslateMessage(&msg);
          DispatchMessageW(&msg);
        }
      } else if (waitResult == WAIT_FAILED) {
        Sleep(20);
      }
    }

    // 线程退出前在原 STA 线程上释放全部 WinRT 对象与事件订阅。
    if (smtc_) {
      try {
        smtc_.ButtonPressed(button_token_);
      } catch (...) {
      }
      try {
        smtc_.PlaybackPositionChangeRequested(position_token_);
      } catch (...) {
      }
      try {
        smtc_.IsEnabled(false);
        smtc_.PlaybackStatus(wm::MediaPlaybackStatus::Stopped);
      } catch (...) {
      }
      smtc_ = nullptr;
    }

    if (comInitialized) {
      CoUninitialize();
    }
  }

  std::mutex mutex_;
  std::thread worker_;
  HANDLE wake_event_ = nullptr;
  bool running_ = false;
  std::atomic<bool> stop_requested_{false};
  std::deque<Task> tasks_;
  std::deque<PendingEvent> events_;

  // 以下仅在 worker STA 线程内访问。
  wm::SystemMediaTransportControls smtc_{nullptr};
  winrt::event_token button_token_{};
  winrt::event_token position_token_{};
};

}  // namespace

extern "C" {

__declspec(dllexport) uint32_t bilisten_smtc_start(int64_t hwnd) {
  try {
    return SmtcHost::Instance().Start(hwnd) ? kDllExport : 0u;
  } catch (...) {
    return 0u;
  }
}

__declspec(dllexport) uint32_t bilisten_smtc_set_enabled(int32_t enabled) {
  try {
    SmtcHost::Instance().SetEnabled(enabled != 0);
    return kDllExport;
  } catch (...) {
    return 0u;
  }
}

__declspec(dllexport) void bilisten_smtc_set_metadata(
    const char* title,
    const char* artist,
    const char* coverUrl,
    int64_t durationMs,
    int32_t canNext,
    int32_t canPrevious,
    const char* coverPath) {
  try {
    SmtcHost::Instance().SetMetadata(title, artist, coverUrl, durationMs,
                                     canNext != 0, canPrevious != 0, coverPath);
  } catch (...) {
  }
}

__declspec(dllexport) void bilisten_smtc_set_playback(
    int32_t statusCode,
    int64_t positionMs,
    int64_t durationMs) {
  try {
    SmtcHost::Instance().SetPlayback(statusCode, positionMs, durationMs);
  } catch (...) {
  }
}

__declspec(dllexport) int32_t bilisten_smtc_poll_event(int64_t* outValue) {
  try {
    return SmtcHost::Instance().PollEvent(outValue);
  } catch (...) {
    return 0;
  }
}

__declspec(dllexport) void bilisten_smtc_stop() {
  try {
    SmtcHost::Instance().Stop();
  } catch (...) {
  }
}

}  // extern "C"
