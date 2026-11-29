import 'package:flutter/material.dart';

/// Một từ trong lyrics kèm mốc thời gian hát.
class LyricWord {
  final String text;
  final Duration start;
  final Duration end;

  const LyricWord({required this.text, required this.start, required this.end});
}

/// Một dòng lyrics (một câu hát).
class LyricLine {
  final List<LyricWord> words;

  const LyricLine(this.words);

  String get text => words.map((w) => w.text).join(' ');
  Duration get start => words.isEmpty ? Duration.zero : words.first.start;
  Duration get end => words.isEmpty ? Duration.zero : words.last.end;
}

enum TokenKind { keyword, identifier, stringLit, punctuation, comment, number }

/// Một token code để tô màu syntax.
class CodeToken {
  final String text;
  final TokenKind kind;

  const CodeToken(this.text, this.kind);
}

/// Một dòng code hiển thị trên video, giữ nguyên timing của dòng lyrics gốc.
class CodeLine {
  final List<CodeToken> tokens;
  final List<LyricWord> words;
  final Duration start;
  final Duration end;

  const CodeLine({
    required this.tokens,
    required this.words,
    required this.start,
    required this.end,
  });

  String get plainText => tokens.map((t) => t.text).join();

  CodeLine copyWith({List<CodeToken>? tokens}) {
    return CodeLine(
      tokens: tokens ?? this.tokens,
      words: words,
      start: start,
      end: end,
    );
  }
}

/// Kiểu camera khi dòng mới xuất hiện.
enum CameraMode { panDown, zoomIn, staticCam }

/// Preset giao diện video.
class TemplatePreset {
  final String id;
  final String nameVi;
  final Color bgColor;
  final Color keywordColor;
  final Color identColor;
  final Color stringColor;
  final Color punctColor;
  final Color commentColor;
  final Color cursorColor;
  final double fontSize;
  final CameraMode cameraMode;

  const TemplatePreset({
    required this.id,
    required this.nameVi,
    required this.bgColor,
    required this.keywordColor,
    required this.identColor,
    required this.stringColor,
    required this.punctColor,
    required this.commentColor,
    required this.cursorColor,
    required this.fontSize,
    required this.cameraMode,
  });

  Color colorFor(TokenKind kind) {
    switch (kind) {
      case TokenKind.keyword:
        return keywordColor;
      case TokenKind.identifier:
        return identColor;
      case TokenKind.stringLit:
        return stringColor;
      case TokenKind.punctuation:
        return punctColor;
      case TokenKind.comment:
        return commentColor;
      case TokenKind.number:
        return stringColor;
    }
  }

  static const List<TemplatePreset> all = [
    TemplatePreset(
      id: 'original',
      nameVi: 'Mẫu gốc (đen/cam)',
      bgColor: Color(0xFF000000),
      keywordColor: Color(0xFFFF9E64),
      identColor: Color(0xFFFFFFFF),
      stringColor: Color(0xFF7DCFFF),
      punctColor: Color(0xFFFF6B6B),
      commentColor: Color(0xFF6B7280),
      cursorColor: Color(0xFFFF2D2D),
      fontSize: 34,
      cameraMode: CameraMode.panDown,
    ),
    TemplatePreset(
      id: 'neon',
      nameVi: 'Neon xanh',
      bgColor: Color(0xFF020617),
      keywordColor: Color(0xFF22D3EE),
      identColor: Color(0xFFE2E8F0),
      stringColor: Color(0xFFA78BFA),
      punctColor: Color(0xFF38BDF8),
      commentColor: Color(0xFF64748B),
      cursorColor: Color(0xFF22D3EE),
      fontSize: 34,
      cameraMode: CameraMode.zoomIn,
    ),
    TemplatePreset(
      id: 'pink',
      nameVi: 'Hồng tím',
      bgColor: Color(0xFF12001F),
      keywordColor: Color(0xFFF472B6),
      identColor: Color(0xFFFFFFFF),
      stringColor: Color(0xFFFBBF24),
      punctColor: Color(0xFFC084FC),
      commentColor: Color(0xFF9CA3AF),
      cursorColor: Color(0xFFF472B6),
      fontSize: 34,
      cameraMode: CameraMode.panDown,
    ),
    TemplatePreset(
      id: 'minimal',
      nameVi: 'Trắng tối giản',
      bgColor: Color(0xFF000000),
      keywordColor: Color(0xFFFFFFFF),
      identColor: Color(0xFFE5E7EB),
      stringColor: Color(0xFF9CA3AF),
      punctColor: Color(0xFF6B7280),
      commentColor: Color(0xFF4B5563),
      cursorColor: Color(0xFFFFFFFF),
      fontSize: 32,
      cameraMode: CameraMode.staticCam,
    ),
  ];
}
