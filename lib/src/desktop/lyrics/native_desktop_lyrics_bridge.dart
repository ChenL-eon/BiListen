import 'dart:convert';
import 'dart:ffi';

import 'desktop_lyrics_bridge.dart';

// 纯 dart:ffi 调用自研 `bilisten_lyrics.dll`，UTF-8 缓冲复用系统 msvcrt.dll 的 malloc/free
// 在同一 CRT 内成对分配释放（不引入未授权的 package:ffi）。
typedef _MallocNative = Pointer<Uint8> Function(IntPtr size);
typedef _FreeNative = Void Function(Pointer<Uint8> ptr);

typedef _ShowNative = Uint32 Function(
  Int64 ownerHwnd,
  Int64 x,
  Int64 y,
  Int32 fontScalePercent,
);
typedef _UpdateNative = Void Function(
  Pointer<Uint8> cur,
  Pointer<Uint8> next,
  Int32 hasLyric,
);
typedef _SetBoolNative = Void Function(Int32 value);
typedef _PollEventNative = Int32 Function(Pointer<Int64> outValue);
typedef _GetBoundsNative = Uint32 Function(
  Pointer<Int64> outX,
  Pointer<Int64> outY,
  Pointer<Int32> outScale,
);
typedef _DestroyNative = Void Function();

/// `bilisten_lyrics.dll` 的 `dart:ffi` 桥接实现。
///
/// 铁律 8：只在 `Platform.isWindows && FLUTTER_TEST != 'true'` 时由桌面 provider 显式创建；
/// Android、Linux CI `flutter test` 绝不加载本 DLL。
class NativeDesktopLyricsBridge implements DesktopLyricsBridge {
  NativeDesktopLyricsBridge._(DynamicLibrary lib)
    : _show = lib.lookupFunction<_ShowNative, int Function(int, int, int, int)>(
        'bilisten_lyrics_show',
      ),
      _update = lib
          .lookupFunction<
            _UpdateNative,
            void Function(Pointer<Uint8>, Pointer<Uint8>, int)
          >('bilisten_lyrics_update'),
      _setLocked = lib.lookupFunction<_SetBoolNative, void Function(int)>(
        'bilisten_lyrics_set_locked',
      ),
      _setVisible = lib.lookupFunction<_SetBoolNative, void Function(int)>(
        'bilisten_lyrics_set_visible',
      ),
      _pollEvent = lib
          .lookupFunction<_PollEventNative, int Function(Pointer<Int64>)>(
            'bilisten_lyrics_poll_event',
          ),
      _getBounds = lib
          .lookupFunction<
            _GetBoundsNative,
            int Function(Pointer<Int64>, Pointer<Int64>, Pointer<Int32>)
          >('bilisten_lyrics_get_bounds'),
      _destroy = lib.lookupFunction<_DestroyNative, void Function()>(
        'bilisten_lyrics_destroy',
      ) {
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

  final int Function(int, int, int, int) _show;
  final void Function(Pointer<Uint8>, Pointer<Uint8>, int) _update;
  final void Function(int) _setLocked;
  final void Function(int) _setVisible;
  final int Function(Pointer<Int64>) _pollEvent;
  final int Function(Pointer<Int64>, Pointer<Int64>, Pointer<Int32>) _getBounds;
  final void Function() _destroy;

  bool _disposed = false;

  static NativeDesktopLyricsBridge? tryOpen({
    String libraryName = 'bilisten_lyrics.dll',
  }) {
    try {
      final lib = DynamicLibrary.open(libraryName);
      return NativeDesktopLyricsBridge._(lib);
    } on Object {
      return null;
    }
  }

  Pointer<Uint8> _allocCString(String value) {
    final bytes = utf8.encode(value);
    final ptr = _malloc(bytes.length + 1);
    if (ptr == nullptr) {
      throw StateError('bilisten_lyrics: UTF-8 buffer allocation failed');
    }
    final view = ptr.asTypedList(bytes.length + 1);
    view.setRange(0, bytes.length, bytes);
    view[bytes.length] = 0;
    return ptr;
  }

  @override
  bool show({
    required int ownerHwnd,
    int? x,
    int? y,
    required int fontScalePercent,
  }) {
    if (_disposed) return false;
    try {
      return _show(ownerHwnd, x ?? -1, y ?? -1, fontScalePercent) == 0;
    } on Object {
      return false;
    }
  }

  @override
  void update({
    required String currentLine,
    required String nextLine,
    required bool hasLyric,
  }) {
    if (_disposed) return;
    Pointer<Uint8>? pCur;
    Pointer<Uint8>? pNext;
    try {
      pCur = _allocCString(currentLine);
      pNext = _allocCString(nextLine);
      _update(pCur, pNext, hasLyric ? 1 : 0);
    } on Object {
      // 原生更新失败安全忽略。
    } finally {
      if (pCur != null && pCur != nullptr) _free(pCur);
      if (pNext != null && pNext != nullptr) _free(pNext);
    }
  }

  @override
  void setLocked(bool locked) {
    if (_disposed) return;
    try {
      _setLocked(locked ? 1 : 0);
    } on Object {
      // ignore
    }
  }

  @override
  void setVisible(bool visible) {
    if (_disposed) return;
    try {
      _setVisible(visible ? 1 : 0);
    } on Object {
      // ignore
    }
  }

  @override
  DesktopLyricsEvent? pollEvent() {
    if (_disposed) return null;
    // 用栈上固定分配的小结构避免每次 malloc：通过 malloc 8 字节并 finally 释放。
    final pVal = _malloc(8);
    if (pVal == nullptr) return null;
    try {
      final code = _pollEvent(pVal.cast<Int64>());
      if (code == 0) return null;
      final value = pVal.cast<Int64>().value;
      return DesktopLyricsEvent(code, value);
    } on Object {
      return null;
    } finally {
      _free(pVal);
    }
  }

  @override
  DesktopLyricsBounds? getBounds() {
    if (_disposed) return null;
    final pMem = _malloc(16 + 4);
    if (pMem == nullptr) return null;
    try {
      final pX = pMem.cast<Int64>();
      final pY = (pMem + 8).cast<Int64>();
      final pScale = (pMem + 16).cast<Int32>();
      final ok = _getBounds(pX, pY, pScale);
      if (ok == 0) return null;
      return DesktopLyricsBounds(
        x: pX.value,
        y: pY.value,
        fontScalePercent: pScale.value,
      );
    } on Object {
      return null;
    } finally {
      _free(pMem);
    }
  }

  @override
  void dispose() {
    if (_disposed) return;
    _disposed = true;
    try {
      _destroy();
    } on Object {
      // ignore
    }
  }
}
