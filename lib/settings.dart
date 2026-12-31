import 'package:flutter/material.dart';

import 'backup.dart';
import 'browse.dart';
import 'home.dart';
import 'remind.dart';
import 'store.dart';
import 'theme.dart';

class SettingsPage extends StatelessWidget {
  const SettingsPage({super.key});

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: store,
    builder: (context, _) {
      final es = store.live, time = store.conf('time', '20:00'), last = store.conf('backup', '');
      Widget sw(String k, bool or, String t, String s) => SwitchListTile(
        title: Text(t),
        subtitle: Text(s),
        value: store.flag(k, or),
        onChanged: (v) async {
          await store.setConf(k, v ? '1' : '0');
          if (v && k != 'vid' && !await Remind.ask() && context.mounted) toast(context, 'Hãy bật thông báo cho MyMy trong Cài đặt của máy');
        },
      );
      return Scaffold(
        appBar: AppBar(title: const Text('Cài đặt')),
        body: ListView(
          padding: const EdgeInsets.only(bottom: 32),
          children: [
            title('Nhắc kỉ niệm'),
            sw('mem', true, 'Ngày này năm trước', 'Báo khi hôm nay trùng một ngày bạn từng viết'),
            sw('vid', true, 'Tự tạo video kỉ niệm', 'Bấm thông báo là phát ngay khi có từ 2 ảnh'),
            sw('daily', false, 'Nhắc viết hằng ngày', 'Khi hôm nay chưa có bài'),
            ListTile(
              title: const Text('Giờ nhắc'),
              trailing: Text(time, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w600)),
              onTap: () async {
                final a = time.split(':').map(int.parse).toList();
                final t = await showTimePicker(context: context, initialTime: TimeOfDay(hour: a[0], minute: a[1]));
                if (t != null) store.setConf('time', '${two(t.hour)}:${two(t.minute)}');
              },
            ),
            title('Dữ liệu'),
            ListTile(
              title: const Text('Sao lưu ra file ZIP'),
              subtitle: Text('${es.length} bài, ${es.expand((e) => e.photos).length} ảnh. ${last.isEmpty ? 'Chưa sao lưu lần nào' : 'Lần gần nhất: ${vnDay(last)}'}'),
              trailing: const Icon(Icons.chevron_right),
              onTap: () async {
                final miss = await busy(context, 'Đang đóng gói bài và ảnh', exportZip);
                if (miss != null && context.mounted) toast(context, miss == 0 ? 'Đã sao lưu xong' : 'Đã sao lưu, nhưng thiếu $miss ảnh không còn trong máy');
              },
            ),
            ListTile(
              title: const Text('Khôi phục từ file ZIP'),
              subtitle: const Text('Thêm bài từ bản sao lưu, không xóa bài đang có'),
              trailing: const Icon(Icons.chevron_right),
              onTap: () async {
                final n = await busy(context, 'Đang khôi phục', importZip);
                if (n != null && context.mounted) toast(context, n == 0 ? 'Mọi bài trong file đều đã có sẵn' : 'Đã khôi phục $n bài');
              },
            ),
            ListTile(title: const Text('Xuất PDF'), subtitle: const Text('Để đọc hoặc in, chọn theo ngày hoặc tag'), trailing: const Icon(Icons.chevron_right), onTap: es.isEmpty ? null : () => pdf(context)),
            ListTile(title: const Text('Thùng rác'), subtitle: Text('${store.trash.length} bài, giữ 30 ngày'), trailing: const Icon(Icons.chevron_right), onTap: () => push(context, const TrashPage())),
            const Padding(
              padding: EdgeInsets.fromLTRB(16, 16, 16, 0),
              child: Text('Dữ liệu chỉ nằm trên máy này. Gỡ app là mất hết, nên hãy sao lưu và cất file ZIP ở nơi khác.', style: TextStyle(color: soft, fontSize: 14)),
            ),
          ],
        ),
      );
    },
  );

  Widget title(String s) => Padding(padding: const EdgeInsets.fromLTRB(16, 18, 16, 4), child: Text(s, style: head.copyWith(fontSize: 20)));

  Future<void> pdf(BuildContext c) async {
    final pick = await showModalBottomSheet<String>(
      context: c,
      backgroundColor: cream,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (c) => SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text('Xuất PDF', style: head.copyWith(fontSize: 22)),
              ListTile(title: const Text('Tất cả bài'), onTap: () => Navigator.pop(c, 'all')),
              ListTile(title: const Text('Chọn khoảng ngày'), onTap: () => Navigator.pop(c, 'range')),
              if (store.tags.isNotEmpty) const Padding(padding: EdgeInsets.fromLTRB(16, 8, 16, 6), child: Text('Hoặc theo tag', style: TextStyle(color: soft))),
              Wrap(spacing: 8, children: [for (final t in store.tags) TagChip('#$t', on: false, onTap: () => Navigator.pop(c, '#$t'))]),
            ],
          ),
        ),
      ),
    );
    if (pick == null || !c.mounted) return;
    var es = store.live;
    if (pick == 'range') {
      final now = DateTime.now();
      final r = await showDateRangePicker(context: c, firstDate: DateTime(1950), lastDate: now, initialDateRange: DateTimeRange(start: DateTime(now.year, now.month), end: now));
      if (r == null || !c.mounted) return;
      es = es.where((e) => e.day.compareTo(isoDay(r.start)) >= 0 && e.day.compareTo(isoDay(r.end)) <= 0).toList();
    } else if (pick.startsWith('#')) {
      es = store.withTag(pick.substring(1));
    }
    if (es.isEmpty) return toast(c, 'Không có bài nào trong khoảng này');
    await savePdf(c, es, 'MyMy-$today.pdf');
  }
}

class TrashPage extends StatelessWidget {
  const TrashPage({super.key});
  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: store,
    builder: (context, _) {
      final es = store.trash;
      return Scaffold(
        appBar: AppBar(title: const Text('Thùng rác')),
        body: es.isEmpty
            ? const Center(child: Empty('Thùng rác đang trống.'))
            : ListView(
                children: [
                  for (final e in es)
                    ListTile(
                      title: Text(e.heading),
                      subtitle: Text(vnDay(e.day)),
                      trailing: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          TextButton(onPressed: () => store.restore(e), child: const Text('Khôi phục')),
                          IconButton(
                            tooltip: 'Xóa hẳn',
                            icon: const Icon(Icons.delete_forever_outlined),
                            onPressed: () async {
                              final ok = await showDialog<bool>(
                                context: context,
                                builder: (d) => AlertDialog(
                                  title: const Text('Xóa hẳn bài này?'),
                                  content: Text('"${e.heading}" và ảnh trong bài sẽ mất vĩnh viễn.'),
                                  actions: [TextButton(onPressed: () => Navigator.pop(d), child: const Text('Giữ lại')), FilledButton(onPressed: () => Navigator.pop(d, true), child: const Text('Xóa hẳn'))],
                                ),
                              );
                              if (ok == true) store.erase(e);
                            },
                          ),
                        ],
                      ),
                    ),
                ],
              ),
      );
    },
  );
}
