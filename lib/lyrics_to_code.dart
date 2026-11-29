import 'models.dart';

const Set<String> _keywords = {
  'then',
  'if',
  'else',
  'return',
  'const',
  'let',
  'var',
  'function',
  'await',
  'async',
  'new',
  'true',
  'false',
  'null',
  'this',
};

const Set<String> _pronouns = {'i', 'you', 'he', 'she', 'we', 'they', 'it'};

/// Bỏ ký tự không hợp lệ trong identifier, giữ chữ và số.
String cleanIdent(String raw) {
  final cleaned = raw.replaceAll(RegExp(r"[^A-Za-z0-9_]"), '');
  return cleaned.isEmpty ? 'x' : cleaned;
}

/// Ghép nhiều từ thành camelCase: ["let", "me", "go"] -> "letMeGo".
String toCamelCase(List<String> words) {
  if (words.isEmpty) return 'x';
  final parts = words.map(cleanIdent).toList();
  final first = parts.first.toLowerCase();
  final rest = parts.skip(1).map((p) {
    if (p.isEmpty) return '';
    return p[0].toUpperCase() + p.substring(1).toLowerCase();
  });
  return first + rest.join();
}

List<String> splitWords(String line) {
  return line
      .trim()
      .split(RegExp(r'\s+'))
      .map((w) => w.replaceAll(RegExp(r'^[^\w]+|[^\w]+$'), ''))
      .where((w) => w.isNotEmpty)
      .toList();
}

/// Biến một dòng lyrics thành một dòng pseudocode kiểu JS.
///
/// Quy tắc (giống video mẫu):
/// - "hold me tight" -> hold(me, "tight")
/// - "he loves me not" -> he.loves(me, "not")
/// - "then let me go" -> .then(() => letMeGo())
/// - 1 từ -> word(); 2 từ -> w1(w2);
String lyricLineToCode(String line) {
  final words = splitWords(line);
  if (words.isEmpty) return '// ...';
  final lower = words.map((w) => w.toLowerCase()).toList();

  if (lower.first == 'then' && words.length >= 2) {
    final inner = toCamelCase(words.skip(1).toList());
    return '.then(() => $inner())';
  }

  if (_pronouns.contains(lower.first) && words.length >= 3) {
    final subject = cleanIdent(words[0]).toLowerCase();
    final verb = cleanIdent(words[1]).toLowerCase();
    final rest = words.skip(2).toList();
    if (rest.length == 1) {
      return '$subject.$verb(${cleanIdent(rest[0]).toLowerCase()})';
    }
    final obj = cleanIdent(rest.first).toLowerCase();
    final tail = rest.skip(1).join(' ').toLowerCase();
    return '$subject.$verb($obj, "$tail")';
  }

  if (words.length == 1) {
    return '${cleanIdent(words[0]).toLowerCase()}();';
  }
  if (words.length == 2) {
    return '${cleanIdent(words[0]).toLowerCase()}(${cleanIdent(words[1]).toLowerCase()})';
  }
  final fn = cleanIdent(words[0]).toLowerCase();
  final arg1 = cleanIdent(words[1]).toLowerCase();
  final tail = words.skip(2).join(' ').toLowerCase();
  return '$fn($arg1, "$tail")';
}

/// Tách một dòng code thành token để tô màu.
List<CodeToken> tokenizeCode(String code) {
  final tokens = <CodeToken>[];
  var i = 0;
  while (i < code.length) {
    final ch = code[i];
    // Comment // ...
    if (ch == '/' && i + 1 < code.length && code[i + 1] == '/') {
      tokens.add(CodeToken(code.substring(i), TokenKind.comment));
      break;
    }
    // String "..." hoặc '...'
    if (ch == '"' || ch == "'") {
      final end = code.indexOf(ch, i + 1);
      final stop = end == -1 ? code.length : end + 1;
      tokens.add(CodeToken(code.substring(i, stop), TokenKind.stringLit));
      i = stop;
      continue;
    }
    // Identifier / keyword / number
    if (RegExp(r'[A-Za-z0-9_$]').hasMatch(ch)) {
      var j = i;
      while (j < code.length && RegExp(r'[A-Za-z0-9_$]').hasMatch(code[j])) {
        j++;
      }
      final word = code.substring(i, j);
      final isNumber = RegExp(r'^[0-9]').hasMatch(word);
      final kind = isNumber
          ? TokenKind.number
          : (_keywords.contains(word.toLowerCase())
              ? TokenKind.keyword
              : TokenKind.identifier);
      tokens.add(CodeToken(word, kind));
      i = j;
      continue;
    }
    // Khoảng trắng gộp vào token trước để giữ nguyên layout, hoặc token riêng.
    if (ch == ' ') {
      var j = i;
      while (j < code.length && code[j] == ' ') {
        j++;
      }
      tokens.add(CodeToken(code.substring(i, j), TokenKind.punctuation));
      i = j;
      continue;
    }
    // Dấu câu: gộp các ký tự liên tiếp như () => {} , ; .
    var j = i;
    while (j < code.length && '(){}[],;.=<>!&|+-*/%?:'.contains(code[j])) {
      j++;
    }
    if (j == i) j = i + 1;
    tokens.add(CodeToken(code.substring(i, j), TokenKind.punctuation));
    i = j;
  }
  return tokens;
}

/// Biến danh sách dòng lyrics (kèm timing) thành danh sách dòng code.
List<CodeLine> lyricsToCodeLines(List<LyricLine> lines) {
  return lines.map((line) {
    final code = lyricLineToCode(line.text);
    return CodeLine(
      tokens: tokenizeCode(code),
      words: line.words,
      start: line.start,
      end: line.end,
    );
  }).toList();
}

/// Tạo lại token khi người dùng sửa tay một dòng code.
CodeLine retokenize(CodeLine line, String newCode) {
  return line.copyWith(tokens: tokenizeCode(newCode));
}
