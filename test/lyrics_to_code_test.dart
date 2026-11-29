import 'package:code_lyrics/lyrics_to_code.dart';
import 'package:code_lyrics/models.dart';
import 'package:code_lyrics/templates.dart';
import 'package:code_lyrics/whisper_service.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('lyricLineToCode', () {
    test('hold me tight -> hold(me, "tight")', () {
      expect(lyricLineToCode('hold me tight'), 'hold(me, "tight")');
    });

    test('he loves me not -> he.loves(me, "not")', () {
      expect(lyricLineToCode('he loves me not'), 'he.loves(me, "not")');
    });

    test('then let me go -> .then(() => letMeGo())', () {
      expect(lyricLineToCode('then let me go'), '.then(() => letMeGo())');
    });

    test('một từ -> word();', () {
      expect(lyricLineToCode('hello'), 'hello();');
    });

    test('hai từ -> w1(w2)', () {
      expect(lyricLineToCode('say sorry'), 'say(sorry)');
    });

    test('dòng trống -> comment', () {
      expect(lyricLineToCode('   '), '// ...');
    });
  });

  group('tokenizeCode', () {
    test('string được tô là stringLit', () {
      final tokens = tokenizeCode('hold(me, "tight")');
      final str = tokens.where((t) => t.kind == TokenKind.stringLit);
      expect(str.single.text, '"tight"');
    });

    test('then là keyword', () {
      final tokens = tokenizeCode('.then(() => letMeGo())');
      expect(
        tokens.any((t) => t.text == 'then' && t.kind == TokenKind.keyword),
        isTrue,
      );
    });

    test('ghép token lại đúng chuỗi gốc', () {
      const code = 'he.loves(me, "not")';
      expect(tokenizeCode(code).map((t) => t.text).join(), code);
    });
  });

  group('alignManualLyrics', () {
    test('chia đều thời gian theo số từ', () {
      final lines = alignManualLyrics(
        'hold me tight\nthen let me go',
        const Duration(seconds: 10),
      );
      expect(lines.length, 2);
      expect(lines.first.start, Duration.zero);
      expect(lines.last.end.inSeconds, closeTo(10, 1));
    });

    test('text trống -> danh sách trống', () {
      expect(alignManualLyrics('', const Duration(seconds: 10)), isEmpty);
    });
  });

  group('templates', () {
    test('có đủ các kiểu mẫu lyric', () {
      final styles = LyricTemplate.all.map((t) => t.style).toSet();
      expect(styles, containsAll(<LyricStyle>[
        LyricStyle.codeTyping,
        LyricStyle.karaoke,
        LyricStyle.centerPop,
        LyricStyle.subtitle,
        LyricStyle.neonGlow,
        LyricStyle.typewriter,
        LyricStyle.stackScroll,
        LyricStyle.beatPulse,
      ]));
      expect(LyricTemplate.all.length, greaterThanOrEqualTo(10));
    });

    test('activeWordIndex tìm đúng từ đang hát', () {
      const line = LyricLine([
        LyricWord(text: 'hold', start: Duration.zero, end: Duration(milliseconds: 300)),
        LyricWord(
            text: 'me',
            start: Duration(milliseconds: 300),
            end: Duration(milliseconds: 600)),
        LyricWord(
            text: 'tight',
            start: Duration(milliseconds: 600),
            end: Duration(milliseconds: 900)),
      ]);
      expect(activeWordIndex(line, const Duration(milliseconds: 450)), 1);
      expect(wordProgress(line.words[1], const Duration(milliseconds: 450)), 0.5);
    });
  });

  group('groupWordsIntoLines', () {
    test('ngắt dòng khi lặng hơn 0.6s', () {
      final words = [
        const LyricWord(
            text: 'hold', start: Duration.zero, end: Duration(milliseconds: 300)),
        const LyricWord(
            text: 'me',
            start: Duration(milliseconds: 300),
            end: Duration(milliseconds: 500)),
        const LyricWord(
            text: 'tight',
            start: Duration(milliseconds: 1500),
            end: Duration(milliseconds: 1800)),
      ];
      final lines = groupWordsIntoLines(words);
      expect(lines.length, 2);
      expect(lines.first.text, 'hold me');
      expect(lines.last.text, 'tight');
    });
  });
}
