// Win32 helpers: vùng làm việc màn hình (trừ Taskbar) + dung lượng trống ổ đĩa.
// Dùng dart:ffi gọi trực tiếp user32/kernel32 để tránh phụ thuộc API của package win32.

import 'dart:ffi';
import 'dart:ui' as ui;
import 'package:ffi/ffi.dart';
import 'package:screen_retriever/screen_retriever.dart';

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

/// Vùng làm việc (work area) = màn hình trừ Taskbar, kèm góc trên-trái của vùng đó.
/// Trả về Size/Offset theo logical px (đã chia devicePixelRatio).
({ui.Size size, ui.Offset position}) getWorkAreaRect() {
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
        final dpr = ui.PlatformDispatcher.instance.views.isNotEmpty
            ? ui.PlatformDispatcher.instance.views.first.devicePixelRatio
            : 1.0;
        return (
          size: ui.Size(
            (rect.ref.right - rect.ref.left) / dpr,
            (rect.ref.bottom - rect.ref.top) / dpr,
          ),
          position: ui.Offset(rect.ref.left / dpr, rect.ref.top / dpr),
        );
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
  if (view == null) {
    return (size: const ui.Size(1280, 720), position: ui.Offset.zero);
  }
  final dpr = view.devicePixelRatio;
  return (
    size: ui.Size(view.physicalSize.width / dpr, view.physicalSize.height / dpr - 48),
    position: ui.Offset.zero,
  );
}

/// Kích thước vùng làm việc (work area) = màn hình trừ Taskbar.
ui.Size getWorkAreaSize() => getWorkAreaRect().size;

/// Thông tin vùng hiển thị khả dụng của màn hình chính:
/// - Ưu tiên `screenRetriever.getPrimaryDisplay()` -> visibleSize/visiblePosition
///   (visibleSize ĐÃ trừ Taskbar, khác `size` là toàn bộ màn hình).
/// - Fallback: Win32 SPI_GETWORKAREA.
Future<({ui.Size visibleSize, ui.Offset visiblePosition})> getVisibleDisplay() async {
  try {
    final display = await screenRetriever.getPrimaryDisplay();
    if (display != null && display.visibleSize != null) {
      return (
        visibleSize: display.visibleSize!,
        visiblePosition: display.visiblePosition ?? ui.Offset.zero,
      );
    }
  } catch (_) {
    // Fallback bên dưới
  }
  final rect = getWorkAreaRect();
  return (visibleSize: rect.size, visiblePosition: rect.position);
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
