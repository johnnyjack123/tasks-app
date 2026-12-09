/// The few Win32 calls the wallpaper backdrop needs; not worth a full
/// binding package.
library;

import 'dart:ffi';
import 'dart:io' show pid;
import 'dart:ui' show Rect;

import 'package:ffi/ffi.dart';

final class _Rect extends Struct {
  @Int32()
  external int left;
  @Int32()
  external int top;
  @Int32()
  external int right;
  @Int32()
  external int bottom;
}

final class _Point extends Struct {
  @Int32()
  external int x;
  @Int32()
  external int y;
}

final class _MonitorInfo extends Struct {
  @Uint32()
  external int cbSize;
  external _Rect rcMonitor;
  external _Rect rcWork;
  @Uint32()
  external int dwFlags;
}

final DynamicLibrary _user32 = DynamicLibrary.open('user32.dll');
final DynamicLibrary _advapi32 = DynamicLibrary.open('advapi32.dll');

final _findWindowEx = _user32
    .lookupFunction<
      IntPtr Function(IntPtr, IntPtr, Pointer<Utf16>, Pointer<Utf16>),
      int Function(int, int, Pointer<Utf16>, Pointer<Utf16>)
    >('FindWindowExW');

final _getWindowThreadProcessId = _user32
    .lookupFunction<
      Uint32 Function(IntPtr, Pointer<Uint32>),
      int Function(int, Pointer<Uint32>)
    >('GetWindowThreadProcessId');

final _getClientRect = _user32
    .lookupFunction<
      Int32 Function(IntPtr, Pointer<_Rect>),
      int Function(int, Pointer<_Rect>)
    >('GetClientRect');

final _clientToScreen = _user32
    .lookupFunction<
      Int32 Function(IntPtr, Pointer<_Point>),
      int Function(int, Pointer<_Point>)
    >('ClientToScreen');

final _monitorFromWindow = _user32
    .lookupFunction<IntPtr Function(IntPtr, Uint32), int Function(int, int)>(
      'MonitorFromWindow',
    );

final _getMonitorInfo = _user32
    .lookupFunction<
      Int32 Function(IntPtr, Pointer<_MonitorInfo>),
      int Function(int, Pointer<_MonitorInfo>)
    >('GetMonitorInfoW');

final _regGetValue = _advapi32
    .lookupFunction<
      Int32 Function(
        IntPtr,
        Pointer<Utf16>,
        Pointer<Utf16>,
        Uint32,
        Pointer<Uint32>,
        Pointer<Void>,
        Pointer<Uint32>,
      ),
      int Function(
        int,
        Pointer<Utf16>,
        Pointer<Utf16>,
        int,
        Pointer<Uint32>,
        Pointer<Void>,
        Pointer<Uint32>,
      )
    >('RegGetValueW');

const _monitorDefaultToNearest = 2;
const _rrfRtRegSz = 0x2;

// HKEY_CURRENT_USER is ((HKEY)(ULONG_PTR)((LONG)0x80000001)): sign-extended
// to pointer width.
final int _hkeyCurrentUser = 0x80000001.toSigned(32);

/// This process's top-level window as created by the Flutter runner, or
/// null if there is none (yet).
int? findRunnerWindow() {
  final className = 'FLUTTER_RUNNER_WIN32_WINDOW'.toNativeUtf16();
  final owner = calloc<Uint32>();
  try {
    var hwnd = 0;
    while (true) {
      hwnd = _findWindowEx(0, hwnd, className, nullptr);
      if (hwnd == 0) return null;
      _getWindowThreadProcessId(hwnd, owner);
      if (owner.value == pid) return hwnd;
    }
  } finally {
    calloc
      ..free(className)
      ..free(owner);
  }
}

/// Screen rectangles, in physical pixels, of [hwnd]'s client area and of
/// the monitor it is mostly on; null if the window is gone.
({Rect client, Rect monitor})? windowGeometry(int hwnd) {
  final rect = calloc<_Rect>();
  final origin = calloc<_Point>();
  final info = calloc<_MonitorInfo>()..ref.cbSize = sizeOf<_MonitorInfo>();
  try {
    if (_getClientRect(hwnd, rect) == 0) return null;
    if (_clientToScreen(hwnd, origin) == 0) return null;
    final monitor = _monitorFromWindow(hwnd, _monitorDefaultToNearest);
    if (monitor == 0 || _getMonitorInfo(monitor, info) == 0) return null;
    final m = info.ref.rcMonitor;
    final x = origin.ref.x.toDouble();
    final y = origin.ref.y.toDouble();
    return (
      client: Rect.fromLTWH(
        x,
        y,
        (rect.ref.right - rect.ref.left).toDouble(),
        (rect.ref.bottom - rect.ref.top).toDouble(),
      ),
      monitor: Rect.fromLTRB(
        m.left.toDouble(),
        m.top.toDouble(),
        m.right.toDouble(),
        m.bottom.toDouble(),
      ),
    );
  } finally {
    calloc
      ..free(rect)
      ..free(origin)
      ..free(info);
  }
}

/// A string value under HKEY_CURRENT_USER, or null if it cannot be read.
String? readUserRegistryString(String key, String value) {
  final keyName = key.toNativeUtf16();
  final valueName = value.toNativeUtf16();
  final size = calloc<Uint32>()..value = 512;
  final data = calloc<Uint16>(256);
  try {
    final status = _regGetValue(
      _hkeyCurrentUser,
      keyName,
      valueName,
      _rrfRtRegSz,
      nullptr,
      data.cast(),
      size,
    );
    if (status != 0) return null;
    return data.cast<Utf16>().toDartString();
  } finally {
    calloc
      ..free(keyName)
      ..free(valueName)
      ..free(size)
      ..free(data);
  }
}
