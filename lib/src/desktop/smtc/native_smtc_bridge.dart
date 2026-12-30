import 'dart:convert';
import 'dart:ffi';

import 'smtc_bridge.dart';

// 纯 dart:ffi 实现（不引入未授权依赖 package:ffi）。
// UTF-8 内存缓冲直接调用 Windows 系统自带 msvcrt.dll 的 malloc/free，
// 分配与释放在同一个 CRT 模块内成对完成，生命周期完全由本类 finally 保证。
typedef _MallocNative = Pointer<Uint8> Function(IntPtr size);
typedef _FreeNative = Void Function(Pointer<Uint8> ptr);

typedef _StartNative = Uint32 Function(Int64 hwnd);
typedef _SetEnabledNative = Uint32 Function(Int32 enabled);
typedef _SetMetadataNative = Void Function(
  Pointer<Uint8> title,
  Pointer<Uint8> artist,
  Pointer<Uint8> coverUrl,
  Int64 durationMs,
  Int32 canNext,
  Int32 canPrevious,
  Pointer<Uint8> coverPath,
);
typedef _SetPlaybackNative = Void Function(
  Int32 statusCode,
  Int64 positionMs,
  Int64 durationMs,
);
typedef _PollEventNative = Int32 Function(Pointer<Int64> outValue);
typedef _StopNative = Void Function();

/// 基于 `dart:ffi` 调用自研 `bilisten_smtc.dll` 的真实桥接。
///
/// 铁律 8：本类只在 Windows 非测试运行环境中由 `desktop_shell_providers.dart`
/// 显式实例化；测试环境与 Android 绝不加载 `bilisten_smtc.dll`。
class NativeSmtcBridge implements SmtcBridge {
  NativeSmtcBridge._(DynamicLibrary lib)
    : _start = lib.lookupFunction<_StartNative, int Function(int)>(
        'bilisten_smtc_start',
      ),
      _setEnabled = lib.lookupFunction<_SetEnabledNative, int Function(int)>(
        'bilisten_smtc_set_enabled',
      ),
      _setMetadata = lib
          .lookupFunction<
            _SetMetadataNative,
            void Function(
              Pointer<Uint8>,
              Pointer<Uint8>,
              Pointer<Uint8>,
              int,
              int,
              int,
              Pointer<Uint8>,
            )
          >('bilisten_smtc_set_metadata'),
      _setPlayback = lib
          .lookupFunction<_SetPlaybackNative, void Function(int, int, int)>(
            'bilisten_smtc_set_playback',
          ),
      _pollEvent = lib
          .lookupFunction<_PollEventNative, int Function(Pointer<Int64>)>(
            'bilisten_smtc_poll_event',
          ),
      _stop = lib.lookupFunction<_StopNative, void Function()>(
        'bilisten_smtc_stop',
      ),
      _pollEventsOverride = null {
    final crt = DynamicLibrary.open('msvcrt.dll');
    _malloc = crt.lookupFunction<_MallocNative, Pointer<Uint8> Function(int)>(
      'malloc',
    );
    _free = crt.lookupFunction<_FreeNative, void Function(Pointer<Uint8>)>(
      'free',
    );
  }

  late final Pointer<Uint8> Function(int) _malloc;
  late final void Function(Pointer<Uint8>) _free;
  late final List<SmtcEvent> Function()? _pollEventsOverride;

  /// 测试专用构造器：注入原生函数闭包验证启停状态机，不加载真实 DLL、不解引用任何原生指针，跨平台可跑。
  /// 生产环境一律使用 [tryOpen]。
  NativeSmtcBridge.forTesting({
    required int Function(int) onStart,
    required int Function(int) onSetEnabled,
    required void Function() onStop,
    required List<SmtcEvent> Function() onPollEvents,
  }) : _start = onStart,
       _setEnabled = onSetEnabled,
       _setMetadata = _unusedSetMetadata,
       _setPlayback = _unusedSetPlayback,
       _pollEvent = _unusedPollEvent,
       _stop = onStop,
       _pollEventsOverride = onPollEvents;

  static void _unusedSetMetadata(
    Pointer<Uint8> a,
    Pointer<Uint8> b,
    Pointer<Uint8> c,
    int d,
    int e,
    int f,
    Pointer<Uint8> g,
  ) {}
  static void _unusedSetPlayback(int a, int b, int c) {}
  static int _unusedPollEvent(Pointer<Int64> p) => 0;

  final int Function(int) _start;
  final int Function(int) _setEnabled;
  final void Function(
    Pointer<Uint8>,
    Pointer<Uint8>,
    Pointer<Uint8>,
    int,
    int,
    int,
    Pointer<Uint8>,
  )
  _setMetadata;
  final void Function(int, int, int) _setPlayback;
  final int Function(Pointer<Int64>) _pollEvent;
  final void Function() _stop;

  bool _stopped = false;

  /// 尝试加载 `bilisten_smtc.dll`；文件缺失或导出函数不齐时返回 null 而不抛异常。
  static NativeSmtcBridge? tryOpen({String libraryName = 'bilisten_smtc.dll'}) {
    try {
      final lib = DynamicLibrary.open(libraryName);
      return NativeSmtcBridge._(lib);
    } on Object {
      return null;
    }
  }

  Pointer<Uint8> _allocCString(String value) {
    final bytes = utf8.encode(value);
    final ptr = _malloc(bytes.length + 1);
    if (ptr == nullptr) {
      throw StateError('bilisten_smtc: UTF-8 缓冲分配失败');
    }
    final view = ptr.asTypedList(bytes.length + 1);
    view.setRange(0, bytes.length, bytes);
    view[bytes.length] = 0;
    return ptr;
  }

  @override
  bool start(int hwnd) {
    try {
      final ok = _start(hwnd) != 0;
      if (ok) {
        // 关键：关闭后重新开启必须复位停止标记，否则 pollEvents 永远短路返回空、
        // 二次 stop 也不会真正调用原生停止函数，导致原生工作线程与 SMTC 会话泄漏。
        _stopped = false;
      }
      return ok;
    } on Object {
      return false;
    }
  }

  @override
  void setEnabled(bool enabled) {
    try {
      _setEnabled(enabled ? 1 : 0);
    } on Object {
      // 原生异常安全忽略。
    }
  }

  @override
  void setMetadata({
    required String title,
    required String artist,
    String? coverUrl,
    String? coverPath,
    required int durationMs,
    required bool canNext,
    required bool canPrevious,
  }) {
    Pointer<Uint8>? pTitle;
    Pointer<Uint8>? pArtist;
    Pointer<Uint8>? pCover;
    Pointer<Uint8>? pCoverPath;
    try {
      pTitle = _allocCString(title);
      pArtist = _allocCString(artist);
      pCover = _allocCString(coverUrl ?? '');
      pCoverPath = _allocCString(coverPath ?? '');
      _setMetadata(
        pTitle,
        pArtist,
        pCover,
        durationMs < 0 ? 0 : durationMs,
        canNext ? 1 : 0,
        canPrevious ? 1 : 0,
        pCoverPath,
      );
    } on Object {
      // 忽略原生调用异常。
    } finally {
      if (pTitle != null) _free(pTitle);
      if (pArtist != null) _free(pArtist);
      if (pCover != null) _free(pCover);
      if (pCoverPath != null) _free(pCoverPath);
    }
  }

  @override
  void setPlayback({
    required int statusCode,
    required int positionMs,
    required int durationMs,
  }) {
    try {
      _setPlayback(
        statusCode,
        positionMs < 0 ? 0 : positionMs,
        durationMs < 0 ? 0 : durationMs,
      );
    } on Object {
      // 忽略原生调用异常。
    }
  }

  @override
  List<SmtcEvent> pollEvents() {
    if (_stopped) return const <SmtcEvent>[];
    final override = _pollEventsOverride;
    if (override != null) return override();
    final pVal = _malloc(8).cast<Int64>();
    final out = <SmtcEvent>[];
    try {
      // 单次最多取 64 条，避免异常情况下死循环占用主 isolate。
      for (var i = 0; i < 64; i++) {
        pVal.value = 0;
        final code = _pollEvent(pVal);
        if (code == 0) break;
        final type = SmtcEventType.fromCode(code);
        if (type != null) {
          out.add(SmtcEvent(type, value: pVal.value));
        }
      }
    } on Object {
      // 忽略原生读取异常。
    } finally {
      _free(pVal.cast<Uint8>());
    }
    return out;
  }

  @override
  void stop() {
    if (_stopped) return;
    _stopped = true;
    try {
      _stop();
    } on Object {
      // 忽略退出阶段原生异常。
    }
  }
}
