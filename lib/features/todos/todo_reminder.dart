import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:timezone/data/latest.dart' as tz_data;
import 'package:timezone/timezone.dart' as tz;

import 'todo_labels.dart';

/// 点通知后要打开的待办；首页监听它并弹出编辑层。
final todoOpenRequest = ValueNotifier<int?>(null);

/// 一条待办的最小提醒信息。
typedef TodoReminderEntry = ({int id, String title, DateTime dueDate});

abstract class TodoReminder {
  /// 立即提醒前会确保授予通知权限；被拒绝时静默跳过。
  Future<void> schedule(TodoReminderEntry entry);

  Future<void> cancel(int id);

  /// 重启后重排未来未完成的待办，不触发授权弹窗。
  Future<int> resync(Iterable<TodoReminderEntry> entries);
}

class LocalTodoReminder implements TodoReminder {
  static const _channelId = 'todo_reminders';
  static const _channelName = '待办提醒';

  final _plugin = FlutterLocalNotificationsPlugin();
  bool _initialized = false;
  bool _exact = false;

  AndroidFlutterLocalNotificationsPlugin? get _android =>
      _plugin.resolvePlatformSpecificImplementation<
        AndroidFlutterLocalNotificationsPlugin
      >();

  Future<void> _initialize() async {
    if (_initialized) return;
    try {
      tz_data.initializeTimeZones();
      final zone = await FlutterTimezone.getLocalTimezone();
      tz.setLocalLocation(tz.getLocation(zone.identifier));
      await _plugin.initialize(
        settings: const InitializationSettings(
          android: AndroidInitializationSettings('ic_stat_notify'),
        ),
        onDidReceiveNotificationResponse: (response) {
          final id = todoIdFromPayload(response.payload);
          if (id != null) todoOpenRequest.value = id;
        },
      );
      await _android?.createNotificationChannel(
        const AndroidNotificationChannel(
          _channelId,
          _channelName,
          description: '待办到点提醒',
          importance: Importance.high,
        ),
      );
      final launch = await _plugin.getNotificationAppLaunchDetails();
      if (launch?.didNotificationLaunchApp ?? false) {
        final id = todoIdFromPayload(
          launch?.notificationResponse?.payload,
        );
        if (id != null) todoOpenRequest.value = id;
      }
      _initialized = true;
    } catch (_) {
      // 通知不可用只影响提醒，记录照常保存。
    }
  }

  Future<bool> _ensurePermissions({required bool request}) async {
    final android = _android;
    if (android == null) return false;
    var enabled = await android.areNotificationsEnabled() ?? false;
    if (!enabled && request) {
      enabled = await android.requestNotificationsPermission() ?? false;
    }
    if (!enabled) return false;
    _exact = await android.canScheduleExactNotifications() ?? false;
    if (!_exact && request) {
      await android.requestExactAlarmsPermission();
      _exact = await android.canScheduleExactNotifications() ?? false;
    }
    return true;
  }

  @override
  Future<void> schedule(TodoReminderEntry entry) async {
    await _initialize();
    if (!_initialized) return;
    try {
      if (!await _ensurePermissions(request: true)) return;
      final when = tz.TZDateTime.from(entry.dueDate, tz.local);
      if (!when.isAfter(tz.TZDateTime.now(tz.local))) return;
      await _plugin.zonedSchedule(
        id: entry.id,
        title: '待办提醒',
        body: entry.title,
        payload: todoPayload(entry.id),
        scheduledDate: when,
        notificationDetails: const NotificationDetails(
          android: AndroidNotificationDetails(
            _channelId,
            _channelName,
            importance: Importance.high,
            priority: Priority.high,
          ),
        ),
        androidScheduleMode: _exact
            ? AndroidScheduleMode.exactAllowWhileIdle
            : AndroidScheduleMode.inexactAllowWhileIdle,
      );
    } catch (_) {
      // 调度失败不阻断保存。
    }
  }

  @override
  Future<void> cancel(int id) async {
    await _initialize();
    if (!_initialized) return;
    try {
      await _plugin.cancel(id: id);
    } catch (_) {
      // 忽略取消失败。
    }
  }

  @override
  Future<int> resync(Iterable<TodoReminderEntry> entries) async {
    await _initialize();
    if (!_initialized) return 0;
    try {
      if (!await _ensurePermissions(request: false)) return 0;
      final now = tz.TZDateTime.now(tz.local);
      var count = 0;
      for (final entry in entries) {
        final when = tz.TZDateTime.from(entry.dueDate, tz.local);
        if (!when.isAfter(now)) continue;
        await _plugin.zonedSchedule(
          id: entry.id,
          title: '待办提醒',
          body: entry.title,
          payload: todoPayload(entry.id),
          scheduledDate: when,
          notificationDetails: const NotificationDetails(
            android: AndroidNotificationDetails(
              _channelId,
              _channelName,
              importance: Importance.high,
              priority: Priority.high,
            ),
          ),
          androidScheduleMode: _exact
              ? AndroidScheduleMode.exactAllowWhileIdle
              : AndroidScheduleMode.inexactAllowWhileIdle,
        );
        count++;
      }
      return count;
    } catch (_) {
      return 0;
    }
  }
}
