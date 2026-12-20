import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/data/latest.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

/// Evening reminder when today's daily record is still missing.
///
/// A local notification cannot check conditions when it fires, so the next
/// [_days] reminders are cancelled and re-scheduled every time [refresh] runs
/// (app open / resume / return from an entry screen). If today's record is
/// done, today's reminder is skipped. If the app is never opened, reminders
/// stop after [_days] days instead of nagging forever.
class ReminderService {
  ReminderService._();
  static final ReminderService instance = ReminderService._();

  static const int _hour = 20; // 8:00 PM
  static const int _minute = 0;
  static const int _days = 7;
  static const int _baseId = 9100;

  final FlutterLocalNotificationsPlugin _plugin =
      FlutterLocalNotificationsPlugin();
  Future<void>? _initFuture;
  String? _lastKey;

  Future<void> init() => _initFuture ??= _doInit();

  Future<void> _doInit() async {
    tzdata.initializeTimeZones();
    tz.setLocalLocation(tz.getLocation('Asia/Dhaka'));
    await _plugin.initialize(const InitializationSettings(
      android: AndroidInitializationSettings('@mipmap/ic_launcher'),
    ));
    final android = _plugin.resolvePlatformSpecificImplementation<
        AndroidFlutterLocalNotificationsPlugin>();
    await android?.requestNotificationsPermission();
  }

  Future<void> refresh({required bool todayDone}) async {
    try {
      final n = DateTime.now();
      final key = '${n.year}-${n.month}-${n.day}-$todayDone';
      if (key == _lastKey) return; // nothing changed since last schedule
      await init();
      for (var i = 0; i < _days; i++) {
        await _plugin.cancel(_baseId + i);
      }
      const details = NotificationDetails(
        android: AndroidNotificationDetails(
          'daily_record_reminder',
          'Daily record reminder',
          channelDescription: 'Reminds you to enter the daily farm record',
          importance: Importance.high,
          priority: Priority.high,
        ),
      );
      final now = tz.TZDateTime.now(tz.local);
      for (var i = 0; i < _days; i++) {
        if (i == 0 && todayDone) continue;
        final at = tz.TZDateTime(
            tz.local, now.year, now.month, now.day + i, _hour, _minute);
        if (!at.isAfter(now)) continue;
        await _plugin.zonedSchedule(
          _baseId + i,
          'আজকের ডেইলি রেকর্ড বাকি',
          'Rately Farms: আজকের এন্ট্রি এখনো দেওয়া হয়নি।',
          at,
          details,
          androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
          uiLocalNotificationDateInterpretation:
              UILocalNotificationDateInterpretation.absoluteTime,
        );
      }
      _lastKey = key;
    } catch (_) {
      // Reminders are best-effort; never break the app.
    }
  }
}
