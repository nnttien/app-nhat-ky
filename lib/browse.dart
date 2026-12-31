import 'package:flutter/material.dart';

import 'backup.dart';
import 'edit.dart';
import 'home.dart';
import 'rich.dart';
import 'store.dart';
import 'theme.dart';

class CalendarPage extends StatefulWidget {
  const CalendarPage({super.key});
  @override
  State<CalendarPage> createState() => _CalendarPageState();
}

class _CalendarPageState extends State<CalendarPage> {
  DateTime m = DateTime(DateTime.now().year, DateTime.now().month);
  void move(int n) => setState(() => m = DateTime(m.year, m.month + n));

  @override
  Widget build(BuildContext context) {
    final prefix = isoDay(m).substring(0, 7);
    final es = store.live.where((e) => e.day.startsWith(prefix)).toList();
    final days = DateTime(m.year, m.month + 1, 0).day;
    return CustomScrollView(
      slivers: [
        SliverAppBar(
          pinned: true,
          title: InkWell(
            onTap: () async {
              final d = await showDatePicker(context: context, initialDate: m, firstDate: DateTime(1950), lastDate: DateTime(2100), initialDatePickerMode: DatePickerMode.year);
              if (d != null) setState(() => m = DateTime(d.year, d.month));
            },
            child: Text('Tháng ${m.month}, ${m.year}'),
          ),
          actions: [
            IconButton(tooltip: 'Tháng trước', icon: const Icon(Icons.chevron_left), onPressed: () => move(-1)),
            IconButton(tooltip: 'Tháng sau', icon: const Icon(Icons.chevron_right), onPressed: () => move(1)),
          ],
        ),
        SliverPadding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          sliver: SliverToBoxAdapter(
            child: Row(
              children: [
                for (final d in ['T2', 'T3', 'T4', 'T5', 'T6', 'T7', 'CN']) Expanded(child: Text(d, textAlign: TextAlign.center, style: const TextStyle(color: soft, fontSize: 13))),
              ],
            ),
          ),
        ),
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(16, 6, 16, 8),
          sliver: SliverGrid.count(
            crossAxisCount: 7,
            mainAxisSpacing: 4,
            crossAxisSpacing: 4,
            childAspectRatio: .82,
            children: [
              for (var i = 1; i < m.weekday; i++) const SizedBox(),
              for (var i = 1; i <= days; i++) cell(isoDay(DateTime(m.year, m.month, i)), i, es),
            ],
          ),
        ),
        SliverPadding(
          padding: const EdgeInsets.symmetric(horizontal: 18),
          sliver: SliverToBoxAdapter(child: Text(es.isEmpty ? 'Tháng này chưa có bài. Bấm vào một ngày để viết.' : '${es.length} bài trong tháng này', style: const TextStyle(fontWeight: FontWeight.w600))),
        ),
        FeedSliver(es),
      ],
    );
  }

  Widget cell(String day, int n, List<Entry> month) {
    final es = month.where((e) => e.day == day).toList(), f = es.expand((e) => e.photos).firstOrNull;
    return Semantics(
      button: true,
      label: '${vnDay(day)}, ${es.length} bài',
      excludeSemantics: true,
      child: Material(
        color: es.isEmpty ? Colors.transparent : brown,
        clipBehavior: Clip.antiAlias,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10), side: day == today ? const BorderSide(color: pink, width: 3) : BorderSide.none),
        child: InkWell(
          onTap: () => push(context, DayPage(day)),
          child: Stack(
            fit: StackFit.expand,
            children: [
              if (f != null) Pic(f.file, cache: 160),
              if (f != null) const ColoredBox(color: Color(0x553b2417)),
              Center(
                child: Text('$n', style: TextStyle(fontWeight: FontWeight.w600, color: es.isEmpty ? deep : Colors.white)),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class PhotosPage extends StatelessWidget {
  const PhotosPage({super.key});
  @override
  Widget build(BuildContext context) {
    final all = store.live.expand((e) => e.photos).toList();
    final months = <String, List<int>>{};
    for (final (i, f) in all.indexed) {
      (months[f.entry.day.substring(0, 7)] ??= []).add(i);
    }
    return CustomScrollView(
      slivers: [
        const SliverAppBar(pinned: true, title: Text('Ảnh')),
        if (all.isEmpty) const SliverToBoxAdapter(child: Empty('Ảnh bạn thêm vào bài viết sẽ hiện ở đây.')),
        for (final m in months.entries) ...[
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
            sliver: SliverToBoxAdapter(child: Text('Tháng ${int.parse(m.key.substring(5))}, ${m.key.substring(0, 4)}', style: const TextStyle(fontWeight: FontWeight.w600))),
          ),
          SliverPadding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            sliver: SliverGrid.builder(
              gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(maxCrossAxisExtent: 140, mainAxisSpacing: 4, crossAxisSpacing: 4),
              itemCount: m.value.length,
              itemBuilder: (_, i) => GestureDetector(
                onTap: () => push(context, PhotoPage(all, m.value[i])),
                child: Rounded(radius: 8, child: Pic(all[m.value[i]].file, cache: 300, label: all[m.value[i]].caption)),
              ),
            ),
          ),
        ],
        const SliverPadding(padding: EdgeInsets.only(bottom: 96)),
      ],
    );
  }
}

class PhotoPage extends StatefulWidget {
  const PhotoPage(this.photos, this.start, {super.key});
  final List<Photo> photos;
  final int start;
  @override
  State<PhotoPage> createState() => _PhotoPageState();
}

class _PhotoPageState extends State<PhotoPage> {
  late int i = widget.start;
  late final c = PageController(initialPage: widget.start);
  @override
  void dispose() {
    c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final f = widget.photos[i];
    return Scaffold(
      backgroundColor: const Color(0xff21130b),
      appBar: AppBar(backgroundColor: const Color(0xff21130b), foregroundColor: Colors.white, title: Text(vnDay(f.entry.day), style: head.copyWith(color: Colors.white, fontSize: 20))),
      body: Column(
        children: [
          Expanded(
            child: PageView.builder(
              controller: c,
              itemCount: widget.photos.length,
              onPageChanged: (n) => setState(() => i = n),
              itemBuilder: (_, n) => InteractiveViewer(maxScale: 5, child: Center(child: Pic(widget.photos[n].file, fit: BoxFit.contain, cache: 2000))),
            ),
          ),
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Row(
                children: [
                  Expanded(child: Text(f.caption, maxLines: 3, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Colors.white))),
                  const SizedBox(width: 12),
                  FilledButton(style: FilledButton.styleFrom(backgroundColor: sand, foregroundColor: deep), onPressed: () => push(context, DayPage(f.entry.day)), child: const Text('Mở bài viết')),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class TagsPage extends StatelessWidget {
  const TagsPage({super.key});
  @override
  Widget build(BuildContext context) {
    final tags = store.tags;
    return CustomScrollView(
      slivers: [
        const SliverAppBar(pinned: true, title: Text('Tag')),
        if (tags.isEmpty) const SliverToBoxAdapter(child: Empty('Gắn tag khi viết bài, ví dụ "Du lịch", để xem lại theo chủ đề.')),
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(16, 6, 16, 96),
          sliver: SliverGrid.builder(
            gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(maxCrossAxisExtent: 240, mainAxisSpacing: 12, crossAxisSpacing: 12, mainAxisExtent: 190),
            itemCount: tags.length,
            itemBuilder: (_, i) {
              final es = store.withTag(tags[i]), f = es.expand((e) => e.photos).toList();
              return Material(
                color: paper,
                clipBehavior: Clip.antiAlias,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18), side: const BorderSide(color: line)),
                child: InkWell(
                  onTap: () => push(context, TagPage(tags[i])),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Expanded(child: f.isEmpty ? const ColoredBox(color: sand) : Pic(f.first.file)),
                      Padding(
                        padding: const EdgeInsets.fromLTRB(14, 8, 14, 10),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('#${tags[i]}', maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16)),
                            Text('${es.length} bài, ${f.length} ảnh', style: const TextStyle(color: soft, fontSize: 14)),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
        ),
      ],
    );
  }
}

class TagPage extends StatefulWidget {
  const TagPage(this.tag, {super.key});
  final String tag;
  @override
  State<TagPage> createState() => _TagPageState();
}

class _TagPageState extends State<TagPage> {
  late String tag = widget.tag;
  Future<void> rename() async {
    final c = TextEditingController(text: tag);
    final n = await showDialog<String>(
      context: context,
      builder: (d) => AlertDialog(
        title: const Text('Đổi tên tag'),
        content: TextField(controller: c, autofocus: true, maxLength: 30),
        actions: [TextButton(onPressed: () => Navigator.pop(d), child: const Text('Hủy')), FilledButton(onPressed: () => Navigator.pop(d, c.text), child: const Text('Lưu'))],
      ),
    );
    final t = cleanTag(n ?? '');
    if (t.isEmpty || t == tag) return;
    await store.renameTag(tag, t);
    if (mounted) setState(() => tag = t);
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: store,
    builder: (_, _) => Scaffold(
      appBar: AppBar(title: Text('#$tag'), actions: [IconButton(tooltip: 'Đổi tên tag', icon: const Icon(Icons.edit_outlined), onPressed: rename)]),
      body: CustomScrollView(slivers: [FeedSliver(store.withTag(tag))]),
    ),
  );
}

class DayPage extends StatefulWidget {
  const DayPage(this.day, {super.key});
  final String day;
  @override
  State<DayPage> createState() => _DayPageState();
}

class _DayPageState extends State<DayPage> {
  final folded = <String>{};
  void write() => push(context, EditPage(entry: draft(widget.day)));

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: store,
    builder: (_, _) {
      final es = store.onDay(widget.day), future = widget.day.compareTo(today) > 0;
      return Scaffold(
        appBar: AppBar(
          title: Text(vnDay(widget.day)),
          actions: [
            if (es.isNotEmpty) IconButton(tooltip: 'Xuất PDF ngày này', icon: const Icon(Icons.picture_as_pdf_outlined), onPressed: () => savePdf(context, es, 'MyMy-${widget.day}.pdf')),
            if (!future) IconButton(tooltip: 'Viết thêm cho ngày này', icon: const Icon(Icons.add), onPressed: write),
          ],
        ),
        body: es.isEmpty
            ? Center(
                child: future ? const Empty('Ngày này chưa tới.') : Empty('Ngày này chưa có gì.', action: 'Viết cho ngày này', onTap: write),
              )
            : ReorderableListView.builder(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 32),
                buildDefaultDragHandles: false,
                header: Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Text('${weekdays[parseDay(widget.day).weekday - 1]}, ${es.length} mục', style: const TextStyle(color: soft)),
                ),
                itemCount: es.length,
                onReorderItem: (a, b) {
                  es.insert(b, es.removeAt(a));
                  for (final (i, e) in es.indexed) {
                    e.pos = i;
                  }
                  store.saveAll(es);
                },
                itemBuilder: (_, i) => card(es[i], i, es.length > 1),
              ),
      );
    },
  );

  Widget card(Entry e, int i, bool drag) {
    final fold = folded.contains(e.id), photos = e.photos;
    return Container(
      key: ValueKey(e.id),
      margin: const EdgeInsets.only(bottom: 14),
      padding: const EdgeInsets.fromLTRB(16, 8, 10, 12),
      decoration: BoxDecoration(color: paper, borderRadius: BorderRadius.circular(22), border: Border.all(color: line)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(child: Text(e.heading, style: head.copyWith(fontSize: 21))),
              IconButton(tooltip: 'Sửa bài', icon: const Icon(Icons.edit_outlined), onPressed: () => push(context, EditPage(entry: e))),
              IconButton(tooltip: fold ? 'Mở ra' : 'Thu gọn', icon: Icon(fold ? Icons.expand_more : Icons.expand_less), onPressed: () => setState(() => fold ? folded.remove(e.id) : folded.add(e.id))),
              if (drag)
                ReorderableDragStartListener(
                  index: i,
                  child: const Padding(padding: EdgeInsets.all(10), child: Icon(Icons.drag_handle, color: soft, semanticLabel: 'Kéo để sắp xếp')),
                ),
            ],
          ),
          if (!fold)
            Padding(
              padding: const EdgeInsets.only(right: 6),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (final b in e.blocks)
                    if (b.photo != null) ...[
                      const SizedBox(height: 8),
                      GestureDetector(
                        onTap: () => push(context, PhotoPage(photos, photos.indexWhere((f) => f.file == b.photo))),
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(maxHeight: 420),
                          child: Rounded(child: Pic(b.photo!, cache: 1080, label: b.caption)),
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.only(top: 4, bottom: 8),
                        child: b.caption.isEmpty ? null : Text(b.caption, style: const TextStyle(color: soft, fontSize: 14)),
                      ),
                    ] else if (b.text.trim().isNotEmpty)
                      RichView(b.text.trim()),
                  Meta(e),
                  const SizedBox(height: 8),
                  for (final s in e.subs) SubRow(e, s),
                  AddSub(e),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

Future<void> savePdf(BuildContext c, List<Entry> es, String name) async {
  final ok = await busy(c, 'Đang tạo PDF', () => exportPdf(es, name));
  if (ok == true && c.mounted) toast(c, 'Đã lưu $name');
}
