import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:photo_manager/photo_manager.dart';

import 'edit.dart';
import 'gallery.dart';
import 'home.dart';
import 'native.dart';
import 'store.dart';
import 'theme.dart';

class Slide {
  const Slide(this.path, this.caption);
  final String path, caption;
}

List<Slide> slidesOf(List<Entry> es) => [
  for (final e in es)
    for (final f in e.photos) Slide(store.photoPath(f.file), '${f.caption.isEmpty ? e.heading : f.caption}\n${vnDay(e.day)}'),
];

class MemoryPage extends StatefulWidget {
  const MemoryPage({super.key, required this.day, this.autoplay = false});
  final String day;
  final bool autoplay;
  @override
  State<MemoryPage> createState() => _MemoryPageState();
}

class _MemoryPageState extends State<MemoryPage> {
  /// Ảnh trong máy chụp đúng ngày này, ở những năm chưa có ảnh trong nhật ký.
  final phone = <int, List<AssetEntity>>{};

  @override
  void initState() {
    super.initState();
    load();
    if (widget.autoplay && slidesOf(store.memories(widget.day)).length >= 2) {
      WidgetsBinding.instance.addPostFrameCallback((_) => play());
    }
  }

  Future<void> load() async {
    if (!await Gallery.allowed()) return;
    final d = parseDay(widget.day);
    final have = {for (final e in store.memories(widget.day)) if (e.photos.isNotEmpty) parseDay(e.day).year};
    for (var y = d.year - 1; y >= d.year - 12; y--) {
      // 29/2 không có ở năm thường.
      if (have.contains(y) || DateTime(y, d.month, d.day).month != d.month) continue;
      try {
        final a = await Gallery.onDay(DateTime(y, d.month, d.day), limit: 12);
        if (!mounted) return;
        if (a.isNotEmpty) setState(() => phone[y] = a);
      } catch (_) {}
    }
  }

  Future<void> play() async {
    final s = slidesOf(store.memories(widget.day));
    if (phone.isNotEmpty) {
      await busy(context, 'Đang ghép ảnh', () async {
        for (final a in phone.values.expand((x) => x).take(20)) {
          final f = await a.originFile;
          if (f != null) s.add(Slide(f.path, vnDay(isoDay(a.createDateTime))));
        }
      });
    }
    if (!mounted) return;
    if (s.isEmpty) return toast(context, 'Chưa có ảnh để ghép video');
    final d = parseDay(widget.day);
    push(context, PlayerPage(slides: s.take(40).toList(), title: 'Ngày này năm trước', subtitle: '${d.day} tháng ${d.month}'));
  }

  Future<void> write(int year) async {
    final names = await busy(context, 'Đang chép ảnh vào MyMy', () => Gallery.import(phone[year]!));
    if (names == null || !mounted) return;
    final d = parseDay(widget.day);
    setState(() => phone.remove(year));
    push(context, EditPage(entry: draft(isoDay(DateTime(year, d.month, d.day)), names)));
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: store,
    builder: (_, _) {
      final es = store.memories(widget.day), year = parseDay(widget.day).year;
      final n = slidesOf(es).length + phone.values.fold(0, (a, b) => a + b.length);
      final years = {...es.map((e) => parseDay(e.day).year), ...phone.keys}.toList()..sort((a, b) => b - a);
      return Scaffold(
        appBar: AppBar(title: const Text('Ngày này năm trước')),
        body: ListView(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 32),
          children: [
            if (years.isEmpty) const Empty('Ngày này các năm trước chưa có bài hay ảnh nào.'),
            if (n > 0) FilledButton.icon(onPressed: play, icon: const Icon(Icons.play_arrow), label: Text('Xem video kỉ niệm (${n > 40 ? 40 : n} ảnh)')),
            for (final y in years) ...[
              Padding(padding: const EdgeInsets.only(top: 18, bottom: 8), child: Text('${year - y} năm trước', style: head.copyWith(fontSize: 21))),
              for (final e in es.where((e) => parseDay(e.day).year == y)) EntryCard(e),
              if (phone[y] != null) ...[
                const Text('Ảnh trong máy bạn', style: TextStyle(color: soft)),
                const SizedBox(height: 6),
                GridView.count(
                  crossAxisCount: 3,
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  mainAxisSpacing: 4,
                  crossAxisSpacing: 4,
                  children: [for (final a in phone[y]!) Rounded(radius: 8, child: PhoneThumb(a, key: ValueKey(a.id)))],
                ),
                Align(alignment: Alignment.centerLeft, child: TextButton(onPressed: () => write(y), child: const Text('Viết nhật ký từ các ảnh này'))),
              ],
            ],
            const SizedBox(height: 12),
            OutlinedButton(onPressed: () => push(context, EditPage(entry: draft(today))), child: const Text('Viết tiếp cho hôm nay')),
          ],
        ),
      );
    },
  );
}

/// Xem trước video ngay trong app; chỉ tạo file MP4 khi bấm lưu.
class PlayerPage extends StatefulWidget {
  const PlayerPage({super.key, required this.slides, required this.title, required this.subtitle});
  final List<Slide> slides;
  final String title, subtitle;
  @override
  State<PlayerPage> createState() => _PlayerPageState();
}

class _PlayerPageState extends State<PlayerPage> {
  static const night = Color(0xff21130b);
  late final use = List.filled(widget.slides.length, true);

  /// 0 là thẻ tiêu đề.
  int i = 0, sec = 3;
  bool cap = true, playing = true;
  Timer? t;
  List<Slide> get on => [for (final (k, s) in widget.slides.indexed) if (use[k]) s];

  @override
  void initState() {
    super.initState();
    arm();
  }

  @override
  void dispose() {
    t?.cancel();
    super.dispose();
  }

  void arm() {
    t?.cancel();
    if (!playing) return;
    t = Timer(Duration(seconds: i == 0 ? 2 : sec), () {
      if (!mounted) return;
      set(() => i < on.length ? i++ : playing = false);
    });
  }

  void set(VoidCallback f) {
    setState(f);
    arm();
  }

  Future<void> save() async {
    set(() => playing = false);
    final pr = ValueNotifier(0.0);
    final done = await busy(context, 'Đang tạo video, giữ app mở nhé', () async {
      final out = p.join((await getTemporaryDirectory()).path, 'video.mp4'), name = 'MyMy-${DateTime.now().millisecondsSinceEpoch}.mp4';
      await Native.video(
        out: out,
        title: widget.title,
        subtitle: widget.subtitle,
        seconds: sec,
        slides: [for (final s in on) {'path': s.path, 'caption': cap ? s.caption : ''}],
        onProgress: (v) => pr.value = v,
      );
      final ok = await Native.saveVideo(out, name) || await Native.saveAs(out, name, 'video/mp4');
      await File(out).delete();
      return ok;
    }, progress: pr);
    pr.dispose();
    if (done == true && mounted) toast(context, 'Đã lưu video vào thư viện của máy');
  }

  Widget stage() {
    if (i == 0) {
      return ColoredBox(
        key: const ValueKey(0),
        color: brown,
        child: SizedBox.expand(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text(widget.title, textAlign: TextAlign.center, style: head.copyWith(color: Colors.white, fontSize: 36)),
              const SizedBox(height: 8),
              Text(widget.subtitle, style: const TextStyle(color: Colors.white, fontSize: 18)),
            ],
          ),
        ),
      );
    }
    final s = on[i - 1];
    Widget img(BoxFit fit, int w) => Image.file(File(s.path), fit: fit, cacheWidth: w, gaplessPlayback: true, errorBuilder: (_, _, _) => const SizedBox());
    final still = MediaQuery.disableAnimationsOf(context);
    return Stack(
      key: ValueKey(s.path),
      fit: StackFit.expand,
      children: [
        ImageFiltered(imageFilter: ui.ImageFilter.blur(sigmaX: 18, sigmaY: 18, tileMode: TileMode.clamp), child: img(BoxFit.cover, 60)),
        const ColoredBox(color: Color(0x6621130b)),
        TweenAnimationBuilder(
          tween: Tween(begin: 1.0, end: still ? 1.0 : 1.1),
          duration: Duration(seconds: sec + 1),
          builder: (_, v, c) => Transform.scale(scale: v, child: c),
          child: img(BoxFit.contain, 1200),
        ),
        if (cap)
          Align(
            alignment: Alignment.bottomCenter,
            child: Container(
              width: double.infinity,
              padding: const EdgeInsets.fromLTRB(20, 60, 20, 20),
              decoration: const BoxDecoration(gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Colors.transparent, Color(0xe621130b)])),
              child: Text(s.caption, style: head.copyWith(color: Colors.white, fontSize: 20)),
            ),
          ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: night,
    body: SafeArea(
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(12),
            child: Row(
              children: [
                for (var k = 0; k <= on.length; k++)
                  Expanded(
                    child: Container(height: 4, margin: const EdgeInsets.symmetric(horizontal: 1), color: k <= i ? Colors.white : Colors.white30),
                  ),
              ],
            ),
          ),
          Expanded(
            child: ClipRect(child: AnimatedSwitcher(duration: const Duration(milliseconds: 500), child: stage())),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(8, 6, 8, 0),
            child: Row(
              children: [
                IconButton(
                  color: Colors.white,
                  iconSize: 32,
                  tooltip: playing ? 'Tạm dừng' : 'Phát',
                  icon: Icon(playing ? Icons.pause : Icons.play_arrow),
                  onPressed: () => set(() {
                    if (!playing && i >= on.length) i = 0;
                    playing = !playing;
                  }),
                ),
                Expanded(
                  child: Wrap(
                    children: [
                      TextButton(
                        onPressed: () => set(() => sec = {2: 3, 3: 5, 5: 2}[sec]!),
                        child: Text('$sec giây mỗi ảnh', style: const TextStyle(color: sand)),
                      ),
                      TextButton(
                        onPressed: () => set(() => cap = !cap),
                        child: Text(cap ? 'Có chữ' : 'Không chữ', style: const TextStyle(color: sand)),
                      ),
                    ],
                  ),
                ),
                IconButton(color: Colors.white, tooltip: 'Đóng', icon: const Icon(Icons.close), onPressed: () => Navigator.pop(context)),
              ],
            ),
          ),
          SizedBox(
            height: 60,
            child: ListView.builder(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 12),
              itemCount: use.length,
              itemBuilder: (_, k) => Semantics(
                button: true,
                selected: use[k],
                label: 'Ảnh ${k + 1}',
                child: GestureDetector(
                  onTap: () {
                    if (use[k] && on.length == 1) return toast(context, 'Cần giữ ít nhất 1 ảnh');
                    set(() {
                      use[k] = !use[k];
                      i = 0;
                    });
                  },
                  child: Opacity(
                    opacity: use[k] ? 1 : .3,
                    child: Padding(
                      padding: const EdgeInsets.only(right: 6),
                      child: Rounded(radius: 10, child: Image.file(File(widget.slides[k].path), width: 60, height: 60, fit: BoxFit.cover, cacheWidth: 160, errorBuilder: (_, _, _) => const SizedBox(width: 60))),
                    ),
                  ),
                ),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(12),
            child: SizedBox(
              width: double.infinity,
              child: FilledButton(style: FilledButton.styleFrom(backgroundColor: sand, foregroundColor: deep), onPressed: save, child: const Text('Lưu video vào máy')),
            ),
          ),
        ],
      ),
    ),
  );
}
