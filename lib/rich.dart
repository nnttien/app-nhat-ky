import 'package:flutter/material.dart';

import 'theme.dart';

/// Chữ định dạng lưu dạng Markdown gọn: **đậm**, _nghiêng_, "- " danh sách, "> " trích dẫn.
enum LineKind { normal, bullet, quote }

class Run {
  const Run(this.text, {this.bold = false, this.italic = false});
  final String text;
  final bool bold, italic;
}

class Line {
  const Line(this.kind, this.spans);
  final LineKind kind;
  final List<Run> spans;
}

final _mark = RegExp(r'\*\*(.+?)\*\*|(?<![\p{L}\p{N}_])_([^_\n]+)_(?![\p{L}\p{N}_])', unicode: true);

List<Run> parseRuns(String s) {
  final out = <Run>[];
  var i = 0;
  for (final m in _mark.allMatches(s)) {
    if (m.start > i) out.add(Run(s.substring(i, m.start)));
    final b = m[1];
    if (b != null) {
      out.addAll(parseRuns(b).map((r) => Run(r.text, bold: true, italic: r.italic)));
    } else {
      out.addAll(parseRuns(m[2]!).map((r) => Run(r.text, bold: r.bold, italic: true)));
    }
    i = m.end;
  }
  if (i < s.length) out.add(Run(s.substring(i)));
  return out;
}

List<Line> parseLines(String s) => [
  for (final l in s.split('\n'))
    if (l.startsWith('- '))
      Line(LineKind.bullet, parseRuns(l.substring(2)))
    else if (l.startsWith('> '))
      Line(LineKind.quote, parseRuns(l.substring(2)))
    else
      Line(LineKind.normal, parseRuns(l)),
];

/// Bỏ ký hiệu định dạng, dùng cho đoạn xem trước.
String stripMarks(String s) => parseLines(s).map((l) => l.spans.map((r) => r.text).join()).where((l) => l.trim().isNotEmpty).join(' ');

class RichView extends StatelessWidget {
  const RichView(this.text, {super.key});
  final String text;
  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      for (final l in parseLines(text))
        () {
          final t = Text.rich(
            TextSpan(
              children: [
                for (final r in l.spans)
                  TextSpan(
                    text: r.text,
                    style: TextStyle(fontWeight: r.bold ? FontWeight.w700 : null, fontStyle: r.italic ? FontStyle.italic : null),
                  ),
              ],
            ),
          );
          return switch (l.kind) {
            LineKind.bullet => Row(crossAxisAlignment: CrossAxisAlignment.start, children: [const SizedBox(width: 20, child: Text('•')), Expanded(child: t)]),
            LineKind.quote => Container(margin: const EdgeInsets.symmetric(vertical: 4), padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8), decoration: BoxDecoration(color: sand, borderRadius: BorderRadius.circular(12)), child: t),
            LineKind.normal => t,
          };
        }(),
    ],
  );
}

/// Ô soạn thảo hiện định dạng ngay khi gõ, ký hiệu được làm mờ.
class RichController extends TextEditingController {
  RichController(String text) : super(text: text);

  @override
  TextSpan buildTextSpan({required BuildContext context, TextStyle? style, required bool withComposing}) {
    const dim = TextStyle(color: Color(0xffc4a583));
    final out = <TextSpan>[];
    void add(String s, TextStyle st) {
      var i = 0;
      for (final m in _mark.allMatches(s)) {
        if (m.start > i) out.add(TextSpan(text: s.substring(i, m.start), style: st));
        final n = m[1] != null ? 2 : 1;
        final inner = m[1] ?? m[2]!;
        final mark = s.substring(m.start, m.start + n);
        out.add(TextSpan(text: mark, style: st.merge(dim)));
        add(inner, n == 2 ? st.copyWith(fontWeight: FontWeight.w700) : st.copyWith(fontStyle: FontStyle.italic));
        out.add(TextSpan(text: mark, style: st.merge(dim)));
        i = m.end;
      }
      if (i < s.length) out.add(TextSpan(text: s.substring(i), style: st));
    }

    final lines = text.split('\n');
    for (var k = 0; k < lines.length; k++) {
      final l = lines[k];
      if (l.startsWith('- ') || l.startsWith('> ')) {
        out.add(TextSpan(text: l.substring(0, 2), style: const TextStyle(color: pink, fontWeight: FontWeight.w700)));
        add(l.substring(2), l[0] == '>' ? const TextStyle(fontStyle: FontStyle.italic, color: brown) : const TextStyle());
      } else {
        add(l, const TextStyle());
      }
      if (k < lines.length - 1) out.add(const TextSpan(text: '\n'));
    }
    return TextSpan(style: style, children: out);
  }

  /// Bọc hoặc bỏ bọc vùng chọn bằng [mark].
  void wrap(String mark) {
    final s = selection.isValid ? selection : TextSelection.collapsed(offset: text.length);
    final n = mark.length, a = s.start, b = s.end;
    if (a >= n && b + n <= text.length && text.substring(a - n, a) == mark && text.substring(b, b + n) == mark) {
      value = TextEditingValue(text: text.replaceRange(b, b + n, '').replaceRange(a - n, a, ''), selection: TextSelection(baseOffset: a - n, extentOffset: b - n));
    } else {
      value = TextEditingValue(text: text.replaceRange(a, b, '$mark${text.substring(a, b)}$mark'), selection: TextSelection(baseOffset: a + n, extentOffset: b + n));
    }
  }

  /// Bật/tắt tiền tố đầu dòng cho dòng đang đứng.
  void prefix(String mark) {
    final at = selection.isValid ? selection.start : text.length;
    final start = at == 0 ? 0 : text.lastIndexOf('\n', at - 1) + 1;
    final line = text.substring(start);
    final old = line.startsWith('- ') || line.startsWith('> ') ? line.substring(0, 2) : '';
    final now = old == mark ? '' : mark;
    final t = text.replaceRange(start, start + old.length, now);
    value = TextEditingValue(text: t, selection: TextSelection.collapsed(offset: (at + now.length - old.length).clamp(start, t.length)));
  }
}
