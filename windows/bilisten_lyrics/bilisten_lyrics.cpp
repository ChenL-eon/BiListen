// 二期 9C：Windows 桌面悬浮歌词原生窗口（Win32 分层置顶 + GDI+ 圆角半透明绘制）。
//
// 线程模型与生命周期约束：
// - 本 DLL 不创建任何线程、不运行任何消息循环。窗口在调用方（Flutter UI isolate 对应的
//   Win32 主线程）上通过 CreateWindowExW 创建，消息由宿主现有消息泵分发。
// - WS_EX_NOACTIVATE：点击歌词窗或拖动歌词窗绝不抢走主窗口/其它应用的键盘焦点。
// - WS_EX_TOOLWINDOW：不在任务栏与 Alt+Tab 列表产生多余图标。
// - 锁定态设置 WS_EX_TRANSPARENT 且 WM_NCHITTEST 返回 HTTRANSPARENT（双重鼠标穿透）；
//   解锁由主 App 设置页/播放页歌词面板按钮或系统托盘右键菜单触发（三条解锁路径防锁死）。
// - bilisten_lyrics_destroy() 同步 DestroyWindow 并释放 GDI+ 句柄，App 退出时进程与窗口零残留。

#include <windows.h>
#include <windowsx.h>
#include <objidl.h>
#include <propidl.h>
#include <gdiplus.h>

#include <algorithm>
#include <cstdint>
#include <cstring>
#include <cwchar>
#include <mutex>
#include <string>
#include <utility>
#include <vector>

namespace {

constexpr wchar_t kWindowClassName[] = L"BiListenDesktopLyricsWindow";
constexpr int kBaseWidth = 920;
constexpr int kBaseHeight = 116;

// 事件码（与 Dart DesktopLyricsEvent 对齐）
constexpr int kEvtCloseRequested = 1;
constexpr int kEvtLockRequested = 2;
constexpr int kEvtPlacementChanged = 3;

struct LyricsNativeState {
  HWND hwnd = nullptr;
  HWND proxyOwner = nullptr;
  std::wstring currentLine = L"BiListen 桌面歌词";
  std::wstring nextLine;
  bool hasLyric = false;
  bool locked = false;
  bool hover = false;
  int fontScale = 100;
  bool gdiplusStarted = false;
  ULONG_PTR gdiplusToken = 0;
  bool rendering = false;
  bool classRegistered = false;
  std::mutex eventMutex;
  std::vector<std::pair<int, int64_t>> events;
};

LyricsNativeState g_state;

std::wstring Utf8ToWide(const char* s) {
  if (s == nullptr || *s == '\0') return std::wstring();
  const int len = MultiByteToWideChar(CP_UTF8, 0, s, -1, nullptr, 0);
  if (len <= 1) return std::wstring();
  std::wstring out(static_cast<size_t>(len - 1), L'\0');
  MultiByteToWideChar(CP_UTF8, 0, s, -1, out.data(), len);
  return out;
}

void PushEvent(int code, int64_t value) {
  std::lock_guard<std::mutex> lock(g_state.eventMutex);
  // 队列上限保护：同一轮高频拖动只保留最新位置通知，避免事件无限积压。
  if (g_state.events.size() >= 64) {
    if (code == kEvtPlacementChanged && !g_state.events.empty() &&
        g_state.events.back().first == kEvtPlacementChanged) {
      g_state.events.back().second = value;
      return;
    }
    g_state.events.erase(g_state.events.begin());
  }
  g_state.events.emplace_back(code, value);
}

Gdiplus::RectF LockButtonRect(int w, int h) {
  (void)h;
  return Gdiplus::RectF(static_cast<Gdiplus::REAL>(w - 138),
                        10.0f,
                        56.0f,
                        28.0f);
}

Gdiplus::RectF CloseButtonRect(int w, int h) {
  (void)h;
  return Gdiplus::RectF(static_cast<Gdiplus::REAL>(w - 74),
                        10.0f,
                        58.0f,
                        28.0f);
}

bool PointInRectF(float x, float y, const Gdiplus::RectF& r) {
  return x >= r.X && x <= r.X + r.Width && y >= r.Y && y <= r.Y + r.Height;
}

void MakeRoundRectPath(Gdiplus::GraphicsPath& path, const Gdiplus::RectF& rect, float radius) {
  const float d = radius * 2.0f;
  if (d >= rect.Width || d >= rect.Height) {
    path.AddRectangle(rect);
    return;
  }
  path.AddArc(rect.X, rect.Y, d, d, 180.0f, 90.0f);
  path.AddArc(rect.X + rect.Width - d, rect.Y, d, d, 270.0f, 90.0f);
  path.AddArc(rect.X + rect.Width - d, rect.Y + rect.Height - d, d, d, 0.0f, 90.0f);
  path.AddArc(rect.X, rect.Y + rect.Height - d, d, d, 90.0f, 90.0f);
  path.CloseFigure();
}

void ApplyWindowLockStyle() {
  if (g_state.hwnd == nullptr) return;
  LONG_PTR ex = GetWindowLongPtrW(g_state.hwnd, GWL_EXSTYLE);
  if (g_state.locked) {
    ex |= WS_EX_TRANSPARENT;
  } else {
    ex &= ~static_cast<LONG_PTR>(WS_EX_TRANSPARENT);
  }
  SetWindowLongPtrW(g_state.hwnd, GWL_EXSTYLE, ex);
  SetWindowPos(g_state.hwnd, HWND_TOPMOST, 0, 0, 0, 0,
               SWP_NOMOVE | SWP_NOSIZE | SWP_NOACTIVATE | SWP_FRAMECHANGED);
}

void ClampToWorkArea(int& x, int& y, int w, int h) {
  MONITORINFO mi{};
  mi.cbSize = sizeof(mi);
  HMONITOR mon = MonitorFromPoint(POINT{x, y}, MONITOR_DEFAULTTOPRIMARY);
  if (GetMonitorInfoW(mon, &mi)) {
    const int left = mi.rcWork.left;
    const int top = mi.rcWork.top;
    const int right = mi.rcWork.right;
    const int bottom = mi.rcWork.bottom;
    // 至少保留 120px 水平与完整高度在可视工作区内，防止用户把窗口拖出屏幕找不回来。
    x = std::clamp(x, left - w + 160, right - 160);
    y = std::clamp(y, top, std::max(top, bottom - h));
  }
}

// 完整夹取进可视工作区（用于滚轮缩放与启动/重开定位，确保锁定/关闭按钮不被挤出屏幕）。
void ClampFullyIntoWorkArea(int& x, int& y, int w, int h, HWND hwndForMonitor) {
  MONITORINFO mi{};
  mi.cbSize = sizeof(mi);
  HMONITOR mon = hwndForMonitor != nullptr
                     ? MonitorFromWindow(hwndForMonitor, MONITOR_DEFAULTTOPRIMARY)
                     : MonitorFromPoint(POINT{x, y}, MONITOR_DEFAULTTOPRIMARY);
  if (!GetMonitorInfoW(mon, &mi)) return;
  const int left = mi.rcWork.left;
  const int top = mi.rcWork.top;
  const int right = mi.rcWork.right;
  const int bottom = mi.rcWork.bottom;
  if (w <= (right - left)) x = std::clamp(x, left, right - w);
  if (h <= (bottom - top)) y = std::clamp(y, top, bottom - h);
}

void RenderLyrics() {
  HWND hwnd = g_state.hwnd;
  if (hwnd == nullptr || !IsWindow(hwnd) || !IsWindowVisible(hwnd)) return;
  if (g_state.rendering) return;
  g_state.rendering = true;

  RECT rc{};
  GetWindowRect(hwnd, &rc);
  int w = rc.right - rc.left;
  int h = rc.bottom - rc.top;
  if (w <= 0 || h <= 0) {
    g_state.rendering = false;
    return;
  }

  HDC hdcScreen = GetDC(nullptr);
  HDC hdcMem = CreateCompatibleDC(hdcScreen);
  BITMAPINFO bmi{};
  bmi.bmiHeader.biSize = sizeof(BITMAPINFOHEADER);
  bmi.bmiHeader.biWidth = w;
  bmi.bmiHeader.biHeight = -h;  // top-down DIB，行方向自上而下
  bmi.bmiHeader.biPlanes = 1;
  bmi.bmiHeader.biBitCount = 32;
  bmi.bmiHeader.biCompression = BI_RGB;
  void* bits = nullptr;
  HBITMAP hBmp = CreateDIBSection(hdcScreen, &bmi, DIB_RGB_COLORS, &bits, nullptr, 0);
  if (hBmp != nullptr && bits != nullptr && hdcMem != nullptr) {
    HBITMAP oldBmp = static_cast<HBITMAP>(SelectObject(hdcMem, hBmp));
    std::memset(bits, 0, static_cast<size_t>(w) * h * 4);

    {
      Gdiplus::Graphics graphics(hdcMem);
      graphics.SetSmoothingMode(Gdiplus::SmoothingModeAntiAlias);
      // 注意：分层透明窗口禁止使用 ClearType（会出现红蓝彩边），用灰度抗锯齿。
      graphics.SetTextRenderingHint(Gdiplus::TextRenderingHintAntiAlias);

      const float scale = g_state.fontScale / 100.0f;
      Gdiplus::RectF bgRect(1.5f, 1.5f, w - 3.0f, h - 3.0f);
      Gdiplus::GraphicsPath bgPath;
      MakeRoundRectPath(bgPath, bgRect, 22.0f * scale);

      // 深墨绿半透明胶囊背景 + 薄荷绿细描边（对齐 AppTokens.inkBlack / mintGlow）。
      Gdiplus::SolidBrush bgBrush(Gdiplus::Color(214, 18, 28, 25));
      graphics.FillPath(&bgBrush, &bgPath);
      Gdiplus::Pen borderPen(Gdiplus::Color(105, 61, 242, 168), 1.4f);
      graphics.DrawPath(&borderPen, &bgPath);

      Gdiplus::StringFormat format;
      format.SetAlignment(Gdiplus::StringAlignmentCenter);
      format.SetLineAlignment(Gdiplus::StringAlignmentCenter);
      format.SetTrimming(Gdiplus::StringTrimmingEllipsisCharacter);
      format.SetFormatFlags(Gdiplus::StringFormatFlagsNoWrap);

      const wchar_t* familyName = L"Microsoft YaHei UI";
      {
        Gdiplus::FontFamily probe(familyName);
        if (probe.GetLastStatus() != Gdiplus::Ok) {
          familyName = L"SimHei";
        }
      }
      Gdiplus::FontFamily family(familyName);

      // 当前行区域：左右各让出约 118px，既保持窗口正中心居中，又绝不撞上右上角按钮。
      const float sideMargin = std::min(120.0f, w * 0.2f);
      Gdiplus::RectF curRect(sideMargin, 20.0f * scale, w - sideMargin * 2.0f, 46.0f * scale);
      Gdiplus::RectF nextRect(sideMargin, 68.0f * scale, w - sideMargin * 2.0f, 32.0f * scale);

      if (g_state.hasLyric) {
        Gdiplus::Font curFont(&family, 24.0f * scale, Gdiplus::FontStyleBold, Gdiplus::UnitPixel);
        Gdiplus::SolidBrush shadowBrush(Gdiplus::Color(150, 0, 0, 0));
        Gdiplus::RectF curShadow(curRect.X, curRect.Y + 2.0f, curRect.Width, curRect.Height);
        graphics.DrawString(g_state.currentLine.c_str(), -1, &curFont, curShadow, &format, &shadowBrush);

        // mintGlow #3DF2A8 荧光薄荷主色
        Gdiplus::SolidBrush curBrush(Gdiplus::Color(255, 61, 242, 168));
        graphics.DrawString(g_state.currentLine.c_str(), -1, &curFont, curRect, &format, &curBrush);

        if (!g_state.nextLine.empty()) {
          Gdiplus::Font nextFont(&family, 17.0f * scale, Gdiplus::FontStyleRegular, Gdiplus::UnitPixel);
          Gdiplus::SolidBrush nextBrush(Gdiplus::Color(185, 205, 245, 226));
          graphics.DrawString(g_state.nextLine.c_str(), -1, &nextFont, nextRect, &format, &nextBrush);
        }
      } else {
        // 加载中 / 暂无歌词 / 纯音乐提示：浅柔和白绿，单行居中显示在垂直居中位置。
        Gdiplus::RectF centerRect(sideMargin, 26.0f * scale, w - sideMargin * 2.0f, h - 52.0f * scale);
        Gdiplus::Font tipFont(&family, 19.0f * scale, Gdiplus::FontStyleRegular, Gdiplus::UnitPixel);
        Gdiplus::SolidBrush tipBrush(Gdiplus::Color(235, 222, 240, 232));
        graphics.DrawString(g_state.currentLine.c_str(), -1, &tipFont, centerRect, &format, &tipBrush);
      }

      // 右上角「锁定」「关闭」小按钮：未锁定时绘制（鼠标悬停时加深不透明度）。
      if (!g_state.locked) {
        const int pillAlpha = g_state.hover ? 210 : 120;
        Gdiplus::SolidBrush pillBrush(Gdiplus::Color(pillAlpha, 255, 255, 255));
        Gdiplus::SolidBrush pillTextBrush(Gdiplus::Color(245, 20, 32, 28));
        Gdiplus::Font btnFont(&family, 13.0f, Gdiplus::FontStyleBold, Gdiplus::UnitPixel);

        Gdiplus::RectF lockR = LockButtonRect(w, h);
        Gdiplus::GraphicsPath lockPath;
        MakeRoundRectPath(lockPath, lockR, 14.0f);
        graphics.FillPath(&pillBrush, &lockPath);
        graphics.DrawString(L"锁定", -1, &btnFont, lockR, &format, &pillTextBrush);

        Gdiplus::RectF closeR = CloseButtonRect(w, h);
        Gdiplus::GraphicsPath closePath;
        MakeRoundRectPath(closePath, closeR, 14.0f);
        graphics.FillPath(&pillBrush, &closePath);
        graphics.DrawString(L"关闭", -1, &btnFont, closeR, &format, &pillTextBrush);
      }

      graphics.Flush();
    }

    POINT ptSrc{0, 0};
    POINT ptDst{rc.left, rc.top};
    SIZE size{w, h};
    BLENDFUNCTION blend{AC_SRC_OVER, 0, 255, AC_SRC_ALPHA};
    UpdateLayeredWindow(hwnd, hdcScreen, &ptDst, &size, hdcMem, &ptSrc, 0, &blend, ULW_ALPHA);
    SelectObject(hdcMem, oldBmp);
  }
  if (hBmp != nullptr) DeleteObject(hBmp);
  if (hdcMem != nullptr) DeleteDC(hdcMem);
  if (hdcScreen != nullptr) ReleaseDC(nullptr, hdcScreen);

  g_state.rendering = false;
}

void ResizeWindowToScale() {
  if (g_state.hwnd == nullptr) return;
  const float scale = g_state.fontScale / 100.0f;
  const int w = static_cast<int>(kBaseWidth * scale);
  const int h = static_cast<int>(kBaseHeight * scale);
  RECT rc{};
  GetWindowRect(g_state.hwnd, &rc);
  // 以窗口中心为锚点缩放，避免靠右/靠下放置时放大单边溢出屏幕。
  int x = rc.left + ((rc.right - rc.left) - w) / 2;
  int y = rc.top + ((rc.bottom - rc.top) - h) / 2;
  ClampToWorkArea(x, y, w, h);
  // 缩放场景额外保证整个窗口完整留在可视工作区内。
  ClampFullyIntoWorkArea(x, y, w, h, g_state.hwnd);

  SetWindowPos(g_state.hwnd, HWND_TOPMOST, x, y, w, h,
               SWP_NOACTIVATE | SWP_SHOWWINDOW);
  RenderLyrics();
}

LRESULT CALLBACK LyricsWndProc(HWND hwnd, UINT msg, WPARAM wParam, LPARAM lParam) {
  switch (msg) {
    case WM_NCHITTEST: {
      if (g_state.locked) {
        return HTTRANSPARENT;  // 锁定态双保险穿透
      }
      POINT pt{GET_X_LPARAM(lParam), GET_Y_LPARAM(lParam)};
      ScreenToClient(hwnd, &pt);
      RECT rc{};
      GetClientRect(hwnd, &rc);
      if (PointInRectF(static_cast<float>(pt.x), static_cast<float>(pt.y), LockButtonRect(rc.right, rc.bottom)) ||
          PointInRectF(static_cast<float>(pt.x), static_cast<float>(pt.y), CloseButtonRect(rc.right, rc.bottom))) {
        return HTCLIENT;
      }
      // 歌词区域返回 HTCAPTION：按住歌词任意位置即可用系统原生窗口拖动（丝滑无闪烁、不抢焦点）。
      return HTCAPTION;
    }
    case WM_MOUSEMOVE: {
      if (!g_state.hover && !g_state.locked) {
        g_state.hover = true;
        TRACKMOUSEEVENT tme{};
        tme.cbSize = sizeof(tme);
        tme.dwFlags = TME_LEAVE;
        tme.hwndTrack = hwnd;
        TrackMouseEvent(&tme);
        RenderLyrics();
      }
      return 0;
    }
    case WM_MOUSELEAVE: {
      g_state.hover = false;
      RenderLyrics();
      return 0;
    }
    case WM_LBUTTONUP: {
      if (g_state.locked) return 0;
      const float x = static_cast<float>(GET_X_LPARAM(lParam));
      const float y = static_cast<float>(GET_Y_LPARAM(lParam));
      RECT rc{};
      GetClientRect(hwnd, &rc);
      if (PointInRectF(x, y, CloseButtonRect(rc.right, rc.bottom))) {
        // 立即隐藏视觉反馈，并通知 Dart 持久化关闭开关。
        ShowWindow(hwnd, SW_HIDE);
        PushEvent(kEvtCloseRequested, 0);
        return 0;
      }
      if (PointInRectF(x, y, LockButtonRect(rc.right, rc.bottom))) {
        // 立即进入穿透锁定，并通知 Dart 持久化锁定开关与托盘菜单状态。
        g_state.locked = true;
        ApplyWindowLockStyle();
        RenderLyrics();
        PushEvent(kEvtLockRequested, 1);
        return 0;
      }
      return 0;
    }
    case WM_MOUSEWHEEL: {
      if (g_state.locked) return 0;
      const int delta = GET_WHEEL_DELTA_WPARAM(wParam);
      if (delta != 0) {
        int nextScale = g_state.fontScale + (delta > 0 ? 10 : -10);
        nextScale = std::clamp(nextScale, 80, 160);
        if (nextScale != g_state.fontScale) {
          g_state.fontScale = nextScale;
          ResizeWindowToScale();
          PushEvent(kEvtPlacementChanged, nextScale);
        }
      }
      return 0;
    }
    case WM_EXITSIZEMOVE: {
      PushEvent(kEvtPlacementChanged, 0);
      return 0;
    }
    case WM_SYSCOMMAND:
      // 防止 Win+M / 外部 SC_MINIMIZE 把无任务栏图标的悬浮歌词缩成屏幕左下角 160x28 遗留小条。
      if ((wParam & 0xFFF0) == SC_MINIMIZE || (wParam & 0xFFF0) == SC_MAXIMIZE) {
        return 0;
      }
      break;
    case WM_ERASEBKGND:
      return 1;  // 自绘背景，防闪烁
    case WM_PAINT: {
      PAINTSTRUCT ps{};
      HDC hdc = BeginPaint(hwnd, &ps);
      (void)hdc;
      RenderLyrics();
      EndPaint(hwnd, &ps);
      return 0;
    }
    case WM_DESTROY: {
      if (g_state.hwnd == hwnd) {
        g_state.hwnd = nullptr;
      }
      return 0;
    }
    default:
      break;
  }
  return DefWindowProcW(hwnd, msg, wParam, lParam);
}

bool EnsureWindowClassAndGdiplus() {
  if (!g_state.gdiplusStarted) {
    Gdiplus::GdiplusStartupInput input;
    ULONG_PTR token = 0;
    if (Gdiplus::GdiplusStartup(&token, &input, nullptr) != Gdiplus::Ok) {
      return false;
    }
    g_state.gdiplusToken = token;
    g_state.gdiplusStarted = true;
  }
  if (!g_state.classRegistered) {
    HINSTANCE hInst = GetModuleHandleW(nullptr);
    WNDCLASSEXW wc{};
    wc.cbSize = sizeof(wc);
    wc.lpfnWndProc = LyricsWndProc;
    wc.hInstance = hInst;
    wc.hCursor = LoadCursorW(nullptr, IDC_ARROW);
    wc.lpszClassName = kWindowClassName;
    wc.hbrBackground = nullptr;
    if (RegisterClassExW(&wc) == 0) {
      const DWORD err = GetLastError();
      if (err != ERROR_CLASS_ALREADY_EXISTS) {
        return false;
      }
    }
    g_state.classRegistered = true;
  }
  return true;
}

}  // namespace

extern "C" {

__declspec(dllexport) uint32_t __stdcall bilisten_lyrics_show(
    int64_t ownerHwnd,
    int64_t x,
    int64_t y,
    int32_t fontScalePercent) {
  if (!EnsureWindowClassAndGdiplus()) {
    return static_cast<uint32_t>(GetLastError() ? GetLastError() : 1);
  }
  if (fontScalePercent >= 80 && fontScalePercent <= 160) {
    g_state.fontScale = fontScalePercent;
  }

  const float scale = g_state.fontScale / 100.0f;
  const int w = static_cast<int>(kBaseWidth * scale);
  const int h = static_cast<int>(kBaseHeight * scale);

  if (g_state.hwnd == nullptr || !IsWindow(g_state.hwnd)) {
    // 桌面悬浮歌词的 owner 使用本 DLL 私有的「隐藏代理窗口」，而绝不绑定主窗：
    // 1) 若 owner=主窗，Win32 会在主窗最小化或 SW_HIDE 进托盘时自动隐藏全部 owned 窗口
    //    （清掉 WS_VISIBLE 位），导致收起主窗后桌面歌词跟着消失；
    // 2) 若完全无 owner，置顶的歌词窗会成为 Z 序最前的无 owner 可见窗，被 .NET
    //    Process.MainWindowHandle 抢占识别为「进程主窗」。
    // 隐藏代理 owner 永不最小化、永不销毁（随进程退出清理），既隔离主窗最小化/隐藏，
    // 又让歌词窗 GW_OWNER != NULL，主窗仍是唯一被系统识别的进程主窗。保留 WS_EX_TOOLWINDOW。
    (void)ownerHwnd;
    if (g_state.proxyOwner == nullptr || !IsWindow(g_state.proxyOwner)) {
      g_state.proxyOwner = CreateWindowExW(
          WS_EX_TOOLWINDOW | WS_EX_NOACTIVATE,
          L"Static",
          L"",
          WS_POPUP,
          0, 0, 0, 0,
          nullptr,
          nullptr,
          GetModuleHandleW(nullptr),
          nullptr);
    }
    HWND owner = g_state.proxyOwner;

    int startX = 0;
    int startY = 0;
    if (x >= 0 && y >= 0) {
      startX = static_cast<int>(x);
      startY = static_cast<int>(y);
      ClampToWorkArea(startX, startY, w, h);
    } else {
      // 默认显示在主显示器上方约 16% 高度、水平居中。
      const int screenW = GetSystemMetrics(SM_CXSCREEN);
      const int screenH = GetSystemMetrics(SM_CYSCREEN);
      startX = (screenW - w) / 2;
      startY = static_cast<int>(screenH * 0.16);
      ClampToWorkArea(startX, startY, w, h);
    }
    ClampFullyIntoWorkArea(startX, startY, w, h, nullptr);

    const LONG exStyle = WS_EX_LAYERED | WS_EX_TOPMOST | WS_EX_TOOLWINDOW | WS_EX_NOACTIVATE |
                         (g_state.locked ? WS_EX_TRANSPARENT : 0L);
    HWND hwnd = CreateWindowExW(
        exStyle,
        kWindowClassName,
        L"BiListen Desktop Lyrics",
        WS_POPUP,
        startX,
        startY,
        w,
        h,
        owner,
        nullptr,
        GetModuleHandleW(nullptr),
        nullptr);
    if (hwnd == nullptr) {
      return static_cast<uint32_t>(GetLastError());
    }
    g_state.hwnd = hwnd;
  } else {
    // 窗口已存在：若指定了合法位置则移动过去，并按最新缩放调整大小。
    RECT rc{};
    GetWindowRect(g_state.hwnd, &rc);
    int targetX = (x >= 0) ? static_cast<int>(x) : rc.left;
    int targetY = (y >= 0) ? static_cast<int>(y) : rc.top;
    ClampToWorkArea(targetX, targetY, w, h);
    ClampFullyIntoWorkArea(targetX, targetY, w, h, g_state.hwnd);
    SetWindowPos(g_state.hwnd, HWND_TOPMOST, targetX, targetY, w, h,
                 SWP_NOACTIVATE | SWP_FRAMECHANGED);
  }

  ApplyWindowLockStyle();
  ShowWindow(g_state.hwnd, SW_SHOWNOACTIVATE);  // 显示但绝不抢焦点
  SetWindowPos(g_state.hwnd, HWND_TOPMOST, 0, 0, 0, 0,
               SWP_NOMOVE | SWP_NOSIZE | SWP_NOACTIVATE);
  RenderLyrics();
  return 0;
}

__declspec(dllexport) void __stdcall bilisten_lyrics_update(
    const char* currentLine,
    const char* nextLine,
    int32_t hasLyric) {
  g_state.currentLine = Utf8ToWide(currentLine);
  g_state.nextLine = Utf8ToWide(nextLine);
  g_state.hasLyric = (hasLyric != 0);
  RenderLyrics();
}

__declspec(dllexport) void __stdcall bilisten_lyrics_set_locked(int32_t locked) {
  g_state.locked = (locked != 0);
  if (!g_state.locked) {
    g_state.hover = false;
  }
  ApplyWindowLockStyle();
  RenderLyrics();
}

__declspec(dllexport) void __stdcall bilisten_lyrics_set_visible(int32_t visible) {
  if (g_state.hwnd == nullptr || !IsWindow(g_state.hwnd)) return;
  ShowWindow(g_state.hwnd, visible != 0 ? SW_SHOWNOACTIVATE : SW_HIDE);
}

__declspec(dllexport) int32_t __stdcall bilisten_lyrics_poll_event(int64_t* outValue) {
  if (outValue != nullptr) *outValue = 0;
  std::lock_guard<std::mutex> lock(g_state.eventMutex);
  if (g_state.events.empty()) return 0;
  const auto front = g_state.events.front();
  g_state.events.erase(g_state.events.begin());
  if (outValue != nullptr) *outValue = front.second;
  return front.first;
}

__declspec(dllexport) uint32_t __stdcall bilisten_lyrics_get_bounds(
    int64_t* outX,
    int64_t* outY,
    int32_t* outScale) {
  if (outScale != nullptr) *outScale = g_state.fontScale;
  if (g_state.hwnd == nullptr || !IsWindow(g_state.hwnd)) {
    return 0;
  }
  RECT rc{};
  if (!GetWindowRect(g_state.hwnd, &rc)) return 0;
  if (outX != nullptr) *outX = static_cast<int64_t>(rc.left);
  if (outY != nullptr) *outY = static_cast<int64_t>(rc.top);
  return 1;
}

__declspec(dllexport) void __stdcall bilisten_lyrics_destroy() {
  if (g_state.hwnd != nullptr) {
    HWND h = g_state.hwnd;
    g_state.hwnd = nullptr;
    if (IsWindow(h)) {
      DestroyWindow(h);
    }
  }
  if (g_state.proxyOwner != nullptr) {
    HWND po = g_state.proxyOwner;
    g_state.proxyOwner = nullptr;
    if (IsWindow(po)) {
      DestroyWindow(po);
    }
  }
  std::lock_guard<std::mutex> lock(g_state.eventMutex);
  g_state.events.clear();
  // 注意：GDI+ 在整个进程生命周期内只启动一次（多窗口/反复开关共用），不在此调 GdiplusShutdown，
  // 以免存在尚未析构完成的局部 GDI+ 对象或后续重开桌面歌词时报错。
}

}  // extern "C"
