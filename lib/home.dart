import 'package:flutter/material.dart';
import 'package:photo_manager/photo_manager.dart';

import 'browse.dart';
import 'edit.dart';
import 'gallery.dart';
import 'memory.dart';
import 'rich.dart';
import 'settings.dart';
import 'store.dart';
import 'theme.dart';

class EntryCard extends StatelessWidget {
  const EntryCard(this.e, {super.key});
  final Entry e;
  @override
  Widget build(BuildContext context) {
    final f = e.photos.take(3).toList(), text = stripMarks(e.body);
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Material(
        color: paper,
        clipBehavior: Clip.antiAlias,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20), side: const BorderSide(color: line)),
        child: InkWell(
          onTap: () => push(context, DayPage(e.day)),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (f.isNotEmpty)
                SizedBox(
                  height: 180,
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      for (final (i, x) in f.indexed) ...[if (i > 0) const SizedBox(width: 3), Expanded(child: Pic(x.file, label: x.caption))],
                    ],
                  ),
                ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(e.heading, style: head.copyWith(fontSize: 19)),
                    if (text.isNotEmpty) Text(text, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(color: soft, fontSize: 15)),
                    Meta(e),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class Meta extends StatelessWidget {
  const Meta(this.e, {super.key});
  final Entry e;
  @override
  Widget build(BuildContext context) {
    final m = [if (e.mood != null) moods[e.mood!], if (e.subs.isNotEmpty) '${e.subs.length} mục con', ...e.tags.map((t) => '#$t')];
    if (m.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: 6),
      child: Wrap(
        spacing: 12,
        runSpacing: 2,
        children: [for (final x in m) Text(x, style: const TextStyle(color: brown, fontWeight: FontWeight.w600, fontSize: 14))],
      ),
    );
  }
}

class DayHeader extends StatelessWidget {
  const DayHeader(this.day, {super.key});
  final String day;
  @override
  Widget build(BuildContext context) {
    final d = parseDay(day), now = DateTime.now();
    return Padding(
      padding: const EdgeInsets.fromLTRB(2, 10, 2, 8),
      child: Wrap(
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: 8,
        children: [
          Text('${d.day}', style: head.copyWith(fontSize: 30)),
          Text('tháng ${d.month}${d.year == now.year ? '' : ', ${d.year}'}', style: const TextStyle(fontSize: 16)),
          Text(day == today ? 'Hôm nay' : weekdays[d.weekday - 1], style: const TextStyle(color: soft, fontSize: 14)),
        ],
      ),
    );
  }
}

/// Danh sách bài, chèn tiêu đề khi sang ngày khác.
class FeedSliver extends StatelessWidget {
  const FeedSliver(this.es, {super.key});
  final List<Entry> es;
  @override
  Widget build(BuildContext context) => SliverPadding(
    padding: const EdgeInsets.fromLTRB(16, 0, 16, 96),
    sliver: SliverList.builder(
      itemCount: es.length,
      itemBuilder: (_, i) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (i == 0 || es[i - 1].day != es[i].day) DayHeader(es[i].day),
          EntryCard(es[i], key: ValueKey(es[i].id)),
        ],
      ),
    ),
  );
}

class HomePage extends StatefulWidget {
  const HomePage({super.key, required this.day});
  final String day;
  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> with WidgetsBindingObserver {
  final q = TextEditingController();
  String tag = '';
  bool? access;
  List<AssetEntity> fresh = [];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    load();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    q.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState s) {
    if (s == AppLifecycleState.resumed) load();
  }

  Future<void> load() async {
    final ok = await Gallery.allowed();
    var f = <AssetEntity>[];
    try {
      if (ok) f = await Gallery.onDay(DateTime.now());
    } catch (_) {}
    if (mounted) {
      setState(() {
        access = ok;
        fresh = f;
      });
    }
  }

  Future<void> writeFrom() async {
    final names = await busy(context, 'Đang chép ảnh vào MyMy', () => Gallery.import(fresh));
    if (names == null || !mounted) return;
    await store.setConf('sug', today);
    if (mounted) push(context, EditPage(entry: draft(today, names)));
  }

  Widget? suggestion() {
    if (access == null || store.conf('sug', '') == today) return null;
    if (access! && fresh.isEmpty) return null;
    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(color: sand, borderRadius: BorderRadius.circular(20)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(access! ? 'Hôm nay bạn có ${fresh.length} ảnh mới trong máy' : 'Cho MyMy xem thư viện ảnh để gợi ý viết từ ảnh trong ngày', style: const TextStyle(fontWeight: FontWeight.w600)),
          if (access!)
            Padding(
              padding: const EdgeInsets.only(top: 10),
              child: SizedBox(
                height: 92,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  itemCount: fresh.length,
                  separatorBuilder: (_, _) => const SizedBox(width: 8),
                  itemBuilder: (_, i) => SizedBox(width: 92, child: Rounded(child: PhoneThumb(fresh[i], key: ValueKey(fresh[i].id)))),
                ),
              ),
            ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            children: [
              FilledButton(
                onPressed: access!
                    ? writeFrom
                    : () async {
                        if (!await Gallery.request() && mounted) toast(context, 'Chưa có quyền xem ảnh. Bạn vẫn chọn ảnh thủ công được.');
                        load();
                      },
                child: Text(access! ? 'Viết từ ảnh này' : 'Cho phép'),
              ),
              TextButton(onPressed: () => store.setConf('sug', today), child: const Text('Để sau')),
            ],
          ),
        ],
      ),
    );
  }

  Widget? memoryCard() {
    if (!store.flag('mem', true)) return null;
    final m = store.memories(widget.day), f = m.expand((e) => e.photos).toList();
    if (m.isEmpty) return null;
    final n = parseDay(widget.day).year - parseDay(m.first.day).year;
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Material(
        color: brown,
        clipBehavior: Clip.antiAlias,
        borderRadius: BorderRadius.circular(24),
        child: InkWell(
          onTap: () => push(context, MemoryPage(day: widget.day)),
          child: Stack(
            children: [
              if (f.isNotEmpty) Positioned.fill(child: Pic(f.first.file, cache: 1000)),
              Container(
                width: double.infinity,
                padding: EdgeInsets.fromLTRB(18, f.isEmpty ? 20 : 150, 18, 16),
                decoration: const BoxDecoration(gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Colors.transparent, Color(0xe63b2417)])),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Ngày này $n năm trước', style: head.copyWith(color: Colors.white, fontSize: 23)),
                    Text(m.first.heading, style: const TextStyle(color: Colors.white, fontSize: 16)),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget? backupNote() {
    final es = store.live;
    if (es.length < 5) return null;
    final last = store.conf('backup', '');
    if (last.isNotEmpty && DateTime.now().difference(parseDay(last)).inDays < 30) return null;
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Row(
        children: [
          Expanded(child: Text(last.isEmpty ? 'Bạn chưa sao lưu lần nào.' : 'Lần sao lưu gần nhất: ${vnDay(last)}.', style: const TextStyle(color: soft))),
          TextButton(onPressed: () => push(context, const SettingsPage()), child: const Text('Sao lưu')),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final tags = store.tags;
    if (!tags.contains(tag)) tag = '';
    final es = store.search(q.text, tag), idle = q.text.trim().isEmpty && tag.isEmpty;
    return CustomScrollView(
      slivers: [
        SliverAppBar(
          pinned: true,
          title: const Text('MyMy'),
          actions: [IconButton(tooltip: 'Cài đặt', icon: const Icon(Icons.tune), onPressed: () => push(context, const SettingsPage()))],
        ),
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 0),
          sliver: SliverToBoxAdapter(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                TextField(
                  controller: q,
                  onChanged: (_) => setState(() {}),
                  textInputAction: TextInputAction.search,
                  decoration: InputDecoration(
                    hintText: 'Tìm trong nhật ký',
                    prefixIcon: const Icon(Icons.search),
                    suffixIcon: q.text.isEmpty ? null : IconButton(tooltip: 'Xóa', icon: const Icon(Icons.close), onPressed: () => setState(q.clear)),
                  ),
                ),
                const SizedBox(height: 8),
                if (tags.isNotEmpty)
                  SizedBox(
                    height: 50,
                    child: ListView(
                      scrollDirection: Axis.horizontal,
                      children: [
                        for (final t in ['', ...tags])
                          Padding(
                            padding: const EdgeInsets.only(right: 8),
                            child: TagChip(t.isEmpty ? 'Tất cả' : '#$t', on: tag == t, onTap: () => setState(() => tag = t)),
                          ),
                      ],
                    ),
                  ),
                const SizedBox(height: 8),
                if (idle) ...[?memoryCard(), ?suggestion(), ?backupNote()],
              ],
            ),
          ),
        ),
        if (es.isEmpty)
          SliverToBoxAdapter(
            child: idle
                ? Empty('Chưa có bài nào. Bắt đầu với hôm nay nhé.', action: 'Viết bài đầu tiên', onTap: () => push(context, EditPage(entry: draft(today))))
                : Empty(
                    'Không tìm thấy bài nào.',
                    action: 'Bỏ lọc',
                    onTap: () => setState(() {
                      q.clear();
                      tag = '';
                    }),
                  ),
          ),
        FeedSliver(es),
      ],
    );
  }
}

class TagChip extends StatelessWidget {
  const TagChip(this.label, {super.key, required this.on, required this.onTap});
  final String label;
  final bool on;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => ChoiceChip(
    label: Text(label),
    labelStyle: TextStyle(fontFamily: 'BeVietnam', fontWeight: FontWeight.w600, color: on ? Colors.white : deep),
    selected: on,
    onSelected: (_) => onTap(),
  );
}
