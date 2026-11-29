import 'package:flutter/material.dart';

import 'models.dart';

/// Kiểu hiển thị lyrics của một template.
enum LyricStyle {
  codeTyping,
  karaoke,
  centerPop,
  subtitle,
  neonGlow,
  typewriter,
  stackScroll,
  beatPulse,
}

/// Một mẫu video lyric hoàn chỉnh (kiểu + màu + chữ).
class LyricTemplate {
  final String id;
  final String nameVi;
  final LyricStyle style;
  final Color bgColor;
  final Color? bgColor2;
  final Color primaryColor;
  final Color highlightColor;
  final Color secondaryColor;
  final String fontFamily;
  final FontWeight fontWeight;
  final double fontSizeScale;
  final TemplatePreset? codePreset;

  const LyricTemplate({
    required this.id,
    required this.nameVi,
    required this.style,
    required this.bgColor,
    this.bgColor2,
    required this.primaryColor,
    required this.highlightColor,
    required this.secondaryColor,
    this.fontFamily = 'sans-serif',
    this.fontWeight = FontWeight.w700,
    this.fontSizeScale = 1.0,
    this.codePreset,
  });

  static final List<LyricTemplate> all = [
    LyricTemplate(
      id: 'code-original',
      nameVi: 'Code gốc (đen/cam)',
      style: LyricStyle.codeTyping,
      bgColor: const Color(0xFF000000),
      primaryColor: Colors.white,
      highlightColor: const Color(0xFFFF9E64),
      secondaryColor: const Color(0xFF7DCFFF),
      fontFamily: 'monospace',
      codePreset: TemplatePreset.all[0],
    ),
    LyricTemplate(
      id: 'code-neon',
      nameVi: 'Code neon xanh',
      style: LyricStyle.codeTyping,
      bgColor: const Color(0xFF020617),
      primaryColor: const Color(0xFFE2E8F0),
      highlightColor: const Color(0xFF22D3EE),
      secondaryColor: const Color(0xFFA78BFA),
      fontFamily: 'monospace',
      codePreset: TemplatePreset.all[1],
    ),
    const LyricTemplate(
      id: 'karaoke-vang',
      nameVi: 'Karaoke vàng',
      style: LyricStyle.karaoke,
      bgColor: Color(0xFF000000),
      primaryColor: Color(0xFFFFFFFF),
      highlightColor: Color(0xFFFFD60A),
      secondaryColor: Color(0xFF9CA3AF),
      fontSizeScale: 1.15,
    ),
    const LyricTemplate(
      id: 'karaoke-hong',
      nameVi: 'Karaoke hồng',
      style: LyricStyle.karaoke,
      bgColor: Color(0xFF1A0014),
      bgColor2: Color(0xFF2D0030),
      primaryColor: Color(0xFFFFFFFF),
      highlightColor: Color(0xFFF472B6),
      secondaryColor: Color(0xFFF9A8D4),
      fontSizeScale: 1.15,
    ),
    const LyricTemplate(
      id: 'pop-to',
      nameVi: 'Chữ to giữa màn hình',
      style: LyricStyle.centerPop,
      bgColor: Color(0xFF000000),
      primaryColor: Color(0xFFFFFFFF),
      highlightColor: Color(0xFFFF9E64),
      secondaryColor: Color(0xFFFFFFFF),
      fontWeight: FontWeight.w900,
      fontSizeScale: 1.6,
    ),
    const LyricTemplate(
      id: 'pop-gradient',
      nameVi: 'Chữ to gradient',
      style: LyricStyle.centerPop,
      bgColor: Color(0xFF0B0018),
      bgColor2: Color(0xFF001A2E),
      primaryColor: Color(0xFF22D3EE),
      highlightColor: Color(0xFFF472B6),
      secondaryColor: Color(0xFFA78BFA),
      fontWeight: FontWeight.w900,
      fontSizeScale: 1.6,
    ),
    const LyricTemplate(
      id: 'subtitle-classic',
      nameVi: 'Phụ đề cổ điển',
      style: LyricStyle.subtitle,
      bgColor: Color(0xFF000000),
      primaryColor: Color(0xFFFFFFFF),
      highlightColor: Color(0xFFFFFFFF),
      secondaryColor: Color(0xFFD1D5DB),
      fontWeight: FontWeight.w600,
      fontSizeScale: 0.95,
    ),
    const LyricTemplate(
      id: 'neon-glow',
      nameVi: 'Neon phát sáng',
      style: LyricStyle.neonGlow,
      bgColor: Color(0xFF050510),
      bgColor2: Color(0xFF12002E),
      primaryColor: Color(0xFF67E8F9),
      highlightColor: Color(0xFF22D3EE),
      secondaryColor: Color(0xFF0E7490),
      fontWeight: FontWeight.w800,
      fontSizeScale: 1.25,
    ),
    const LyricTemplate(
      id: 'typewriter',
      nameVi: 'Máy đánh chữ',
      style: LyricStyle.typewriter,
      bgColor: Color(0xFF000000),
      primaryColor: Color(0xFFF5F5F4),
      highlightColor: Color(0xFFFFFFFF),
      secondaryColor: Color(0xFFA8A29E),
      fontFamily: 'monospace',
      fontWeight: FontWeight.w500,
      fontSizeScale: 1.05,
    ),
    const LyricTemplate(
      id: 'stack',
      nameVi: 'Xếp dòng mờ dần',
      style: LyricStyle.stackScroll,
      bgColor: Color(0xFF000000),
      primaryColor: Color(0xFFFFFFFF),
      highlightColor: Color(0xFFFFFFFF),
      secondaryColor: Color(0xFF6B7280),
      fontWeight: FontWeight.w700,
      fontSizeScale: 1.1,
    ),
    const LyricTemplate(
      id: 'beat-pulse',
      nameVi: 'Nhịp đập theo từ',
      style: LyricStyle.beatPulse,
      bgColor: Color(0xFF000000),
      bgColor2: Color(0xFF1A0505),
      primaryColor: Color(0xFFFFFFFF),
      highlightColor: Color(0xFFFF2D2D),
      secondaryColor: Color(0xFFFF9E64),
      fontWeight: FontWeight.w900,
      fontSizeScale: 1.4,
    ),
  ];
}

/// Tìm từ đang hát tại thời điểm [time] trong một dòng.
/// Trả về index từ, hoặc -1 nếu chưa tới dòng.
int activeWordIndex(LyricLine line, Duration time) {
  for (var i = 0; i < line.words.length; i++) {
    if (time >= line.words[i].start && time < line.words[i].end) return i;
    if (time < line.words[i].start) return i - 1;
  }
  return line.words.length - 1;
}

/// Tiến độ hát trong từ hiện tại (0..1), dùng cho karaoke sweep và beat pulse.
double wordProgress(LyricWord word, Duration time) {
  final total = (word.end - word.start).inMicroseconds;
  if (total <= 0) return 1.0;
  final done = (time - word.start).inMicroseconds;
  return (done / total).clamp(0.0, 1.0);
}
