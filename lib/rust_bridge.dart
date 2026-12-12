// Process Bridge — gọi Rust CLI (gmtp_downloader.exe) để tải file phân đoạn.
// exe được place cùng thư mục với executable Flutter khi build (thư mục publish).
// Rust in tiến độ JSON lên stdout; Dart parse và cập nhật UI.

import 'dart:convert';
import 'dart:io';

/// Dữ liệu tiến độ (Dart side)
class DownloadProgressData {
  final int bytesDone;
  final int totalBytes;
  final double speedBps;
  final int segmentCount;
  final int activeSegments;
  final int overallPercent;

  DownloadProgressData({
    required this.bytesDone,
    required this.totalBytes,
    required this.speedBps,
    required this.segmentCount,
    required this.activeSegments,
    required this.overallPercent,
  });
}

class ProcessBridge {
  static final ProcessBridge _instance = ProcessBridge._internal();
  factory ProcessBridge() => _instance;
  ProcessBridge._internal();

  Process? _proc;
  bool _running = false;

  bool get isRunning => _running;

  /// Thư mục chứa exe Flutter (không phụ thuộc working directory) —
  /// để app chạy standalone từ bất kỳ thư mục nào.
  String get _exeDir {
    try {
      return File(Platform.resolvedExecutable).parent.path;
    } catch (_) {
      return Directory.current.path;
    }
  }

  /// Kiểm tra exe có tồn tại
  Future<bool> exists() async {
    final exeDir = _exeDir;
    final candidates = <String>[
      '$exeDir/gmtp_downloader.exe',
      '${Directory.current.path}/gmtp_downloader.exe',
      'gmtp_downloader.exe',
    ];
    for (final path in candidates) {
      if (await File(path).exists()) return true;
    }
    return false;
  }

  /// Bắt đầu tải file. Trả về Stream<DownloadProgressData>.
  Stream<DownloadProgressData> downloadStart({
    required String url,
    required String dest,
    required int segments,
  }) async* {
    final exeDir = _exeDir;
    var exePath = '$exeDir/gmtp_downloader.exe';
    if (!await File(exePath).exists()) {
      // Fallback: thư mục hiện hành / PATH
      final cwdPath = '${Directory.current.path}/gmtp_downloader.exe';
      if (await File(cwdPath).exists()) {
        exePath = cwdPath;
      } else if (await File('gmtp_downloader.exe').exists()) {
        exePath = 'gmtp_downloader.exe';
      } else {
        return;
      }
    }

    _running = true;

    try {
      _proc = await Process.start(
        exePath,
        [url, dest, segments.toString()],
        runInShell: false,
      );

      // Đọc stdout dòng by dòng
      await for (final line in _proc!.stdout.transform(utf8.decoder).transform(const LineSplitter())) {
        if (line.trim().isEmpty) continue;
        final data = _parseJson(line);
        if (data != null) {
          yield data;
          if (data.overallPercent >= 100) break;
        }
      }
    } finally {
      _running = false;
      await _proc?.kill();
      _proc = null;
    }
  }

  /// Hủy tải
  Future<void> cancel() async {
    _running = false;
    await _proc?.kill();
    _proc = null;
  }

  DownloadProgressData? _parseJson(String line) {
    try {
      final m = jsonDecode(line) as Map<String, dynamic>;
      return DownloadProgressData(
        bytesDone: (m['bytes_done'] as num).toInt(),
        totalBytes: (m['total_bytes'] as num).toInt(),
        speedBps: (m['speed_bps'] as num).toDouble(),
        segmentCount: (m['segment_count'] as num).toInt(),
        activeSegments: (m['active_segments'] as num).toInt(),
        overallPercent: (m['overall_percent'] as num).toInt(),
      );
    } catch (_) {
      return null;
    }
  }
}
