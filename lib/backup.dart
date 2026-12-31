import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import 'native.dart';
import 'rich.dart';
import 'store.dart';

String _safe(String s) {
  final r = s.replaceAll(RegExp(r'[\\/:*?"<>|\x00-\x1f]'), ' ').replaceAll(RegExp(r'\s+'), ' ').trim();
  return r.length > 60 ? r.substring(0, 60).trim() : r;
}

String toMarkdown(Entry e) {
  final b = StringBuffer('# ${e.heading}\n\n${vnDay(e.day)}');
  if (e.mood != null) b.write(' · ${moods[e.mood!]}');
  if (e.tags.isNotEmpty) b.write(' · ${e.tags.map((t) => '#${t.replaceAll(' ', '-')}').join(' ')}');
  b.write('\n\n');
  for (final x in e.blocks) {
    if (x.photo != null) {
      b.write('![${x.caption.replaceAll(RegExp(r'[\[\]\n]'), ' ')}](../anh/${x.photo})\n\n');
    } else if (x.text.trim().isNotEmpty) {
      b.write('${x.text.trim()}\n\n');
    }
  }
  for (final s in e.subs) {
    b.write('- ${s.done == null ? '' : s.done! ? '[x] ' : '[ ] '}${s.title}\n');
    if (s.note.isNotEmpty) b.write('  ${s.note.replaceAll('\n', '\n  ')}\n');
    if (s.photo != null) b.write('  ![](../anh/${s.photo})\n');
  }
  return b.toString();
}

/// Trả về số ảnh bị thiếu, hoặc null nếu người dùng hủy.
Future<int?> exportZip() async {
  final es = [...store.live, ...store.trash];
  final items = <Map<String, String>>[
    {'name': 'data.json', 'text': jsonEncode({'app': 'mymy', 'version': 1, 'entries': [for (final e in es) e.toJson()]})},
    for (final e in store.live) {'name': 'bai-viet/${e.day} ${_safe(e.heading)} ${e.id.substring(e.id.length - 4)}.md', 'text': toMarkdown(e)},
  ];
  var missing = 0;
  for (final f in {for (final e in es) ...e.photos.map((x) => x.file)}) {
    if (await File(store.photoPath(f)).exists()) {
      items.add({'name': 'anh/$f', 'path': store.photoPath(f)});
    } else {
      missing++;
    }
  }
  final out = p.join((await getTemporaryDirectory()).path, 'xuat.zip');
  await Native.zip(out, items);
  final ok = await Native.saveAs(out, 'MyMy-$today.zip', 'application/zip');
  await File(out).delete();
  if (!ok) return null;
  await store.setConf('backup', today);
  return missing;
}

/// Gộp bản sao lưu vào app. Bài trùng thì giữ bản sửa sau cùng. Trả về số bài đã thêm/cập nhật, null nếu hủy.
Future<int?> importZip() async {
  final dir = await Native.openZip();
  if (dir == null) return null;
  try {
    final f = File(p.join(dir, 'data.json'));
    if (!await f.exists()) throw const FormatException('File này không phải bản sao lưu của MyMy.');
    final m = jsonDecode(await f.readAsString()) as Map;
    if (m['app'] != 'mymy') throw const FormatException('File này không phải bản sao lưu của MyMy.');
    final es = [for (final x in m['entries'] as List) Entry.fromJson(x as Map)].where((e) => (store.byId(e.id)?.updatedAt ?? -1) < e.updatedAt).toList();
    for (final name in {for (final e in es) ...e.photos.map((x) => x.file)}) {
      final src = File(p.join(dir, 'anh', name)), dst = File(store.photoPath(name));
      if (await src.exists() && !await dst.exists()) await src.copy(dst.path);
    }
    await store.saveAll(es, touch: false);
    return es.length;
  } finally {
    await Directory(dir).delete(recursive: true);
  }
}

Future<bool> exportPdf(List<Entry> es, String name) async {
  final f = await buildPdf(es);
  final ok = await Native.saveAs(f.path, name, 'application/pdf');
  await f.delete();
  return ok;
}

Future<File> buildPdf(List<Entry> es) async {
  Future<pw.Font> font(String n) async => pw.Font.ttf(await rootBundle.load('fonts/$n.ttf'));
  final head = await font('Mali-Bold');
  final doc = pw.Document(
    title: 'MyMy',
    theme: pw.ThemeData.withFont(base: await font('BeVietnamPro-Regular'), bold: await font('BeVietnamPro-Bold'), italic: await font('BeVietnamPro-Italic'), boldItalic: await font('BeVietnamPro-Bold')),
  );
  final brown = PdfColor.fromHex('#6b4329'), sand = PdfColor.fromHex('#f0dfc4');
  Future<pw.Widget?> image(String f, double h) async {
    try {
      final b = await Native.jpeg(store.photoPath(f), 1100);
      return b == null ? null : pw.Padding(padding: const pw.EdgeInsets.symmetric(vertical: 6), child: pw.Image(pw.MemoryImage(b), height: h, fit: pw.BoxFit.contain, alignment: pw.Alignment.centerLeft));
    } on PlatformException catch (_) {
      return null;
    }
  }

  pw.Widget line(Line l) {
    final t = pw.RichText(
      text: pw.TextSpan(
        style: const pw.TextStyle(fontSize: 11, lineSpacing: 3),
        children: [
          for (final s in l.spans)
            pw.TextSpan(
              text: s.text,
              style: pw.TextStyle(fontWeight: s.bold ? pw.FontWeight.bold : null, fontStyle: s.italic ? pw.FontStyle.italic : null),
            ),
        ],
      ),
    );
    return switch (l.kind) {
      LineKind.bullet => pw.Row(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [pw.SizedBox(width: 14, child: pw.Text('•')), pw.Expanded(child: t)]),
      LineKind.quote => pw.Container(color: sand, padding: const pw.EdgeInsets.all(8), child: t),
      LineKind.normal => l.spans.isEmpty ? pw.SizedBox(height: 8) : t,
    };
  }

  final w = <pw.Widget>[];
  for (final e in [...es]..sort((a, b) => a.day == b.day ? a.pos.compareTo(b.pos) : a.day.compareTo(b.day))) {
    w.add(pw.Padding(padding: const pw.EdgeInsets.only(top: 14), child: pw.Text(vnDay(e.day), style: pw.TextStyle(color: brown, fontSize: 11))));
    w.add(pw.Text(e.heading, style: pw.TextStyle(font: head, fontBold: head, fontSize: 20)));
    final meta = [if (e.mood != null) moods[e.mood!], ...e.tags.map((t) => '#$t')].join('   ');
    if (meta.isNotEmpty) w.add(pw.Text(meta, style: pw.TextStyle(color: brown, fontSize: 10)));
    w.add(pw.SizedBox(height: 6));
    for (final b in e.blocks) {
      if (b.photo == null) {
        w.addAll(parseLines(b.text).map(line));
      } else {
        final i = await image(b.photo!, 300);
        if (i != null) w.add(i);
        if (b.caption.isNotEmpty) w.add(pw.Text(b.caption, style: pw.TextStyle(fontSize: 10, color: brown)));
      }
    }
    for (final s in e.subs) {
      w.add(pw.SizedBox(height: 4));
      w.add(pw.Text('${s.done == null ? '•' : s.done! ? '[x]' : '[  ]'} ${s.title}', style: const pw.TextStyle(fontSize: 11)));
      if (s.note.isNotEmpty) w.add(pw.Text(s.note, style: pw.TextStyle(fontSize: 10, color: brown)));
      if (s.photo != null) {
        final i = await image(s.photo!, 160);
        if (i != null) w.add(i);
      }
    }
  }
  doc.addPage(pw.MultiPage(pageFormat: PdfPageFormat.a4, maxPages: 20000, build: (_) => w));
  final f = File(p.join((await getTemporaryDirectory()).path, 'xuat.pdf'));
  return f.writeAsBytes(await doc.save());
}
