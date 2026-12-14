import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shifts_app/models/manual_alarm.dart';
import 'package:shifts_app/models/shift.dart';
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
}
