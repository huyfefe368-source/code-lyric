import 'dart:math' as math;

import 'package:whisper_ggml/whisper_ggml.dart';

import 'models.dart';

/// Nhận diện lyrics bằng whisper.cpp chạy ngay trên máy.
///
/// Lần đầu chạy cần mạng để tải model (whisper_ggml tự tải và cache),
/// các lần sau chạy offline.
class WhisperService {
  final WhisperController _controller = WhisperController();

  /// Transcribe file nhạc thành các dòng lyrics có timing từng từ.
  ///
  /// [lang] dùng 'auto' để tự nhận diện, hoặc mã ngôn ngữ như 'vi', 'en'.
  Future<List<LyricLine>> transcribeFile(
    String audioPath, {
    String lang = 'auto',
    WhisperModel model = WhisperModel.base,
    void Function(int percent)? onProgress,
  }) async {
    final result = await _controller.transcribe(
      model: model,
      audioPath: audioPath,
      lang: lang,
      withSegments: true,
      splitOnWord: true,
      // Giữ model trong RAM để lần nhận diện sau khỏi tải lại từ đĩa.
      keepModelLoaded: true,
      onProgress: onProgress,
    );
    final segments = result?.transcription.segments ?? const [];
    final words = <LyricWord>[];
    for (final seg in segments) {
      final text = seg.text.trim();
      if (text.isEmpty) continue;
      // splitOnWord trả mỗi segment một từ; vẫn tách phòng trường hợp
      // segment chứa nhiều từ.
      final parts = text.split(RegExp(r'\s+')).where((p) => p.isNotEmpty).toList();
      if (parts.length == 1) {
        words.add(LyricWord(text: parts.first, start: seg.fromTs, end: seg.toTs));
      } else {
        final totalUs = math.max(1, (seg.toTs - seg.fromTs).inMicroseconds);
        for (var i = 0; i < parts.length; i++) {
          final s = seg.fromTs + Duration(microseconds: totalUs * i ~/ parts.length);
          final e = seg.fromTs + Duration(microseconds: totalUs * (i + 1) ~/ parts.length);
          words.add(LyricWord(text: parts[i], start: s, end: e));
        }
      }
    }
    if (words.isEmpty) {
      final text = (result?.transcription.text ?? '').trim();
      if (text.isEmpty) return const [];
      return [LyricLine([LyricWord(text: text, start: Duration.zero, end: const Duration(seconds: 5))])];
    }
    return groupWordsIntoLines(words);
  }

  Future<void> releaseModel() => _controller.releaseModel();
}

/// Gom các từ thành dòng: ngắt khi lặng hơn 0.6s, đủ 7 từ,
/// hoặc từ kết thúc bằng dấu câu.
List<LyricLine> groupWordsIntoLines(List<LyricWord> words) {
  final lines = <LyricLine>[];
  var current = <LyricWord>[];
  for (var i = 0; i < words.length; i++) {
    current.add(words[i]);
    final isLast = i == words.length - 1;
    final gap = isLast
        ? Duration.zero
        : words[i + 1].start - words[i].end;
    final endsSentence = RegExp(r'[.!?…]$').hasMatch(words[i].text);
    if (isLast || gap > const Duration(milliseconds: 600) || current.length >= 7 || endsSentence) {
      lines.add(LyricLine(List.of(current)));
      current = [];
    }
  }
  return lines;
}

/// Căn lyrics nhập tay theo thời lượng bài hát (chia đều).
///
/// Dùng khi Whisper nghe sai hoặc người dùng dán lyrics sẵn.
/// Mỗi dòng trong [text] là một dòng hát; thời gian chia tỉ lệ theo số từ.
List<LyricLine> alignManualLyrics(String text, Duration totalDuration) {
  final rawLines = text
      .split('\n')
      .map((l) => l.trim())
      .where((l) => l.isNotEmpty)
      .toList();
  if (rawLines.isEmpty || totalDuration <= Duration.zero) return const [];
  final wordCounts = rawLines
      .map((l) => l.split(RegExp(r'\s+')).where((w) => w.isNotEmpty).length)
      .toList();
  final totalWords = wordCounts.fold<int>(0, (a, b) => a + b);
  if (totalWords == 0) return const [];
  final totalUs = totalDuration.inMicroseconds;
  final result = <LyricLine>[];
  var cursorUs = 0;
  for (var li = 0; li < rawLines.length; li++) {
    final parts = rawLines[li].split(RegExp(r'\s+')).where((w) => w.isNotEmpty).toList();
    final lineUs = totalUs * wordCounts[li] ~/ totalWords;
    final words = <LyricWord>[];
    for (var wi = 0; wi < parts.length; wi++) {
      final s = cursorUs + lineUs * wi ~/ parts.length;
      final e = cursorUs + lineUs * (wi + 1) ~/ parts.length;
      words.add(LyricWord(
        text: parts[wi],
        start: Duration(microseconds: s),
        end: Duration(microseconds: e),
      ));
    }
    result.add(LyricLine(words));
    cursorUs += lineUs;
  }
  return result;
}
