import 'dart:io';

import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import 'lyric_painter.dart';
import 'models.dart';
import 'templates.dart';

class ExportConfig {
  final int width;
  final int height;
  final int fps;
  final String audioPath;
  final List<LyricLine> lyricLines;
  final List<CodeLine> codeLines;
  final LyricTemplate template;
  final Duration duration;

  const ExportConfig({
    required this.width,
    required this.height,
    required this.fps,
    required this.audioPath,
    required this.lyricLines,
    required this.codeLines,
    required this.template,
    required this.duration,
  });

  /// Bitrate video theo độ phân giải: nét mà không phình file quá mức.
  int get bitrate => width >= 1080 ? 12_000_000 : 6_000_000;
}

/// Export video MP4.
///
/// iOS/Android: render frame raw RGBA ở Dart rồi gửi qua MethodChannel
/// cho encoder phần cứng native (AVAssetWriter / MediaCodec) ghép nhạc.
/// Gửi raw thay vì PNG để bỏ chi phí nén/giải nén từng frame.
/// Windows/Linux/macOS: ghi frame PNG ra thư mục tạm rồi gọi ffmpeg.
class ExportService {
  static const MethodChannel _channel =
      MethodChannel('com.vortex.code_lyrics/export');

  bool _cancelled = false;

  void cancel() {
    _cancelled = true;
    _channel.invokeMethod('cancelExport').catchError((_) => null);
  }

  Future<String> exportVideo(
    ExportConfig config, {
    void Function(double progress, String stage)? onProgress,
  }) async {
    _cancelled = false;
    clearPainterCache();
    final docs = await getApplicationDocumentsDirectory();
    final stamp = DateTime.now().millisecondsSinceEpoch;
    final outputPath = p.join(docs.path, 'code_lyrics_$stamp.mp4');

    if (Platform.isWindows || Platform.isLinux || Platform.isMacOS) {
      return _exportWithFfmpeg(config, outputPath, onProgress: onProgress);
    }
    return _exportNative(config, outputPath, onProgress: onProgress);
  }

  Future<String> _exportNative(
    ExportConfig config,
    String outputPath, {
    void Function(double progress, String stage)? onProgress,
  }) async {
    final totalFrames =
        (config.duration.inMilliseconds * config.fps / 1000).ceil();
    if (totalFrames <= 0) {
      throw StateError('Thời lượng nhạc bằng 0, không export được.');
    }
    await _channel.invokeMethod('startExport', {
      'width': config.width,
      'height': config.height,
      'fps': config.fps,
      'bitrate': config.bitrate,
      'audioPath': config.audioPath,
      'outputPath': outputPath,
    });
    try {
      for (var frame = 0; frame < totalFrames; frame++) {
        if (_cancelled) throw StateError('Đã hủy export.');
        final t = Duration(milliseconds: (frame * 1000 / config.fps).round());
        final rgba = await renderFrameRgba(
          lyricLines: config.lyricLines,
          codeLines: config.codeLines,
          time: t,
          template: config.template,
          width: config.width,
          height: config.height,
        );
        await _channel.invokeMethod('sendFrame', {
          'rgba': rgba,
          'ptsMs': t.inMilliseconds,
        });
        onProgress?.call((frame + 1) / totalFrames, 'Đang render frame');
      }
      final result = await _channel.invokeMethod<String>('finishExport');
      return result ?? outputPath;
    } catch (_) {
      await _channel.invokeMethod('cancelExport').catchError((_) => null);
      rethrow;
    }
  }

  Future<String> _exportWithFfmpeg(
    ExportConfig config,
    String outputPath, {
    void Function(double progress, String stage)? onProgress,
  }) async {
    final totalFrames =
        (config.duration.inMilliseconds * config.fps / 1000).ceil();
    if (totalFrames <= 0) {
      throw StateError('Thời lượng nhạc bằng 0, không export được.');
    }
    final tmp = await getTemporaryDirectory();
    final framesDir = Directory(p.join(tmp.path, 'code_lyrics_frames_$pid'));
    await framesDir.create(recursive: true);
    try {
      for (var frame = 0; frame < totalFrames; frame++) {
        if (_cancelled) throw StateError('Đã hủy export.');
        final t = Duration(milliseconds: (frame * 1000 / config.fps).round());
        final png = await renderFramePngLyric(
          lyricLines: config.lyricLines,
          codeLines: config.codeLines,
          time: t,
          template: config.template,
          width: config.width,
          height: config.height,
        );
        final name = 'frame${frame.toString().padLeft(5, '0')}.png';
        await File(p.join(framesDir.path, name)).writeAsBytes(png);
        onProgress?.call((frame + 1) / totalFrames * 0.9, 'Đang render frame');
      }
      onProgress?.call(0.95, 'Đang ghép nhạc bằng ffmpeg');
      final result = await Process.run('ffmpeg', [
        '-y',
        '-framerate', '${config.fps}',
        '-i', p.join(framesDir.path, 'frame%05d.png'),
        '-i', config.audioPath,
        '-c:v', 'libx264',
        '-b:v', '${config.bitrate}',
        '-pix_fmt', 'yuv420p',
        '-c:a', 'aac',
        '-shortest',
        outputPath,
      ]);
      if (result.exitCode != 0) {
        throw StateError(
            'ffmpeg lỗi (cần cài ffmpeg và thêm vào PATH): ${result.stderr}');
      }
      onProgress?.call(1.0, 'Xong');
      return outputPath;
    } finally {
      if (await framesDir.exists()) {
        await framesDir.delete(recursive: true);
      }
    }
  }
}
