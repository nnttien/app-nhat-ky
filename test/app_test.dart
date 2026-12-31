import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mymy/backup.dart';
import 'package:mymy/browse.dart';
import 'package:mymy/edit.dart';
import 'package:mymy/main.dart';
import 'package:mymy/memory.dart';
import 'package:mymy/remind.dart';
import 'package:mymy/rich.dart';
import 'package:mymy/settings.dart';
import 'package:mymy/store.dart';
import 'package:mymy/theme.dart';

Entry sample(String id, String day) => Entry(
  id: id,
  day: day,
  title: 'Hai ngày ở Đà Lạt',
  mood: 1,
  tags: ['Du lịch'],
  blocks: [Block.text('Trời **lạnh** lắm\n- một\n> hai'), Block.photo('a.jpg', 'Mây'), Block.photo('b.jpg')],
  subs: [Sub(id: 's1', title: 'Săn mây', done: false, note: 'Áo dày'), Sub(id: 's2', title: 'Cà phê')],
);

void main() {
  test('lưu rồi đọc lại giữ nguyên nội dung', () {
    final e = sample('x', '2025-12-31');
    expect(Entry.fromJson(e.toJson()).toJson(), e.toJson());
  });

  test('định dạng chữ', () {
    expect(stripMarks('Trời **lạnh** và _vui_\n- a'), 'Trời lạnh và vui a');
    expect(parseRuns('ten_file_dai').single.text, 'ten_file_dai');
    final c = RichController('abc')..selection = const TextSelection(baseOffset: 0, extentOffset: 3);
    c.wrap('**');
    expect(c.text, '**abc**');
    c.wrap('**');
    expect(c.text, 'abc');
    c.prefix('- ');
    expect(c.text, '- abc');
    c.prefix('> ');
    expect(c.text, '> abc');
    c.prefix('> ');
    expect(c.text, 'abc');
  });

  test('markdown trỏ đúng ảnh', () => expect(toMarkdown(sample('x', '2025-12-31')), contains('![Mây](../anh/a.jpg)')));
  test('làm sạch tag', () => expect(cleanTag(' ##Du   lịch '), 'Du lịch'));

  test('tìm không dấu và nhắc kỉ niệm', () async {
    final s = Store();
    await s.save(sample('x', '2025-12-31'));
    expect(s.search('da lat', '').length, 1);
    expect(s.search('hue', '').length, 0);
    expect(s.memories('2026-12-31').length, 1);
    expect(s.memories('2025-12-31'), isEmpty);
    var r = planReminders(s, DateTime(2026, 12, 31, 8));
    expect(r.first.at, DateTime(2026, 12, 31, 20));
    expect(r.first.title, 'Ngày này 1 năm trước');
    r = planReminders(s, DateTime(2026, 12, 31, 21));
    expect(r.first.payload, 'mem:2027-12-31');
    await s.setConf('daily', '1');
    r = planReminders(s, DateTime(2025, 12, 31, 8)).where((x) => x.payload == 'new:').toList();
    expect(r.first.at.day, 1); // Hôm đó đã viết rồi thì không nhắc.
  });

  testWidgets('mở được mọi màn hình ở máy nhỏ, chữ to', (t) async {
    t.view.physicalSize = const Size(360, 640);
    t.view.devicePixelRatio = 1;
    t.platformDispatcher.textScaleFactorTestValue = 1.3;
    addTearDown(t.view.reset);
    addTearDown(t.platformDispatcher.clearAllTestValues);
    final now = DateTime.now();
    await store.save(sample('a', today));
    await store.save(sample('b', isoDay(DateTime(now.year - 1, now.month, now.day))));
    await t.pumpWidget(const MyMyApp());
    await t.pump(const Duration(seconds: 1));
    expect(find.text('MyMy'), findsOneWidget);
    for (final x in ['Lịch', 'Ảnh', 'Tag', 'Nhật ký']) {
      await t.tap(find.descendant(of: find.byType(NavigationBar), matching: find.text(x)));
      await t.pump(const Duration(seconds: 1));
    }
    for (final w in [
      DayPage(today),
      const TagPage('Du lịch'),
      MemoryPage(day: today),
      const SettingsPage(),
      const TrashPage(),
      PhotoPage(store.live.first.photos, 0),
      PlayerPage(slides: slidesOf(store.live), title: 'Ngày này năm trước', subtitle: '1 tháng 1'),
    ]) {
      await t.pumpWidget(MaterialApp(theme: buildTheme(), home: w));
      await t.pump(const Duration(seconds: 1));
      expect(t.takeException(), isNull, reason: '${w.runtimeType}');
    }
    await t.pumpWidget(const SizedBox());
  });

  testWidgets('soạn bài tự lưu', (t) async {
    final e = draft(today);
    await t.pumpWidget(MaterialApp(theme: buildTheme(), home: EditPage(entry: e)));
    await t.enterText(find.byType(TextField).first, 'Bài mới');
    await t.pump(const Duration(seconds: 1));
    expect(store.byId(e.id)?.title, 'Bài mới');
    await t.pumpWidget(const SizedBox());
  });
}
