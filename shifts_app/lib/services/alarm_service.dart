import 'dart:io';
import 'dart:convert';
import 'package:android_intent_plus/android_intent.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:timezone/timezone.dart' as tz;
import '../models/shift.dart';
import '../models/shift_rule.dart';
import '../models/manual_alarm.dart';
import '../models/weekly_schedule_item.dart';

class AlarmService {
  final FlutterLocalNotificationsPlugin _plugin =
      FlutterLocalNotificationsPlugin();
  static const MethodChannel _timezoneChannel = MethodChannel(
    'com.example.shifts_app/timezone',
  );
  static const MethodChannel _alarmChannel = MethodChannel(
    'com.example.shifts_app/timezone',
  );

  Future<void> scheduleMockAlarm({
    int delaySeconds = 10,
    String toneId = 'mixkit_morning_clock_alarm_1003',
  }) async {
    if (!Platform.isAndroid) {
      debugPrint(
        '[ALARM DEBUG] Mock alarms are currently implemented on Android',
      );
      return;
    }
    debugPrint(
      '[ALARM DEBUG] Scheduling mock alarm in ${delaySeconds}s '
      '(tone=$toneId)',
    );
    try {
      await _alarmChannel.invokeMethod<void>('scheduleMockAlarm', {
        'delaySeconds': delaySeconds,
        'toneId': toneId,
        'label': 'Mock Alarm',
      });
    } on MissingPluginException {
      throw StateError(
        'The installed app package has no mock-alarm native bridge. Reinstall the latest APK.',
      );
    }
  }

  Future<void> showTestTaskNotification() async {
    await _ensureNotificationPermission();

    await _plugin.show(
      900000,
      'Task reminder test',
      'Time to start your test task.',
      _taskNotificationDetails(),
    );
  }

  Future<void> replaceWeeklyTaskNotifications(
    List<WeeklyScheduleItem> previousItems,
    List<WeeklyScheduleItem> newItems,
  ) async {
    await _ensureNotificationPermission();
    final newIds = newItems.map(_weeklyTaskNotificationId).toSet();

    try {
      for (final item in newItems) {
        await _scheduleWeeklyTaskNotification(item);
      }
    } catch (error) {
      for (final item in newItems) {
        await _plugin.cancel(_weeklyTaskNotificationId(item));
      }
      for (final item in previousItems) {
        await _scheduleWeeklyTaskNotification(item);
      }
      rethrow;
    }

    for (final item in previousItems) {
      final id = _weeklyTaskNotificationId(item);
      if (!newIds.contains(id)) await _plugin.cancel(id);
    }
  }

  Future<void> _ensureNotificationPermission() async {
    if (!Platform.isAndroid && !Platform.isIOS) return;
    final permission = await Permission.notification.request();
    if (!permission.isGranted) {
      throw StateError('Notification permission was not granted.');
    }
  }

  Future<void> _scheduleWeeklyTaskNotification(WeeklyScheduleItem item) async {
    final scheduledDate = _nextWeeklyOccurrence(item);
    await _plugin.zonedSchedule(
      _weeklyTaskNotificationId(item),
      item.activity,
      item.instructions.isEmpty
          ? 'Your ${item.category} task is starting now.'
          : item.instructions,
      scheduledDate,
      _taskNotificationDetails(),
      androidScheduleMode: AndroidScheduleMode.exactAllowWhileIdle,
      uiLocalNotificationDateInterpretation:
          UILocalNotificationDateInterpretation.absoluteTime,
      matchDateTimeComponents: DateTimeComponents.dayOfWeekAndTime,
    );
  }

  tz.TZDateTime _nextWeeklyOccurrence(WeeklyScheduleItem item) {
    final now = tz.TZDateTime.now(tz.local);
    for (var daysAhead = 0; daysAhead <= 7; daysAhead++) {
      final candidate = tz.TZDateTime(
        tz.local,
        now.year,
        now.month,
        now.day + daysAhead,
        item.startTime.hour,
        item.startTime.minute,
      );
      if (candidate.weekday == item.weekday && candidate.isAfter(now)) {
        return candidate;
      }
    }
    throw StateError('Could not find the next weekly task reminder time.');
  }

  int _weeklyTaskNotificationId(WeeklyScheduleItem item) {
    var hash = 0x811c9dc5;
    for (final codeUnit in item.id.codeUnits) {
      hash = ((hash ^ codeUnit) * 0x01000193) & 0x7fffffff;
    }
    return 1000000000 + hash % 1000000000;
  }

  NotificationDetails _taskNotificationDetails() {
    return const NotificationDetails(
      android: AndroidNotificationDetails(
        'task_reminders',
        'Task Reminders',
        channelDescription: 'Notifications when scheduled tasks begin',
        importance: Importance.defaultImportance,
        priority: Priority.defaultPriority,
        category: AndroidNotificationCategory.reminder,
        sound: RawResourceAndroidNotificationSound('task_notification'),
      ),
      iOS: DarwinNotificationDetails(
        presentAlert: true,
        presentBadge: false,
        presentSound: true,
        sound: 'task_notification.wav',
      ),
    );
  }

  bool get supportsTonePreview => Platform.isAndroid;

  Future<void> previewAlarmTone(String toneId) async {
    if (!supportsTonePreview) {
      throw UnsupportedError('Alarm tone previews are currently Android-only.');
    }
    await _alarmChannel.invokeMethod<void>('previewAlarmTone', {
      'toneId': toneId,
    });
  }

  Future<void> stopAlarmTonePreview() async {
    if (!supportsTonePreview) return;
    await _alarmChannel.invokeMethod<void>('stopAlarmTonePreview');
  }

  Future<Map<String, dynamic>> getAlarmDebugInfo() async {
    if (!Platform.isAndroid) return const {};
    try {
      final result = await _alarmChannel.invokeMethod<Map<Object?, Object?>>(
        'getAlarmDebugInfo',
      );
      if (result == null) return const {};
      return result.map((key, value) => MapEntry(key.toString(), value));
    } on MissingPluginException {
      debugPrint(
        '[ALARM DEBUG] Native debug channel is unavailable; reinstall the latest APK',
      );
      return const {'lastAlarm': 'Native bridge not installed'};
    } on PlatformException catch (error) {
      debugPrint('[ALARM DEBUG] Could not read native status: $error');
      return const {'lastAlarm': 'Unable to read native status'};
    }
  }

  Future<bool> canDrawOverOtherApps() async {
    if (!Platform.isAndroid) return true;
    try {
      final value = await _alarmChannel.invokeMethod<bool>(
        'canDrawOverOtherApps',
      );
      return value ?? false;
    } on PlatformException {
      return false;
    } on MissingPluginException {
      return false;
    }
  }

  Future<void> openOverlayPermissionSettings() async {
    if (!Platform.isAndroid) return;
    await _alarmChannel.invokeMethod<void>('openOverlaySettings');
  }

  Future<void> _clearScheduledNotificationCache() async {
    if (!Platform.isAndroid) return;
    try {
      await _timezoneChannel.invokeMethod<void>('clearScheduledNotifications');
    } catch (_) {}
  }

  Future<void> init() async {
    const androidSettings = AndroidInitializationSettings(
      '@mipmap/ic_launcher',
    );
    const iosSettings = DarwinInitializationSettings(
      requestAlertPermission: false,
      requestBadgePermission: false,
      requestSoundPermission: false,
    );
    const settings = InitializationSettings(
      android: androidSettings,
      iOS: iosSettings,
    );
    await _plugin.initialize(settings);
    await _clearScheduledNotificationCache();
  }

  Future<void> scheduleAll(
    List<Shift> shifts,
    List<ShiftRule> rules,
    TimeOfDay nightBefore, {
    String toneId = 'mixkit_morning_clock_alarm_1003',
    List<Shift> previouslyScheduledShifts = const [],
  }) async {
    if (Platform.isAndroid) {
      final alarms = <Map<String, dynamic>>[];
      for (final shift in shifts) {
        if (shift.isPast || shift.type == ShiftType.off) continue;
        ShiftRule? rule;
        try {
          rule = rules.firstWhere((r) => r.type == shift.type);
        } catch (_) {
          continue;
        }
        final scheduledDate = tz.TZDateTime(
          tz.local,
          shift.date.year,
          shift.date.month,
          shift.date.day,
          rule.alarmTime.hour,
          rule.alarmTime.minute,
        );
        if (!scheduledDate.isAfter(tz.TZDateTime.now(tz.local))) continue;
        alarms.add({
          'millis': scheduledDate.millisecondsSinceEpoch,
          'label':
              '${rule.displayName} starts at ${_formatTime(rule.shiftStart)}',
          'toneId': toneId,
          'id': 'shift_${shift.date.millisecondsSinceEpoch}',
          'taskDate': shift.date.toIso8601String().substring(0, 10),
        });
      }
      await _alarmChannel.invokeMethod<void>('scheduleShiftAlarms', {
        'alarms': jsonEncode(alarms),
      });
    }
    await _clearScheduledNotificationCache();
    final shiftNotificationIds = <int>{};
    for (final shift in [...previouslyScheduledShifts, ...shifts]) {
      shiftNotificationIds.add(
        (shift.date.millisecondsSinceEpoch ~/ 60000) * 2,
      );
    }
    for (final baseId in shiftNotificationIds) {
      await _plugin.cancel(baseId);
      await _plugin.cancel(baseId + 1);
    }

    for (final shift in shifts) {
      if (shift.isPast || shift.type == ShiftType.off) continue;

      ShiftRule? rule;
      try {
        rule = rules.firstWhere((r) => r.type == shift.type);
      } catch (_) {
        continue;
      }

      final now = tz.TZDateTime.now(tz.local);

      // Night-before notification (both platforms)
      final nightBeforeDateTime = tz.TZDateTime(
        tz.local,
        shift.date.year,
        shift.date.month,
        shift.date.day - 1,
        nightBefore.hour,
        nightBefore.minute,
      );
      if (nightBeforeDateTime.isAfter(now)) {
        final nightBeforeId = (shift.date.millisecondsSinceEpoch ~/ 60000) * 2;
        await _plugin.zonedSchedule(
          nightBeforeId,
          'Shift Tomorrow',
          '${rule.displayName} tomorrow — alarm set for ${_formatTime(rule.alarmTime)}',
          nightBeforeDateTime,
          NotificationDetails(
            android: AndroidNotificationDetails(
              'shift_reminders_night',
              'Night Before Reminders',
              channelDescription: 'Notifications the night before a shift',
              importance: Importance.high,
              priority: Priority.high,
            ),
            iOS: const DarwinNotificationDetails(
              presentAlert: true,
              presentSound: true,
            ),
          ),
          androidScheduleMode: AndroidScheduleMode.exactAllowWhileIdle,
          uiLocalNotificationDateInterpretation:
              UILocalNotificationDateInterpretation.absoluteTime,
        );
      }

      // Wake alarm / notification
      final wakeDateTime = tz.TZDateTime(
        tz.local,
        shift.date.year,
        shift.date.month,
        shift.date.day,
        rule.alarmTime.hour,
        rule.alarmTime.minute,
      );
      if (wakeDateTime.isAfter(now)) {
        if (!Platform.isAndroid) {
          final wakeId = (shift.date.millisecondsSinceEpoch ~/ 60000) * 2 + 1;
          await _plugin.zonedSchedule(
            wakeId,
            'Time to get up!',
            '${rule.displayName} starts at ${_formatTime(rule.shiftStart)}',
            wakeDateTime,
            NotificationDetails(
              android: AndroidNotificationDetails(
                'shift_reminders_alarm',
                'Wake Alarms',
                channelDescription: 'Wake alarm notifications',
                importance: Importance.max,
                priority: Priority.max,
              ),
              iOS: const DarwinNotificationDetails(
                presentAlert: true,
                presentSound: true,
              ),
            ),
            androidScheduleMode: AndroidScheduleMode.exactAllowWhileIdle,
            uiLocalNotificationDateInterpretation:
                UILocalNotificationDateInterpretation.absoluteTime,
          );
        }
      }
    }
  }

  Future<int> countScheduled(List<Shift> shifts) async {
    return shifts.where((s) => !s.isPast && s.type != ShiftType.off).length;
  }

  Future<void> cancelShiftAlarms(List<Shift> shifts) async {
    if (Platform.isAndroid) {
      await _alarmChannel.invokeMethod<void>('scheduleShiftAlarms', {
        'alarms': jsonEncode(const <Map<String, dynamic>>[]),
      });
      return;
    }

    for (final shift in shifts) {
      final baseId = (shift.date.millisecondsSinceEpoch ~/ 60000) * 2;
      await _plugin.cancel(baseId);
      await _plugin.cancel(baseId + 1);
    }
  }

  Future<void> scheduleManualAlarms(List<ManualAlarm> alarms) async {
    if (Platform.isAndroid) {
      await _alarmChannel.invokeMethod<void>('scheduleManualAlarms', {
        'alarms': jsonEncode(alarms.map((alarm) => alarm.toJson()).toList()),
      });
      return;
    }
    if (!Platform.isAndroid) {
      for (var id = 80000; id < 90000; id++) {
        await _plugin.cancel(id);
      }
    }

    for (final alarm in alarms) {
      if (!alarm.enabled) continue;

      if (alarm.weekdays.isEmpty) {
        final date = alarm.scheduledDate;
        if (date == null) continue;
        final scheduledDate = tz.TZDateTime(
          tz.local,
          date.year,
          date.month,
          date.day,
          alarm.time.hour,
          alarm.time.minute,
        );
        if (!scheduledDate.isAfter(tz.TZDateTime.now(tz.local))) continue;
        final id = 80000 + (alarm.id.hashCode.abs() % 100) * 7;
        await _plugin.zonedSchedule(
          id,
          alarm.label.isEmpty ? 'Alarm' : alarm.label,
          'Scheduled once',
          scheduledDate,
          _manualAlarmDetails(alarm),
          androidScheduleMode: AndroidScheduleMode.exactAllowWhileIdle,
          uiLocalNotificationDateInterpretation:
              UILocalNotificationDateInterpretation.absoluteTime,
        );
        continue;
      }

      for (final weekday in alarm.weekdays) {
        if (Platform.isAndroid) {
          final intent = AndroidIntent(
            action: 'android.intent.action.SET_ALARM',
            arguments: <String, dynamic>{
              'android.intent.extra.alarm.HOUR': alarm.time.hour,
              'android.intent.extra.alarm.MINUTES': alarm.time.minute,
              'android.intent.extra.alarm.DAYS': <int>[
                weekday == 7 ? 1 : weekday + 1,
              ],
              'android.intent.extra.alarm.MESSAGE': alarm.label.isEmpty
                  ? 'Alarm'
                  : alarm.label,
              'android.intent.extra.alarm.SKIP_UI': true,
              'android.intent.extra.alarm.VIBRATE': true,
              'android.intent.extra.alarm.RINGTONE':
                  'android.resource://com.example.shifts_app/raw/${alarm.toneId}',
            },
          );
          await intent.launch();
          continue;
        }

        final scheduledDate = _nextWeekday(
          weekday,
          alarm.time.hour,
          alarm.time.minute,
        );
        final id = 80000 + (alarm.id.hashCode.abs() % 100) * 7 + weekday;

        await _plugin.zonedSchedule(
          id,
          alarm.label.isEmpty ? 'Alarm' : alarm.label,
          'Scheduled for ${_formatWeekday(weekday)}',
          scheduledDate,
          _manualAlarmDetails(alarm),
          androidScheduleMode: AndroidScheduleMode.exactAllowWhileIdle,
          uiLocalNotificationDateInterpretation:
              UILocalNotificationDateInterpretation.absoluteTime,
          matchDateTimeComponents: DateTimeComponents.dayOfWeekAndTime,
        );
      }
    }
  }

  NotificationDetails _manualAlarmDetails(ManualAlarm alarm) {
    return NotificationDetails(
      android: AndroidNotificationDetails(
        'manual_alarm_${alarm.toneId}',
        'Manual Alarms',
        channelDescription: 'User-created alarms',
        importance: Importance.max,
        priority: Priority.max,
        sound: RawResourceAndroidNotificationSound(alarm.toneId),
        enableVibration: true,
        fullScreenIntent: true,
        category: AndroidNotificationCategory.alarm,
      ),
      iOS: const DarwinNotificationDetails(
        presentAlert: true,
        presentSound: true,
      ),
    );
  }

  tz.TZDateTime _nextWeekday(int weekday, int hour, int minute) {
    final now = tz.TZDateTime.now(tz.local);
    var date = tz.TZDateTime(
      tz.local,
      now.year,
      now.month,
      now.day,
      hour,
      minute,
    );
    while (date.weekday != weekday || !date.isAfter(now)) {
      date = date.add(const Duration(days: 1));
    }
    return date;
  }

  String _formatWeekday(int weekday) {
    const names = [
      '',
      'Monday',
      'Tuesday',
      'Wednesday',
      'Thursday',
      'Friday',
      'Saturday',
      'Sunday',
    ];
    return names[weekday];
  }

  String _formatTime(TimeOfDay t) {
    return '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';
  }
}
