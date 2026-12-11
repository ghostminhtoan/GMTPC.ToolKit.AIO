// Win32 helpers: vùng làm việc màn hình (trừ Taskbar) + dung lượng trống ổ đĩa.
// Dùng dart:ffi gọi trực tiếp user32/kernel32 để tránh phụ thuộc API của package win32.

import 'dart:ffi';
import 'dart:ui' as ui;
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

/// Kích thước vùng làm việc (work area) = màn hình trừ Taskbar.
/// Trả về Size theo logical px (đã chia devicePixelRatio). Fallback: display size - 48px taskbar.
ui.Size getWorkAreaSize() {
  try {
    final user32 = DynamicLibrary.open('user32.dll');
    // SystemParametersInfoW(SPI_GETWORKAREA = 0x002F, 0, &rect, 0)
    final fn = user32
        .lookupFunction<
          Int32 Function(Uint32, Uint32, Pointer<_Rect>, Uint32),
          int Function(int, int, Pointer<_Rect>, int)
        >('SystemParametersInfoW');
    final rect = calloc<_Rect>();
    try {
      final ok = fn(0x002F, 0, rect, 0);
      if (ok != 0 && rect.ref.right > rect.ref.left) {
        final w = (rect.ref.right - rect.ref.left).toDouble();
        final h = (rect.ref.bottom - rect.ref.top).toDouble();
        final dpr = ui.PlatformDispatcher.instance.views.isNotEmpty
            ? ui.PlatformDispatcher.instance.views.first.devicePixelRatio
            : 1.0;
        return ui.Size(w / dpr, h / dpr);
      }
    } finally {
      calloc.free(rect);
    }
  } catch (_) {
    // Fallback bên dưới
  }
  final view = ui.PlatformDispatcher.instance.views.isNotEmpty
      ? ui.PlatformDispatcher.instance.views.first
      : null;
  if (view == null) return const ui.Size(1280, 720);
  final dpr = view.devicePixelRatio;
  return ui.Size(view.physicalSize.width / dpr, view.physicalSize.height / dpr - 48);
}

/// Dung lượng trống (bytes) của root ổ đĩa, VD "C:\\". Trả về null nếu lỗi.
int? getDiskFreeBytes(String root) {
  try {
    final kernel32 = DynamicLibrary.open('kernel32.dll');
    final fn = kernel32
        .lookupFunction<
          Int32 Function(
            Pointer<Utf16>,
            Pointer<Uint64>,
            Pointer<Uint64>,
            Pointer<Uint64>,
          ),
          int Function(
            Pointer<Utf16>,
            Pointer<Uint64>,
            Pointer<Uint64>,
            Pointer<Uint64>,
          )
        >('GetDiskFreeSpaceExW');
    final rootPtr = root.toNativeUtf16();
    final avail = calloc<Uint64>();
    final total = calloc<Uint64>();
    final freeTotal = calloc<Uint64>();
    try {
      final ok = fn(rootPtr, avail, total, freeTotal);
      if (ok == 0) return null;
      return avail.value;
    } finally {
      malloc.free(rootPtr);
      calloc.free(avail);
      calloc.free(total);
      calloc.free(freeTotal);
    }
  } catch (_) {
    return null;
  }
}

String formatGB(int bytes) {
  final gb = bytes / (1024 * 1024 * 1024);
  return '${gb.toStringAsFixed(2)} GB';
}
