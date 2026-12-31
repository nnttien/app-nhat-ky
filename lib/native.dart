import 'package:flutter/services.dart';

/// Cầu nối tới MainActivity.kt.
class Native {
  static const _c = MethodChannel('mymy');
  static void Function(double)? _progress;

  static void _listen() => _c.setMethodCallHandler((m) async {
    if (m.method == 'progress') _progress?.call((m.arguments as num).toDouble());
  });

  /// Mở hộp chọn nơi lưu (máy, Google Drive...). false nếu người dùng hủy.
  static Future<bool> saveAs(String path, String name, String mime) async => await _c.invokeMethod<bool>('saveAs', {'path': path, 'name': name, 'mime': mime}) ?? false;

  /// Lưu video vào thư viện. false nếu máy cũ hơn Android 10.
  static Future<bool> saveVideo(String path, String name) async => await _c.invokeMethod<bool>('saveVideo', {'path': path, 'name': name}) ?? false;

  /// Mỗi mục: {name, path} hoặc {name, text}.
  static Future<void> zip(String out, List<Map<String, String>> items) => _c.invokeMethod('zip', {'out': out, 'items': items});

  /// Chọn và giải nén bản sao lưu; trả về thư mục tạm, null nếu hủy.
  static Future<String?> openZip() => _c.invokeMethod<String>('openZip');

  static Future<Uint8List?> jpeg(String path, int max) => _c.invokeMethod<Uint8List>('jpeg', {'path': path, 'max': max});

  static Future<void> video({required String out, required String title, required String subtitle, required int seconds, required List<Map<String, String>> slides, required void Function(double) onProgress}) {
    _progress = onProgress;
    _listen();
    return _c.invokeMethod('video', {'out': out, 'title': title, 'subtitle': subtitle, 'seconds': seconds, 'slides': slides});
  }
}
