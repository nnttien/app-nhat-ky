import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:mymy/backup.dart';
import 'package:mymy/main.dart' as app;
import 'package:mymy/native.dart';
import 'package:mymy/remind.dart';
import 'package:mymy/store.dart';
import 'package:path_provider/path_provider.dart';

Future<String> picture(String path, Color c, double w, double h) async {
  final r = ui.PictureRecorder();
  Canvas(r)
    ..drawRect(Rect.fromLTWH(0, 0, w, h), Paint()..color = c)
    ..drawCircle(Offset(w / 2, h / 2), h / 4, Paint()..color = Colors.white);
  final i = await r.endRecording().toImage(w.toInt(), h.toInt());
  await File(path).writeAsBytes((await i.toByteData(format: ui.ImageByteFormat.png))!.buffer.asUint8List());
  return path;
}

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  testWidgets('chạy trên máy thật', (t) async {
    await app.main();
    await t.pump(const Duration(seconds: 3));
    expect(find.text('Nhật ký'), findsOneWidget);

    await t.runAsync(() async {
      final tmp = (await getTemporaryDirectory()).path;
      final a = await store.importPhoto(await picture('$tmp/a.png', Colors.teal, 1600, 900));
      final b = await store.importPhoto(await picture('$tmp/b.png', Colors.orange, 801, 1203));
      final now = DateTime.now();
      final e = Entry(day: isoDay(DateTime(now.year - 1, now.month, now.day + 1)), title: 'Ngày thử', tags: ['Du lịch'], blocks: [Block.text('Trời **đẹp**\n- một\n> hai'), Block.photo(a, 'Ảnh ngang'), Block.photo(b)], subs: [Sub(title: 'Mục con', done: true)]);
      await store.save(e);

      // Đọc lại từ đĩa bằng một kho mới.
      final again = Store();
      await again.open();
      expect(again.byId(e.id)!.toJson(), e.toJson());

      await Remind.now();
      expect(await Remind.pending(), greaterThan(0));

      final j = await Native.jpeg(store.photoPath(a), 800);
      expect(j!.sublist(0, 2), [0xff, 0xd8]);

      final pdf = await buildPdf([e]);
      expect(latin1.decode((await pdf.readAsBytes()).sublist(0, 5)), '%PDF-');

      await Native.zip('$tmp/t.zip', [
        {'name': 'data.json', 'text': '{}'},
        {'name': 'anh/$a', 'path': store.photoPath(a)},
      ]);
      expect((await File('$tmp/t.zip').readAsBytes()).sublist(0, 2), [0x50, 0x4b]);

      var last = 0.0;
      await Native.video(out: '$tmp/v.mp4', title: 'Ngày này năm trước', subtitle: '31 tháng 12', seconds: 2, slides: [for (final f in [a, b]) {'path': store.photoPath(f), 'caption': 'Chú thích'}], onProgress: (v) => last = v);
      expect(last, greaterThan(.5));
      expect(await Native.saveVideo('$tmp/v.mp4', 'thu.mp4'), isTrue);
    });
    await t.pump(const Duration(seconds: 1));
    expect(find.text('Ngày thử'), findsWidgets);
    expect(t.takeException(), isNull);
  }, timeout: const Timeout(Duration(minutes: 6)));
}
