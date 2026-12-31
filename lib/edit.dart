import 'dart:async';

import 'package:flutter/material.dart';

import 'gallery.dart';
import 'home.dart';
import 'remind.dart';
import 'rich.dart';
import 'store.dart';
import 'theme.dart';

Entry draft(String day, [List<String> photos = const []]) => Entry(day: day, pos: store.nextPos(day), blocks: [for (final f in photos) Block.photo(f), Block.text('')]);
String cleanTag(String s) => s.trim().replaceAll(RegExp(r'^#+|\s+(?=\s)'), '').trim();

class SubRow extends StatelessWidget {
  const SubRow(this.e, this.s, {super.key, this.changed, this.trailing});
  final Entry e;
  final Sub s;

  /// Khi đang soạn, trang soạn tự lo việc lưu.
  final VoidCallback? changed;
  final Widget? trailing;
  void _save() => changed == null ? store.save(e) : changed!();
  @override
  Widget build(BuildContext context) => Container(
    decoration: const BoxDecoration(border: Border(top: BorderSide(color: line))),
    child: Row(
      children: [
        s.done == null
            ? const SizedBox(width: 48, height: 48, child: Icon(Icons.circle, size: 9, color: brown))
            : Checkbox(
                value: s.done,
                semanticLabel: s.title,
                onChanged: (v) {
                  s.done = v;
                  _save();
                },
              ),
        Expanded(
          child: InkWell(
            onTap: () => editSub(context, e, s, _save),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(s.title, style: TextStyle(fontSize: 16, decoration: s.done == true ? TextDecoration.lineThrough : null, color: s.done == true ? soft : deep)),
                  if (s.note.isNotEmpty) Text(s.note, style: const TextStyle(color: soft, fontSize: 14)),
                ],
              ),
            ),
          ),
        ),
        if (s.photo != null) Padding(padding: const EdgeInsets.symmetric(horizontal: 6), child: Rounded(radius: 10, child: Pic(s.photo!, width: 52, height: 52, cache: 160))),
        ?trailing,
      ],
    ),
  );
}

class AddSub extends StatelessWidget {
  const AddSub(this.e, {super.key, this.changed});
  final Entry e;
  final VoidCallback? changed;
  @override
  Widget build(BuildContext context) => Align(
    alignment: Alignment.centerLeft,
    child: TextButton.icon(onPressed: () => editSub(context, e, null, changed ?? () => store.save(e)), icon: const Icon(Icons.add), label: const Text('Thêm mục con')),
  );
}

Future<void> editSub(BuildContext c, Entry e, Sub? old, VoidCallback saved) => showModalBottomSheet<void>(
  context: c,
  isScrollControlled: true,
  useSafeArea: true,
  backgroundColor: cream,
  builder: (_) => _SubSheet(e, old, saved),
);

class _SubSheet extends StatefulWidget {
  const _SubSheet(this.e, this.old, this.saved);
  final Entry e;
  final Sub? old;
  final VoidCallback saved;
  @override
  State<_SubSheet> createState() => _SubSheetState();
}

class _SubSheetState extends State<_SubSheet> {
  late final Sub s = widget.old?.copy() ?? Sub(done: false);
  late final t = TextEditingController(text: s.title), n = TextEditingController(text: s.note);
  bool warn = false;
  @override
  void dispose() {
    t.dispose();
    n.dispose();
    super.dispose();
  }

  void save() {
    s
      ..title = t.text.trim()
      ..note = n.text.trim();
    if (s.title.isEmpty) return setState(() => warn = true);
    final i = widget.e.subs.indexWhere((x) => x.id == s.id);
    i < 0 ? widget.e.subs.add(s) : widget.e.subs[i] = s;
    widget.saved();
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) => SingleChildScrollView(
    padding: EdgeInsets.fromLTRB(18, 20, 18, 20 + MediaQuery.viewInsetsOf(context).bottom + MediaQuery.paddingOf(context).bottom),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(widget.old == null ? 'Thêm mục con' : 'Mục con', style: head.copyWith(fontSize: 22)),
        const SizedBox(height: 12),
        TextField(controller: t, autofocus: widget.old == null, textCapitalization: TextCapitalization.sentences, decoration: InputDecoration(labelText: 'Tên mục', errorText: warn ? 'Nhập tên mục trước nhé' : null)),
        const SizedBox(height: 10),
        TextField(controller: n, minLines: 3, maxLines: 8, textCapitalization: TextCapitalization.sentences, decoration: const InputDecoration(labelText: 'Ghi chú', alignLabelWithHint: true)),
        SwitchListTile(contentPadding: EdgeInsets.zero, title: const Text('Có ô tick'), value: s.done != null, onChanged: (v) => setState(() => s.done = v ? false : null)),
        if (s.photo != null) Padding(padding: const EdgeInsets.only(bottom: 8), child: Rounded(child: Pic(s.photo!, height: 200, cache: 900))),
        Wrap(
          spacing: 8,
          children: [
            OutlinedButton.icon(
              icon: const Icon(Icons.photo_outlined),
              label: Text(s.photo == null ? 'Thêm ảnh' : 'Đổi ảnh'),
              onPressed: () async {
                final f = await pickPhotos(context, many: false);
                if (f.isNotEmpty && mounted) setState(() => s.photo = f.first);
              },
            ),
            if (s.photo != null) TextButton(onPressed: () => setState(() => s.photo = null), child: const Text('Bỏ ảnh')),
            if (widget.old != null)
              TextButton(
                onPressed: () {
                  widget.e.subs.removeWhere((x) => x.id == s.id);
                  widget.saved();
                  Navigator.pop(context);
                },
                child: const Text('Xóa mục con'),
              ),
          ],
        ),
        const SizedBox(height: 8),
        FilledButton(onPressed: save, child: const Text('Lưu')),
      ],
    ),
  );
}

class EditPage extends StatefulWidget {
  const EditPage({super.key, required this.entry});
  final Entry entry;
  @override
  State<EditPage> createState() => _EditPageState();
}

/// Một khối đang soạn, giữ ô nhập riêng.
class _Item {
  _Item(this.block) : c = block.photo == null ? RichController(block.text) : TextEditingController(text: block.caption);
  final Block block;
  final TextEditingController c;
  final focus = FocusNode();
  void free() {
    c.dispose();
    focus.dispose();
  }
}

class _EditPageState extends State<EditPage> with WidgetsBindingObserver {
  Entry get e => widget.entry;
  late final title = TextEditingController(text: e.title);
  final newTag = TextEditingController();
  late final List<_Item> items;
  _Item? last;
  Timer? wait;
  bool dirty = false, gone = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    items = [for (final b in e.blocks) _Item(b)];
    if (items.isEmpty || items.last.block.photo != null) items.add(_Item(Block.text('')));
    for (final i in items) {
      watch(i);
    }
    title.addListener(() {
      if (title.text != e.title) {
        e.title = title.text;
        touch();
      }
    });
    // Ảnh vừa chép vào phải được lưu ngay, kể cả khi app bị tắt.
    if (e.photos.isNotEmpty && store.byId(e.id) == null) dirty = true;
  }

  void watch(_Item i) {
    i.focus.addListener(() {
      if (i.focus.hasFocus) last = i;
    });
    i.c.addListener(() {
      final b = i.block;
      if (b.photo == null ? b.text == i.c.text : b.caption == i.c.text) return;
      b.photo == null ? b.text = i.c.text : b.caption = i.c.text;
      touch();
    });
  }

  void touch() {
    dirty = true;
    wait?.cancel();
    wait = Timer(const Duration(milliseconds: 600), flush);
  }

  void change(VoidCallback f) {
    setState(f);
    touch();
  }

  Future<void> flush() async {
    wait?.cancel();
    if (!dirty || gone) return;
    e.blocks = [for (final i in items) i.block];
    if (e.isBlank && store.byId(e.id) == null) return;
    dirty = false;
    await store.save(e);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState s) {
    if (s != AppLifecycleState.resumed) flush();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    wait?.cancel();
    for (final i in items) {
      i.free();
    }
    title.dispose();
    newTag.dispose();
    super.dispose();
  }

  Future<void> leaving() async {
    if (gone) return;
    await flush();
    if (e.isBlank) {
      if (store.byId(e.id) != null) await store.erase(e);
    } else if (!store.flag('asked', false)) {
      await store.setConf('asked', '1');
      await Remind.ask();
    }
  }

  Future<void> addPhotos() async {
    final at = last == null ? items.length : items.indexOf(last!) + 1;
    final fs = await pickPhotos(context);
    if (fs.isEmpty || !mounted) return;
    change(() {
      final add = [for (final f in fs) _Item(Block.photo(f))];
      // Đoạn trống cuối bài thì đặt ảnh lên trước nó.
      var i = at.clamp(0, items.length);
      if (i > 0 && items[i - 1].block.photo == null && items[i - 1].c.text.isEmpty) i--;
      if (i == items.length || items[i].block.photo != null) add.add(_Item(Block.text('')));
      add.forEach(watch);
      items.insertAll(i, add);
      last = null;
    });
    flush();
  }

  void removePhoto(_Item i) {
    change(() {
      final k = items.indexOf(i);
      items.removeAt(k);
      if (last == i) last = null;
    });
    toast(context, 'Đã bỏ ảnh khỏi bài');
  }

  RichController? get target {
    final i = last ?? items.where((x) => x.block.photo == null).lastOrNull;
    return i?.c is RichController ? i!.c as RichController : null;
  }

  void addTag() {
    final t = cleanTag(newTag.text);
    if (t.isEmpty) return;
    change(() {
      if (!e.tags.contains(t)) e.tags.add(t);
      newTag.clear();
    });
  }

  Future<void> pickDay() async {
    final now = DateTime.now(), d = parseDay(e.day);
    final r = await showDatePicker(context: context, initialDate: d.isAfter(now) ? now : d, firstDate: DateTime(1950), lastDate: now);
    if (r != null && mounted) {
      change(() {
        final day = isoDay(r);
        if (day != e.day) {
          e.pos = store.nextPos(day);
          e.day = day;
        }
      });
    }
  }

  Widget label(String s) => Padding(padding: const EdgeInsets.only(top: 20, bottom: 6), child: Text(s, style: const TextStyle(fontWeight: FontWeight.w600)));
  static const bare = InputDecoration(border: InputBorder.none, enabledBorder: InputBorder.none, focusedBorder: InputBorder.none, filled: false, isDense: true, contentPadding: EdgeInsets.symmetric(vertical: 8));

  @override
  Widget build(BuildContext context) => PopScope(
    onPopInvokedWithResult: (did, _) {
      if (did) leaving();
    },
    child: Scaffold(
      appBar: AppBar(
        title: const Text('Soạn bài'),
        actions: [
          IconButton(
            tooltip: 'Xóa bài',
            icon: const Icon(Icons.delete_outline),
            onPressed: () async {
              await flush();
              if (!context.mounted) return;
              if (store.byId(e.id) != null) {
                gone = true;
                await store.moveToTrash(e);
                if (context.mounted) toast(context, 'Đã chuyển vào thùng rác, giữ 30 ngày');
              }
              if (context.mounted) Navigator.pop(context);
            },
          ),
          Padding(
            padding: const EdgeInsets.only(right: 12),
            child: FilledButton(onPressed: () => Navigator.maybePop(context), child: const Text('Xong')),
          ),
        ],
      ),
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 32),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Align(
                      alignment: Alignment.centerLeft,
                      child: ActionChip(
                        avatar: const Icon(Icons.event_outlined, size: 18, color: deep),
                        label: Text('${weekdays[parseDay(e.day).weekday - 1]}, ${vnDay(e.day)}'),
                        onPressed: pickDay,
                      ),
                    ),
                    TextField(controller: title, maxLines: null, textInputAction: TextInputAction.next, textCapitalization: TextCapitalization.sentences, style: head.copyWith(fontSize: 27), decoration: bare.copyWith(hintText: 'Tiêu đề')),
                    for (final i in items) block(i),
                    label('Mục con'),
                    ReorderableListView.builder(
                      shrinkWrap: true,
                      physics: const NeverScrollableScrollPhysics(),
                      buildDefaultDragHandles: false,
                      itemCount: e.subs.length,
                      onReorderItem: (a, b) => change(() => e.subs.insert(b, e.subs.removeAt(a))),
                      itemBuilder: (_, i) => SubRow(
                        e,
                        e.subs[i],
                        key: ValueKey(e.subs[i].id),
                        changed: () => change(() {}),
                        trailing: ReorderableDragStartListener(index: i, child: const Padding(padding: EdgeInsets.all(10), child: Icon(Icons.drag_handle, color: soft, semanticLabel: 'Kéo để sắp xếp'))),
                      ),
                    ),
                    AddSub(e, changed: () => change(() {})),
                    label('Tag'),
                    Wrap(
                      spacing: 8,
                      runSpacing: 2,
                      children: [
                        for (final t in {...store.tags, ...e.tags}) TagChip('#$t', on: e.tags.contains(t), onTap: () => change(() => e.tags.contains(t) ? e.tags.remove(t) : e.tags.add(t))),
                      ],
                    ),
                    const SizedBox(height: 6),
                    TextField(controller: newTag, onSubmitted: (_) => addTag(), decoration: InputDecoration(hintText: 'Tag mới', suffixIcon: IconButton(tooltip: 'Thêm tag', icon: const Icon(Icons.add), onPressed: addTag))),
                    label('Tâm trạng'),
                    Wrap(
                      spacing: 8,
                      children: [
                        for (final (i, m) in moods.indexed) TagChip(m, on: e.mood == i, onTap: () => change(() => e.mood = e.mood == i ? null : i)),
                      ],
                    ),
                  ],
                ),
              ),
            ),
            Container(
              decoration: const BoxDecoration(color: paper, border: Border(top: BorderSide(color: line))),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceAround,
                children: [
                  tool(Icons.format_bold, 'In đậm', () => target?.wrap('**')),
                  tool(Icons.format_italic, 'In nghiêng', () => target?.wrap('_')),
                  tool(Icons.format_list_bulleted, 'Danh sách', () => target?.prefix('- ')),
                  tool(Icons.format_quote, 'Trích dẫn', () => target?.prefix('> ')),
                  tool(Icons.add_photo_alternate_outlined, 'Chèn ảnh', addPhotos),
                ],
              ),
            ),
          ],
        ),
      ),
    ),
  );

  Widget tool(IconData i, String t, VoidCallback f) => IconButton(icon: Icon(i), tooltip: t, onPressed: f);

  Widget block(_Item i) {
    if (i.block.photo == null) {
      return TextField(
        key: ObjectKey(i),
        controller: i.c,
        focusNode: i.focus,
        maxLines: null,
        keyboardType: TextInputType.multiline,
        textCapitalization: TextCapitalization.sentences,
        style: const TextStyle(fontSize: 16.5, height: 1.55),
        decoration: bare.copyWith(hintText: 'Viết gì đó…'),
      );
    }
    return Padding(
      key: ObjectKey(i),
      padding: const EdgeInsets.only(top: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Stack(
            children: [
              ConstrainedBox(
                constraints: const BoxConstraints(maxHeight: 420, minWidth: double.infinity),
                child: Rounded(child: Pic(i.block.photo!, cache: 1080)),
              ),
              Positioned(
                top: 6,
                right: 6,
                child: IconButton.filled(style: IconButton.styleFrom(backgroundColor: cream, foregroundColor: deep), tooltip: 'Bỏ ảnh', icon: const Icon(Icons.close), onPressed: () => removePhoto(i)),
              ),
            ],
          ),
          TextField(controller: i.c, focusNode: i.focus, style: const TextStyle(color: soft, fontSize: 15), decoration: bare.copyWith(hintText: 'Thêm chú thích')),
        ],
      ),
    );
  }
}
