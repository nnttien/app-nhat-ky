import 'dart:async';

import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/timezone.dart' as tz;

import 'store.dart';

class Planned {
  const Planned(this.id, this.at, this.title, this.body, this.payload);
  final int id;
  final DateTime at;
  final String title, body, payload;
}

/// Tính các lời nhắc sắp tới. Tách riêng để kiểm thử được.
List<Planned> planReminders(Store s, DateTime now) {
  final t = s.conf('time', '20:00').split(':').map(int.parse).toList();
  final out = <Planned>[];
  final byDate = <String, List<Entry>>{};
  final written = <String>{};
  for (final e in s.live) {
    (byDate[e.day.substring(5)] ??= []).add(e);
    written.add(e.day);
  }
  var mem = 0;
  for (var i = 0; i <= 365; i++) {
    final at = DateTime(now.year, now.month, now.day + i, t[0], t[1]);
    if (!at.isAfter(now)) continue;
    final day = isoDay(at);
    final old = (byDate[day.substring(5)] ?? []).where((e) => e.day.compareTo(day) < 0).toList();
    if (s.flag('mem', true) && old.isNotEmpty && mem < 120) {
      mem++;
      final n = at.year - parseDay(old.first.day).year;
      final video = s.flag('vid', true) && old.expand((e) => e.photos).length >= 2;
      out.add(Planned(1000 + i, at, 'Ngày này $n năm trước', '${old.first.heading}. ${video ? 'Video kỉ niệm đã sẵn sàng, xem nhé.' : 'Mở ra xem lại nhé.'}', 'mem:$day'));
    }
    if (s.flag('daily', false) && i < 60 && !written.contains(day)) {
      out.add(Planned(5000 + i, at, 'Hôm nay của bạn thế nào?', 'Viết vài dòng vào MyMy nhé.', 'new:'));
    }
  }
  return out;
}

class Remind {
  static final _n = FlutterLocalNotificationsPlugin();
  static Timer? _wait;
  static Future<void> _queue = Future.value();
  static AndroidFlutterLocalNotificationsPlugin? get _android => _n.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();

  /// Trả về payload nếu app được mở từ thông báo.
  static Future<String?> init(void Function(String) onTap) async {
    await _n.initialize(
      settings: const InitializationSettings(android: AndroidInitializationSettings('ic_note')),
      onDidReceiveNotificationResponse: (r) => onTap(r.payload ?? ''),
    );
    final l = await _n.getNotificationAppLaunchDetails();
    return l?.didNotificationLaunchApp == true ? l!.notificationResponse?.payload : null;
  }

  static Future<bool> ask() async => await _android?.requestNotificationsPermission() ?? false;

  static const _details = NotificationDetails(
    android: AndroidNotificationDetails('nhac', 'Nhắc kỉ niệm', channelDescription: 'Ngày này năm trước và nhắc viết nhật ký', importance: Importance.high, priority: Priority.high, styleInformation: BigTextStyleInformation('')),
  );

  static void later() {
    _wait?.cancel();
    _wait = Timer(const Duration(seconds: 2), now);
  }

  static Future<void> now() {
    _wait?.cancel();
    return _queue = _queue.then((_) => _sync()).catchError((Object _) {});
  }

  /// Số lời nhắc đang được máy giữ, dùng khi kiểm thử.
  static Future<int> pending() async => (await _n.pendingNotificationRequests()).length;

  static Future<void> _sync() async {
    await _n.cancelAllPendingNotifications();
    for (final r in planReminders(store, DateTime.now())) {
      await _n.zonedSchedule(
        id: r.id,
        title: r.title,
        body: r.body,
        payload: r.payload,
        // Quy về UTC: thời điểm tuyệt đối, không cần tên múi giờ.
        scheduledDate: tz.TZDateTime.from(r.at, tz.UTC),
        notificationDetails: _details,
        androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
      );
    }
  }
}
