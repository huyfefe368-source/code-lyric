import 'dart:io';

import 'package:code_lyrics/lyric_painter.dart';
import 'package:code_lyrics/lyrics_to_code.dart';
import 'package:code_lyrics/models.dart';
import 'package:code_lyrics/templates.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('render frame mẫu cho mọi template', () async {
    // Môi trường test mặc định dùng font khối; nạp font thật để kiểm tra chữ.
    Future<void> loadFont(String family, String path) async {
      final bytes = await File(path).readAsBytes();
      final loader = FontLoader(family)
        ..addFont(Future.value(ByteData.sublistView(bytes)));
      await loader.load();
    }

    await loadFont(
        'monospace', '/usr/share/fonts/truetype/dejavu/DejaVuSansMono.ttf');
    await loadFont(
        'sans-serif', '/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf');
    LyricLine line(String text, int startSec) {
      final words = text.split(' ');
      final step = 3000 ~/ words.length;
      return LyricLine([
        for (var i = 0; i < words.length; i++)
          LyricWord(
            text: words[i],
            start: Duration(milliseconds: startSec * 1000 + i * step),
            end: Duration(milliseconds: startSec * 1000 + (i + 1) * step),
          ),
      ]);
    }

    final lyricLines = [
      line('hold me tight', 0),
      line('then let me go', 3),
      line('he loves me not', 6),
      line('you gotta say that youre sorry', 9),
    ];
    final codeLines = lyricsToCodeLines(lyricLines);
    final outDir = Directory('build/sample_frames');
    await outDir.create(recursive: true);

    for (final template in LyricTemplate.all) {
      final png = await renderFramePngLyric(
        lyricLines: lyricLines,
        codeLines: codeLines,
        time: const Duration(milliseconds: 4500),
        template: template,
        width: 720,
        height: 1280,
      );
      final file = File('${outDir.path}/${template.id}.png');
      await file.writeAsBytes(png);
      expect(png.length, greaterThan(1000), reason: template.id);
    }
  });
}
