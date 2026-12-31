import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:photo_manager/photo_manager.dart';

import 'store.dart';
import 'theme.dart';

const _ask = PermissionRequestOption(androidPermission: AndroidPermission(type: RequestType.image, mediaLocation: false));

/// Truy cập thư viện ảnh của máy.
class Gallery {
  static Future<bool> allowed() async {
    try {
      return (await PhotoManager.getPermissionState(requestOption: _ask)).hasAccess;
    } catch (_) {
      return false;
    }
  }

  static Future<bool> request() async => (await PhotoManager.requestPermissionExtend(requestOption: _ask)).hasAccess;

  static Future<List<AssetEntity>> onDay(DateTime d, {int limit = 30}) async {
    final albums = await PhotoManager.getAssetPathList(
      onlyAll: true,
      type: RequestType.image,
      filterOption: FilterOptionGroup(
        createTimeCond: DateTimeCond(min: DateTime(d.year, d.month, d.day), max: DateTime(d.year, d.month, d.day + 1).subtract(const Duration(seconds: 1))),
        orders: const [OrderOption(type: OrderOptionType.createDate, asc: true)],
      ),
    );
    return albums.isEmpty ? [] : albums.first.getAssetListRange(start: 0, end: limit);
  }

  /// Chép ảnh máy vào app, bỏ qua ảnh không đọc được.
  static Future<List<String>> import(List<AssetEntity> assets) async {
    final out = <String>[];
    for (final a in assets) {
      final f = await a.originFile;
      if (f != null) out.add(await store.importPhoto(f.path));
    }
    return out;
  }
}

class PhoneThumb extends StatefulWidget {
  const PhoneThumb(this.asset, {super.key});
  final AssetEntity asset;
  @override
  State<PhoneThumb> createState() => _PhoneThumbState();
}

class _PhoneThumbState extends State<PhoneThumb> {
  late final Future<Uint8List?> data = widget.asset.thumbnailDataWithSize(const ThumbnailSize.square(300));
  @override
  Widget build(BuildContext context) => FutureBuilder(
    future: data,
    builder: (_, s) => s.data == null ? const ColoredBox(color: sand) : Image.memory(s.data!, fit: BoxFit.cover, gaplessPlayback: true),
  );
}

/// Hỏi lấy ảnh từ đâu rồi chép vào app.
Future<List<String>> pickPhotos(BuildContext c, {bool many = true}) async {
  final camera = await showModalBottomSheet<bool>(
    context: c,
    backgroundColor: cream,
    builder: (c) => SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const SizedBox(height: 12),
          ListTile(leading: const Icon(Icons.photo_library_outlined), title: const Text('Chọn từ thư viện ảnh'), onTap: () => Navigator.pop(c, false)),
          ListTile(leading: const Icon(Icons.photo_camera_outlined), title: const Text('Chụp ảnh mới'), onTap: () => Navigator.pop(c, true)),
          const SizedBox(height: 12),
        ],
      ),
    ),
  );
  if (camera == null) return [];
  try {
    final k = ImagePicker();
    final List<XFile> xs;
    if (camera || !many) {
      final x = await k.pickImage(source: camera ? ImageSource.camera : ImageSource.gallery);
      xs = [?x];
    } else {
      xs = await k.pickMultiImage();
    }
    return [for (final x in xs) await store.importPhoto(x.path)];
  } catch (e) {
    if (c.mounted) toast(c, 'Chưa lấy được ảnh: $e');
    return [];
  }
}
