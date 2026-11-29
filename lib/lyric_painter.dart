import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import 'code_painter.dart';
import 'models.dart';
import 'templates.dart';

/// Cache TextPainter đã layout để không layout lại mỗi frame.
/// Khóa gồm text + thuộc tính style + chiều rộng tối đa.
final Map<String, TextPainter> _painterCache = {};

TextPainter _cachedPainter(String text, TextStyle style, double maxWidth) {
  final key =
      '$text|${style.fontFamily}|${style.fontSize}|${style.fontWeight}|${style.color}|$maxWidth';
  final hit = _painterCache[key];
  if (hit != null) return hit;
  final tp = TextPainter(
    text: TextSpan(text: text, style: style),
    textDirection: TextDirection.ltr,
  )..layout(maxWidth: maxWidth);
  if (_painterCache.length > 600) _painterCache.clear();
  _painterCache[key] = tp;
  return tp;
}

void clearPainterCache() => _painterCache.clear();

class _WordBox {
  final LyricWord word;
  final TextPainter painter;
  final double x;
  final double y;
  const _WordBox(this.word, this.painter, this.x, this.y);
}

/// Xếp các từ của một dòng thành hàng (word wrap), căn giữa theo chiều ngang.
List<_WordBox> _layoutWords(
  LyricLine line,
  TextStyle style,
  double maxWidth,
  double spaceWidth,
) {
  final boxes = <_WordBox>[];
  final painters = line.words
      .map((w) => _cachedPainter(w.text, style, maxWidth))
      .toList();
  final lineHeight = (style.fontSize ?? 30) * 1.35;
  var rowStart = 0;
  var y = 0.0;
  while (rowStart < painters.length) {
    var rowWidth = 0.0;
    var rowEnd = rowStart;
    while (rowEnd < painters.length) {
      final w = painters[rowEnd].width + (rowEnd > rowStart ? spaceWidth : 0);
      if (rowWidth + w > maxWidth && rowEnd > rowStart) break;
      rowWidth += w;
      rowEnd++;
    }
    var x = (maxWidth - rowWidth) / 2;
    for (var i = rowStart; i < rowEnd; i++) {
      boxes.add(_WordBox(line.words[i], painters[i], x, y));
      x += painters[i].width + spaceWidth;
    }
    y += lineHeight;
    rowStart = rowEnd;
  }
  return boxes;
}

double _layoutHeight(List<_WordBox> boxes, double fontSize) {
  if (boxes.isEmpty) return 0;
  return boxes.last.y + fontSize * 1.35;
}

/// Painter chính cho mọi template lyric. Dùng chung cho xem trước và export
/// để hình khớp nhau.
class LyricFramePainter extends CustomPainter {
  final List<LyricLine> lyricLines;
  final List<CodeLine> codeLines;
  final Duration time;
  final LyricTemplate template;

  const LyricFramePainter({
    required this.lyricLines,
    required this.codeLines,
    required this.time,
    required this.template,
  });

  LyricLine? get _currentLine {
    LyricLine? current;
    for (final line in lyricLines) {
      if (line.start <= time) {
        current = line;
      } else {
        break;
      }
    }
    return current;
  }

  int get _currentIndex {
    var idx = -1;
    for (var i = 0; i < lyricLines.length; i++) {
      if (lyricLines[i].start <= time) {
        idx = i;
      } else {
        break;
      }
    }
    return idx;
  }

  @override
  void paint(Canvas canvas, Size size) {
    _paintBackground(canvas, size);
    if (template.style == LyricStyle.codeTyping) {
      final preset = template.codePreset ?? TemplatePreset.all.first;
      CodeFramePainter(lines: codeLines, time: time, preset: preset)
          .paint(canvas, size);
      return;
    }
    if (lyricLines.isEmpty) return;
    switch (template.style) {
      case LyricStyle.karaoke:
        _paintKaraoke(canvas, size);
        break;
      case LyricStyle.centerPop:
        _paintCenterPop(canvas, size, gradient: template.id == 'pop-gradient');
        break;
      case LyricStyle.subtitle:
        _paintSubtitle(canvas, size);
        break;
      case LyricStyle.neonGlow:
        _paintNeon(canvas, size);
        break;
      case LyricStyle.typewriter:
        _paintTypewriter(canvas, size);
        break;
      case LyricStyle.stackScroll:
        _paintStack(canvas, size);
        break;
      case LyricStyle.beatPulse:
        _paintBeat(canvas, size);
        break;
      case LyricStyle.codeTyping:
        break;
    }
  }

  void _paintBackground(Canvas canvas, Size size) {
    if (template.style == LyricStyle.codeTyping) return;
    final rect = Offset.zero & size;
    if (template.bgColor2 == null) {
      canvas.drawRect(rect, Paint()..color = template.bgColor);
    } else {
      final paint = Paint()
        ..shader = ui.Gradient.linear(
          Offset(0, 0),
          Offset(0, size.height),
          [template.bgColor, template.bgColor2!],
        );
      canvas.drawRect(rect, paint);
    }
  }

  TextStyle _baseStyle(double fontSize, Color color, {List<Shadow>? shadows}) {
    return TextStyle(
      fontFamily: template.fontFamily,
      fontSize: fontSize,
      fontWeight: template.fontWeight,
      color: color,
      shadows: shadows,
    );
  }

  double _fontSize(Size size) =>
      44 * (size.width / 1080) * 2.0 * template.fontSizeScale;

  void _paintKaraoke(Canvas canvas, Size size) {
    final idx = _currentIndex;
    if (idx < 0) return;
    final fontSize = _fontSize(size);
    final maxWidth = size.width * 0.86;
    final space = fontSize * 0.32;
    final baseStyle = _baseStyle(fontSize, template.primaryColor);
    final boxes = _layoutWords(lyricLines[idx], baseStyle, maxWidth, space);
    final totalH = _layoutHeight(boxes, fontSize);
    final originX = (size.width - maxWidth) / 2;
    final originY = (size.height - totalH) / 2;
    final active = activeWordIndex(lyricLines[idx], time);

    // Dòng trước/sau mờ nhỏ.
    _paintDimLine(canvas, size, idx - 1, originY - fontSize * 1.6, fontSize * 0.6);
    _paintDimLine(
        canvas, size, idx + 1, originY + totalH + fontSize * 0.4, fontSize * 0.6);

    for (var i = 0; i < boxes.length; i++) {
      final box = boxes[i];
      final pos = Offset(originX + box.x, originY + box.y);
      if (i < active) {
        _cachedPainter(box.word.text,
                _baseStyle(fontSize, template.highlightColor), maxWidth)
            .paint(canvas, pos);
      } else if (i == active) {
        box.painter.paint(canvas, pos);
        final p = wordProgress(box.word, time);
        canvas.save();
        canvas.clipRect(Rect.fromLTWH(
            pos.dx, pos.dy, box.painter.width * p, box.painter.height));
        _cachedPainter(box.word.text,
                _baseStyle(fontSize, template.highlightColor), maxWidth)
            .paint(canvas, pos);
        canvas.restore();
      } else {
        _cachedPainter(
                box.word.text,
                _baseStyle(
                    fontSize, template.primaryColor.withValues(alpha: 0.55)),
                maxWidth)
            .paint(canvas, pos);
      }
    }
  }

  void _paintDimLine(Canvas canvas, Size size, int index, double y, double fontSize) {
    if (index < 0 || index >= lyricLines.length) return;
    final style = _baseStyle(
        fontSize, template.secondaryColor.withValues(alpha: 0.6));
    final tp = _cachedPainter(lyricLines[index].text, style, size.width * 0.86);
    tp.paint(canvas, Offset((size.width - tp.width) / 2, y));
  }

  void _paintCenterPop(Canvas canvas, Size size, {required bool gradient}) {
    final line = _currentLine;
    if (line == null || line.words.isEmpty) return;
    final active = activeWordIndex(line, time).clamp(0, line.words.length - 1);
    final word = line.words[active];
    final p = wordProgress(word, time);
    final bounce = 1.0 + 0.22 * math.sin(p * math.pi) * (1 - p * 0.4);
    final fontSize = _fontSize(size) * bounce;

    TextStyle style;
    if (gradient) {
      style = TextStyle(
        fontFamily: template.fontFamily,
        fontSize: fontSize,
        fontWeight: template.fontWeight,
        foreground: Paint()
          ..shader = ui.Gradient.linear(
            Offset(0, 0),
            Offset(size.width, 0),
            [template.primaryColor, template.highlightColor, template.secondaryColor],
            [0.0, 0.5, 1.0],
          ),
      );
    } else {
      style = _baseStyle(fontSize, template.primaryColor);
    }
    final tp = TextPainter(
      text: TextSpan(text: word.text, style: style),
      textDirection: TextDirection.ltr,
    )..layout(maxWidth: size.width * 0.9);
    tp.paint(canvas,
        Offset((size.width - tp.width) / 2, (size.height - tp.height) / 2));

    // Cả dòng nhỏ ở dưới để theo dõi.
    final small = _cachedPainter(
      line.text,
      _baseStyle(_fontSize(size) * 0.42,
          template.primaryColor.withValues(alpha: 0.65)),
      size.width * 0.86,
    );
    small.paint(canvas,
        Offset((size.width - small.width) / 2, size.height * 0.68));
  }

  void _paintSubtitle(Canvas canvas, Size size) {
    final line = _currentLine;
    if (line == null) return;
    final fadeIn = ((time - line.start).inMilliseconds / 200).clamp(0.0, 1.0);
    final fadeOut = ((line.end - time).inMilliseconds / 200).clamp(0.0, 1.0);
    final opacity = math.min(fadeIn, fadeOut);
    if (opacity <= 0) return;
    final fontSize = _fontSize(size);
    final style = _baseStyle(
        fontSize, template.primaryColor.withValues(alpha: opacity));
    final tp = _cachedPainter(line.text, style, size.width * 0.86);
    final padX = fontSize * 0.5;
    final padY = fontSize * 0.28;
    final boxW = tp.width + padX * 2;
    final boxH = tp.height + padY * 2;
    final boxX = (size.width - boxW) / 2;
    final boxY = size.height * 0.78;
    canvas.drawRRect(
      RRect.fromRectAndRadius(
          Rect.fromLTWH(boxX, boxY, boxW, boxH), Radius.circular(fontSize * 0.25)),
      Paint()..color = Colors.black.withValues(alpha: 0.6 * opacity),
    );
    tp.paint(canvas, Offset(boxX + padX, boxY + padY));
  }

  void _paintNeon(Canvas canvas, Size size) {
    final line = _currentLine;
    if (line == null) return;
    final fontSize = _fontSize(size);
    final glow = [
      Shadow(color: template.highlightColor.withValues(alpha: 0.9), blurRadius: fontSize * 0.5),
      Shadow(color: template.highlightColor.withValues(alpha: 0.6), blurRadius: fontSize * 1.1),
      Shadow(color: template.secondaryColor.withValues(alpha: 0.5), blurRadius: fontSize * 1.8),
    ];
    final style = _baseStyle(fontSize, template.primaryColor, shadows: glow);
    final tp = _cachedPainter(line.text, style, size.width * 0.86);
    tp.paint(canvas,
        Offset((size.width - tp.width) / 2, (size.height - tp.height) / 2));
  }

  void _paintTypewriter(Canvas canvas, Size size) {
    final idx = _currentIndex;
    if (idx < 0) return;
    final fontSize = _fontSize(size);
    final lineHeight = fontSize * 1.5;
    final maxWidth = size.width * 0.84;
    final marginX = size.width * 0.08;
    final shown = lyricLines.sublist(math.max(0, idx - 4), idx + 1);
    var y = size.height * 0.55 - (shown.length - 1) * lineHeight;
    for (var s = 0; s < shown.length; s++) {
      final line = shown[s];
      final isCurrent = s == shown.length - 1;
      final opacity = isCurrent ? 1.0 : math.max(0.2, 0.55 - (shown.length - 1 - s) * 0.1);
      final style = _baseStyle(
          fontSize, template.primaryColor.withValues(alpha: opacity));
      String text = line.text;
      if (isCurrent) {
        final total = (line.end - line.start).inMicroseconds;
        final done = (time - line.start).inMicroseconds;
        final f = total <= 0 ? 1.0 : (done / total).clamp(0.0, 1.0);
        text = text.substring(0, (text.length * f).round());
      }
      final tp = _cachedPainter(text, style, maxWidth);
      tp.paint(canvas, Offset(marginX, y));
      if (isCurrent) {
        final blinkOn = (time.inMilliseconds ~/ 530) % 2 == 0;
        if (blinkOn || text.length < line.text.length) {
          canvas.drawRect(
            Rect.fromLTWH(marginX + tp.width + 3, y + fontSize * 0.12,
                fontSize * 0.55, fontSize * 0.95),
            Paint()..color = template.highlightColor,
          );
        }
      }
      y += lineHeight;
    }
  }

  void _paintStack(Canvas canvas, Size size) {
    final idx = _currentIndex;
    if (idx < 0) return;
    final fontSize = _fontSize(size);
    final lineHeight = fontSize * 1.6;
    final centerY = size.height / 2;
    for (var i = 0; i < lyricLines.length; i++) {
      final dist = (i - idx).abs();
      if (dist > 3) continue;
      final scale = 1.0 - dist * 0.12;
      final opacity = dist == 0 ? 1.0 : math.max(0.15, 0.55 - dist * 0.13);
      final style = _baseStyle(fontSize * scale,
          template.primaryColor.withValues(alpha: opacity));
      final tp = _cachedPainter(lyricLines[i].text, style, size.width * 0.86);
      final y = centerY + (i - idx) * lineHeight - tp.height / 2;
      tp.paint(canvas, Offset((size.width - tp.width) / 2, y));
    }
  }

  void _paintBeat(Canvas canvas, Size size) {
    final line = _currentLine;
    if (line == null || line.words.isEmpty) return;
    final active = activeWordIndex(line, time).clamp(0, line.words.length - 1);
    final word = line.words[active];
    final p = wordProgress(word, time);
    final pulse = 1.0 + 0.3 * math.exp(-p * 4);
    final fontSize = _fontSize(size) * pulse;
    final color = Color.lerp(
        template.highlightColor, template.primaryColor, (p * 2).clamp(0.0, 1.0))!;
    final style = _baseStyle(fontSize, color, shadows: [
      Shadow(color: template.highlightColor.withValues(alpha: 0.5 * (1 - p)),
          blurRadius: fontSize * 0.6),
    ]);
    final tp = TextPainter(
      text: TextSpan(text: word.text, style: style),
      textDirection: TextDirection.ltr,
    )..layout(maxWidth: size.width * 0.9);
    tp.paint(canvas,
        Offset((size.width - tp.width) / 2, (size.height - tp.height) / 2));
    final small = _cachedPainter(
      line.text,
      _baseStyle(_fontSize(size) * 0.42,
          template.primaryColor.withValues(alpha: 0.6)),
      size.width * 0.86,
    );
    small.paint(canvas,
        Offset((size.width - small.width) / 2, size.height * 0.70));
  }

  @override
  bool shouldRepaint(covariant LyricFramePainter oldDelegate) {
    return oldDelegate.time != time ||
        oldDelegate.lyricLines != lyricLines ||
        oldDelegate.codeLines != codeLines ||
        oldDelegate.template != template;
  }
}

/// Render một frame thành raw RGBA bytes (đường nhanh cho export native:
/// bỏ qua nén/giải nén PNG từng frame).
Future<Uint8List> renderFrameRgba({
  required List<LyricLine> lyricLines,
  required List<CodeLine> codeLines,
  required Duration time,
  required LyricTemplate template,
  required int width,
  required int height,
}) async {
  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder);
  LyricFramePainter(
    lyricLines: lyricLines,
    codeLines: codeLines,
    time: time,
    template: template,
  ).paint(canvas, Size(width.toDouble(), height.toDouble()));
  final picture = recorder.endRecording();
  final image = await picture.toImage(width, height);
  final data = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
  image.dispose();
  picture.dispose();
  if (data == null) throw StateError('Không render được frame tại $time');
  return data.buffer.asUint8List();
}

/// Render một frame thành PNG bytes (dùng cho export ffmpeg trên desktop).
Future<Uint8List> renderFramePngLyric({
  required List<LyricLine> lyricLines,
  required List<CodeLine> codeLines,
  required Duration time,
  required LyricTemplate template,
  required int width,
  required int height,
}) async {
  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder);
  LyricFramePainter(
    lyricLines: lyricLines,
    codeLines: codeLines,
    time: time,
    template: template,
  ).paint(canvas, Size(width.toDouble(), height.toDouble()));
  final picture = recorder.endRecording();
  final image = await picture.toImage(width, height);
  final data = await image.toByteData(format: ui.ImageByteFormat.png);
  image.dispose();
  picture.dispose();
  if (data == null) throw StateError('Không render được frame tại $time');
  return data.buffer.asUint8List();
}
