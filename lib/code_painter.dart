import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import 'models.dart';

/// Tính thời điểm hiện của từng ký tự trong một dòng code.
///
/// Ký tự được trải đều trên tổng thời gian hát của các từ (bỏ qua khoảng
/// lặng giữa các từ), để nhịp gõ bám theo giọng hát.
List<Duration> charRevealTimes(CodeLine line) {
  final text = line.plainText;
  if (text.isEmpty) return const [];
  if (line.words.isEmpty || line.end <= line.start) {
    final total = line.end - line.start;
    return List.generate(text.length, (i) {
      final f = text.length == 1 ? 0.0 : i / text.length;
      return line.start + Duration(microseconds: (total.inMicroseconds * f).round());
    });
  }
  final sungTotal = line.words.fold<int>(
    0,
    (sum, w) => sum + math.max(1, (w.end - w.start).inMicroseconds),
  );
  final times = <Duration>[];
  for (var i = 0; i < text.length; i++) {
    final f = text.length == 1 ? 0.0 : i / text.length;
    var target = (sungTotal * f).round();
    var reveal = line.end;
    for (final w in line.words) {
      final d = math.max(1, (w.end - w.start).inMicroseconds);
      if (target <= d) {
        reveal = w.start + Duration(microseconds: target);
        break;
      }
      target -= d;
    }
    times.add(reveal);
  }
  return times;
}

/// Số ký tự đã hiện của một dòng tại thời điểm [time].
int revealedCount(CodeLine line, Duration time) {
  if (time < line.start) return 0;
  if (time >= line.end) return line.plainText.length;
  final times = charRevealTimes(line);
  var count = 0;
  for (final t in times) {
    if (t <= time) {
      count++;
    } else {
      break;
    }
  }
  return count;
}

class CodeFramePainter extends CustomPainter {
  final List<CodeLine> lines;
  final Duration time;
  final TemplatePreset preset;

  const CodeFramePainter({
    required this.lines,
    required this.time,
    required this.preset,
  });

  static const int maxVisibleLines = 6;
  static const String fontFamily = 'monospace';

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(Offset.zero & size, Paint()..color = preset.bgColor);
    if (lines.isEmpty) return;

    final visible = lines.where((l) => l.start <= time).toList();
    if (visible.isEmpty) return;
    final shown = visible.length > maxVisibleLines
        ? visible.sublist(visible.length - maxVisibleLines)
        : visible;
    final current = shown.last;
    final currentIndex = shown.length - 1;

    final scale = size.width / 1080.0;
    final fontSize = preset.fontSize * scale * 2.2;
    final lineHeight = fontSize * 1.55;
    final marginX = size.width * 0.08;

    // Camera: giữ dòng hiện tại quanh 55% chiều cao, chuyển mượt 0.4s.
    var camY = 0.0;
    var zoom = 1.0;
    final sinceStart = (time - current.start).inMilliseconds / 400.0;
    final ease = sinceStart.clamp(0.0, 1.0);
    final smooth = ease * ease * (3 - 2 * ease);
    if (preset.cameraMode == CameraMode.panDown) {
      camY = lineHeight * smooth * 0.35;
    } else if (preset.cameraMode == CameraMode.zoomIn) {
      final lineDur = (current.end - current.start).inMilliseconds;
      final p = lineDur <= 0
          ? 1.0
          : ((time - current.start).inMilliseconds / lineDur).clamp(0.0, 1.0);
      zoom = 1.0 + 0.06 * p;
    }

    canvas.save();
    canvas.translate(size.width / 2, size.height / 2);
    canvas.scale(zoom);
    canvas.translate(-size.width / 2, -size.height / 2);

    final anchorY = size.height * 0.55 - camY;
    for (var i = 0; i < shown.length; i++) {
      final line = shown[i];
      final age = currentIndex - i;
      final opacity = age == 0 ? 1.0 : math.max(0.18, 0.6 - age * 0.12);
      final y = anchorY - (currentIndex - i) * lineHeight;
      _paintLine(canvas, line, Offset(marginX, y), fontSize, opacity,
          isCurrent: age == 0, size: size);
    }
    canvas.restore();

    if (preset.id == 'original') {
      _paintStreak(canvas, size);
    }
  }

  void _paintLine(
    Canvas canvas,
    CodeLine line,
    Offset origin,
    double fontSize,
    double opacity, {
    required bool isCurrent,
    required Size size,
  }) {
    final count = isCurrent ? revealedCount(line, time) : line.plainText.length;
    var x = origin.dx;
    var seen = 0;
    double? cursorX;
    for (final token in line.tokens) {
      if (seen >= count) break;
      final take = math.min(token.text.length, count - seen);
      final part = token.text.substring(0, take);
      seen += take;
      final style = TextStyle(
        fontFamily: fontFamily,
        fontSize: fontSize,
        color: preset.colorFor(token.kind).withValues(alpha: opacity),
        shadows: isCurrent
            ? [
                Shadow(
                  color: preset.colorFor(token.kind).withValues(alpha: 0.45),
                  blurRadius: fontSize * 0.35,
                ),
              ]
            : null,
      );
      final tp = TextPainter(
        text: TextSpan(text: part, style: style),
        textDirection: TextDirection.ltr,
      )..layout(maxWidth: size.width);
      tp.paint(canvas, Offset(x, origin.dy));
      x += tp.width;
      cursorX = x;
    }
    if (isCurrent) {
      final fullyShown = count >= line.plainText.length;
      final blinkOn = (time.inMilliseconds ~/ 530) % 2 == 0;
      if (!fullyShown || blinkOn) {
        final cx = cursorX ?? origin.dx;
        final rect = Rect.fromLTWH(cx + 2, origin.dy + fontSize * 0.12,
            fontSize * 0.55, fontSize * 0.95);
        canvas.drawRect(rect, Paint()..color = preset.cursorColor);
      }
    }
  }

  void _paintStreak(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = const Color(0xFFFF7A1A).withValues(alpha: 0.35)
      ..strokeWidth = size.width * 0.004
      ..strokeCap = StrokeCap.round;
    canvas.drawLine(
      Offset(size.width * 0.55, size.height * 0.42),
      Offset(size.width * 0.98, size.height * 0.30),
      paint,
    );
    final flower = Paint()
      ..color = Colors.white.withValues(alpha: 0.25)
      ..style = PaintingStyle.stroke
      ..strokeWidth = size.width * 0.003;
    final center = Offset(size.width * 0.82, size.height * 0.16);
    for (var i = 0; i < 5; i++) {
      final a = i * (math.pi * 2 / 5);
      final petal = Offset(
        center.dx + math.cos(a) * size.width * 0.045,
        center.dy + math.sin(a) * size.width * 0.045,
      );
      canvas.drawCircle(petal, size.width * 0.032, flower);
    }
    canvas.drawCircle(center, size.width * 0.018, flower);
  }

  @override
  bool shouldRepaint(covariant CodeFramePainter oldDelegate) {
    return oldDelegate.time != time ||
        oldDelegate.lines != lines ||
        oldDelegate.preset != preset;
  }
}

/// Render một frame thành PNG bytes (dùng cho export).
Future<Uint8List> renderFramePng({
  required List<CodeLine> lines,
  required Duration time,
  required TemplatePreset preset,
  required int width,
  required int height,
}) async {
  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder);
  final painter = CodeFramePainter(lines: lines, time: time, preset: preset);
  painter.paint(canvas, Size(width.toDouble(), height.toDouble()));
  final picture = recorder.endRecording();
  final image = await picture.toImage(width, height);
  final data = await image.toByteData(format: ui.ImageByteFormat.png);
  image.dispose();
  picture.dispose();
  if (data == null) {
    throw StateError('Không render được frame tại $time');
  }
  return data.buffer.asUint8List();
}
