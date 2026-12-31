import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:sqflite/sqflite.dart';

const moods = ['Rất vui', 'Vui', 'Bình yên', 'Buồn', 'Mệt'];
const weekdays = ['Thứ hai', 'Thứ ba', 'Thứ tư', 'Thứ năm', 'Thứ sáu', 'Thứ bảy', 'Chủ nhật'];

final _rnd = Random.secure();
String newId() => DateTime.now().microsecondsSinceEpoch.toRadixString(36) + _rnd.nextInt(1 << 30).toRadixString(36);
String two(int n) => n.toString().padLeft(2, '0');
String isoDay(DateTime d) => '${d.year.toString().padLeft(4, '0')}-${two(d.month)}-${two(d.day)}';
DateTime parseDay(String s) {
  final a = s.split('-').map(int.parse).toList();
  return DateTime(a[0], a[1], a[2]);
}

String get today => isoDay(DateTime.now());
String vnDay(String s) {
  final d = parseDay(s);
  return '${d.day}/${d.month}/${d.year}';
}

/// Bỏ dấu tiếng Việt để gõ "da lat" vẫn tìm ra "Đà Lạt".
String plainText(String s) {
  const groups = {
    'a': 'àáạảãâầấậẩẫăằắặẳẵ',
    'e': 'èéẹẻẽêềếệểễ',
    'i': 'ìíịỉĩ',
    'o': 'òóọỏõôồốộổỗơờớợởỡ',
    'u': 'ùúụủũưừứựửữ',
    'y': 'ỳýỵỷỹ',
    'd': 'đ',
  };
  var r = s.toLowerCase();
  groups.forEach((k, v) => r = r.replaceAll(RegExp('[$v]'), k));
  return r.replaceAll(RegExp('[\u0300-\u036f]'), '');
}

/// Một khối trong bài: đoạn chữ (text) hoặc ảnh (photo + caption).
class Block {
  Block.text(this.text) : photo = null, caption = '';
  Block.photo(this.photo, [this.caption = '']) : text = '';
  String text;
  final String? photo;
  String caption;
  Map<String, Object?> toJson() => photo == null ? {'text': text} : {'photo': photo, 'caption': caption};
  static Block fromJson(Map m) => m['photo'] != null
      ? Block.photo(p.basename(m['photo'] as String), (m['caption'] ?? '') as String)
      : Block.text((m['text'] ?? '') as String);
}

class Sub {
  Sub({String? id, this.title = '', this.note = '', this.done, this.photo}) : id = id ?? newId();
  final String id;
  String title, note;

  /// null: không có ô tick.
  bool? done;
  String? photo;
  Map<String, Object?> toJson() => {'id': id, 'title': title, 'note': note, 'done': done, 'photo': photo};
  static Sub fromJson(Map m) => Sub(
    id: m['id'] as String?,
    title: (m['title'] ?? '') as String,
    note: (m['note'] ?? '') as String,
    done: m['done'] as bool?,
    photo: m['photo'] == null ? null : p.basename(m['photo'] as String),
  );
  Sub copy() => fromJson(toJson());
}

class Photo {
  const Photo(this.file, this.caption, this.entry);
  final String file, caption;
  final Entry entry;
}

class Entry {
  Entry({
    String? id,
    required this.day,
    this.title = '',
    this.mood,
    List<String>? tags,
    List<Block>? blocks,
    List<Sub>? subs,
    this.pos = 0,
    this.deletedAt,
    this.updatedAt = 0,
  }) : id = id ?? newId(),
       tags = tags ?? [],
       blocks = blocks ?? [],
       subs = subs ?? [];
  final String id;
  String day, title;
  int? mood;
  List<String> tags;
  List<Block> blocks;
  List<Sub> subs;
  int pos;
  int? deletedAt;
  int updatedAt;

  String get heading => title.trim().isEmpty ? 'Chưa có tiêu đề' : title.trim();
  String get body => blocks.where((b) => b.photo == null).map((b) => b.text).join('\n').trim();
  List<Photo> get photos {
    final seen = <String>{};
    return [
      for (final b in blocks)
        if (b.photo != null && seen.add(b.photo!)) Photo(b.photo!, b.caption, this),
      for (final s in subs)
        if (s.photo != null && seen.add(s.photo!)) Photo(s.photo!, s.title, this),
    ];
  }

  bool get isBlank => title.trim().isEmpty && body.isEmpty && photos.isEmpty && subs.isEmpty;
  String get searchText => plainText([title, body, ...tags, ...photos.map((e) => e.caption), for (final s in subs) '${s.title} ${s.note}'].join(' '));

  Map<String, Object?> toJson() => {
    'id': id,
    'day': day,
    'title': title,
    'mood': mood,
    'tags': tags,
    'blocks': [for (final b in blocks) b.toJson()],
    'subs': [for (final s in subs) s.toJson()],
    'pos': pos,
    'deletedAt': deletedAt,
    'updatedAt': updatedAt,
  };
  static Entry fromJson(Map m) {
    final day = m['day'] as String;
    if (!RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(day)) throw FormatException('Ngày sai: $day');
    final mood = m['mood'] as int?;
    return Entry(
      id: m['id'] as String,
      day: day,
      title: (m['title'] ?? '') as String,
      mood: mood != null && mood >= 0 && mood < moods.length ? mood : null,
      tags: [...(m['tags'] as List? ?? []).cast<String>()],
      blocks: [for (final b in m['blocks'] as List? ?? []) Block.fromJson(b as Map)],
      subs: [for (final s in m['subs'] as List? ?? []) Sub.fromJson(s as Map)],
      pos: (m['pos'] ?? 0) as int,
      deletedAt: m['deletedAt'] as int?,
      updatedAt: (m['updatedAt'] ?? 0) as int,
    );
  }
}

final store = Store();

class Store extends ChangeNotifier {
  final Map<String, Entry> _all = {};
  final Map<String, String> _kv = {};
  Database? _db;
  String photoDir = '';

  /// Gọi sau mỗi thay đổi để đặt lại lịch nhắc.
  VoidCallback? onChanged;

  Future<void> open() async {
    final docs = await getApplicationDocumentsDirectory();
    photoDir = p.join(docs.path, 'anh');
    await Directory(photoDir).create(recursive: true);
    _db = await openDatabase(
      p.join(docs.path, 'mymy.db'),
      version: 1,
      onCreate: (db, _) async {
        await db.execute('CREATE TABLE entry(id TEXT PRIMARY KEY, json TEXT NOT NULL)');
        await db.execute('CREATE TABLE kv(k TEXT PRIMARY KEY, v TEXT NOT NULL)');
      },
    );
    for (final r in await _db!.query('entry')) {
      final e = Entry.fromJson(jsonDecode(r['json'] as String) as Map);
      _all[e.id] = e;
    }
    for (final r in await _db!.query('kv')) {
      _kv[r['k'] as String] = r['v'] as String;
    }
    await _purge();
  }

  List<Entry> get live => _all.values.where((e) => e.deletedAt == null).toList()..sort(_order);
  List<Entry> get trash => _all.values.where((e) => e.deletedAt != null).toList()..sort((a, b) => b.deletedAt!.compareTo(a.deletedAt!));
  static int _order(Entry a, Entry b) {
    final d = b.day.compareTo(a.day);
    if (d != 0) return d;
    final q = a.pos.compareTo(b.pos);
    return q != 0 ? q : a.id.compareTo(b.id);
  }

  Entry? byId(String id) => _all[id];
  List<Entry> onDay(String day) => live.where((e) => e.day == day).toList();
  List<Entry> withTag(String t) => live.where((e) => e.tags.contains(t)).toList();
  List<String> get tags => {for (final e in live) ...e.tags}.toList()..sort((a, b) => plainText(a).compareTo(plainText(b)));

  /// Bài của cùng ngày, cùng tháng ở các năm trước [day].
  List<Entry> memories(String day) => live.where((e) => e.day.substring(5) == day.substring(5) && e.day.compareTo(day) < 0).toList();
  List<Entry> search(String q, String tag) {
    final words = plainText(q).split(RegExp(r'\s+')).where((w) => w.isNotEmpty);
    return live.where((e) => (tag.isEmpty || e.tags.contains(tag)) && words.every(e.searchText.contains)).toList();
  }

  int nextPos(String day) => onDay(day).fold(0, (m, e) => max(m, e.pos + 1));

  Future<void> save(Entry e, {bool touch = true}) => saveAll([e], touch: touch);
  Future<void> saveAll(List<Entry> es, {bool touch = true}) async {
    for (final e in es) {
      if (touch) e.updatedAt = DateTime.now().millisecondsSinceEpoch;
      _all[e.id] = e;
    }
    notifyListeners();
    onChanged?.call();
    final b = _db?.batch();
    for (final e in es) {
      b?.insert('entry', {'id': e.id, 'json': jsonEncode(e.toJson())}, conflictAlgorithm: ConflictAlgorithm.replace);
    }
    await b?.commit(noResult: true);
  }

  Future<void> moveToTrash(Entry e) {
    e.deletedAt = DateTime.now().millisecondsSinceEpoch;
    return save(e);
  }

  Future<void> restore(Entry e) {
    e.deletedAt = null;
    return save(e);
  }

  /// Xóa hẳn khỏi máy, kèm ảnh không còn bài nào dùng.
  Future<void> erase(Entry e) async {
    _all.remove(e.id);
    await _db?.delete('entry', where: 'id = ?', whereArgs: [e.id]);
    final used = {for (final x in _all.values) ...x.photos.map((f) => f.file)};
    for (final f in e.photos) {
      if (used.contains(f.file)) continue;
      try {
        await File(photoPath(f.file)).delete();
      } on FileSystemException catch (_) {}
    }
    notifyListeners();
    onChanged?.call();
  }

  Future<void> _purge() async {
    final limit = DateTime.now().subtract(const Duration(days: 30)).millisecondsSinceEpoch;
    for (final e in trash.where((e) => e.deletedAt! < limit).toList()) {
      await erase(e);
    }
  }

  Future<void> renameTag(String from, String to) {
    final es = _all.values.where((e) => e.tags.contains(from)).toList();
    for (final e in es) {
      e.tags = {for (final t in e.tags) t == from ? to : t}.toList();
    }
    return saveAll(es);
  }

  String photoPath(String f) => p.join(photoDir, f);

  /// Chép ảnh vào bộ nhớ riêng của app, trả về tên file.
  Future<String> importPhoto(String src) async {
    final ext = p.extension(src).toLowerCase();
    final name = newId() + (RegExp(r'^\.[a-z0-9]{2,5}$').hasMatch(ext) ? ext : '.jpg');
    await File(src).copy(photoPath(name));
    return name;
  }

  String conf(String k, String or) => _kv[k] ?? or;
  bool flag(String k, bool or) => _kv.containsKey(k) ? _kv[k] == '1' : or;
  Future<void> setConf(String k, String v) async {
    _kv[k] = v;
    notifyListeners();
    onChanged?.call();
    await _db?.insert('kv', {'k': k, 'v': v}, conflictAlgorithm: ConflictAlgorithm.replace);
  }
}
