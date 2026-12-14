import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shifts_app/models/manual_alarm.dart';
import 'package:shifts_app/models/shift.dart';
import 'package:shifts_app/models/weekly_schedule_item.dart';
import 'package:shifts_app/services/storage_service.dart';

void main() {
  test('clearing imported shifts preserves manual alarms', () async {
    SharedPreferences.setMockInitialValues({});
    final storage = StorageService();
    final alarm = ManualAlarm(
      id: 'keep-this-alarm',
      label: 'Keep this alarm',
      time: const TimeOfDay(hour: 7, minute: 30),
      weekdays: {1},
    );

    await storage.saveShifts([
      Shift(date: DateTime(2026, 8, 1), type: ShiftType.earlyShift),
    ]);
    await storage.saveManualAlarms([alarm]);
    await storage.clearShifts();

    expect(await storage.loadShifts(), isEmpty);
    expect((await storage.loadManualAlarms()).single.id, alarm.id);
  });

  test('weekly schedule persists independently of dated day tasks', () async {
    SharedPreferences.setMockInitialValues({});
    final storage = StorageService();
    const item = WeeklyScheduleItem(
      id: 'weekly-0',
      weekday: DateTime.monday,
      startTime: TimeOfDay(hour: 6, minute: 20),
      endTime: TimeOfDay(hour: 6, minute: 50),
      category: 'Routine',
      activity: 'Morning preparation',
    );

    await storage.saveWeeklySchedule([item]);

    final saved = await storage.loadWeeklySchedule();
    expect(saved, hasLength(1));
    expect(saved.single.weekday, DateTime.monday);
    expect(saved.single.startTime, const TimeOfDay(hour: 6, minute: 20));
    expect(saved.single.activity, item.activity);
    expect(await storage.loadDayTasks(), isEmpty);
  });
}
