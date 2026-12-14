import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shifts_app/models/day_task.dart';
import 'package:shifts_app/models/manual_alarm.dart';
import 'package:shifts_app/models/shift.dart';
import 'package:shifts_app/models/weekly_schedule_item.dart';
import 'package:shifts_app/app.dart';
import 'package:shifts_app/screens/day_calendar_screen.dart';
import 'package:shifts_app/services/alarm_service.dart';
import 'package:shifts_app/services/storage_service.dart';

void main() {
  testWidgets('dashboard Day View navigation opens the calendar page', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({'onboarded': true});

    await tester.pumpWidget(
      ShiftRemindersApp(
        storageService: StorageService(),
        alarmService: AlarmService(),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Day View'));
    await tester.pumpAndSettle();

    expect(find.text('Day Calendar'), findsOneWidget);
  });

  testWidgets('day calendar shows saved tasks for the selected date', (
    tester,
  ) async {
    final today = DateTime.now();
    final task = DayTask(
      id: 'morning-prep',
      date: DateTime(today.year, today.month, today.day),
      startTime: const TimeOfDay(hour: 6, minute: 20),
      endTime: const TimeOfDay(hour: 6, minute: 50),
      category: 'Routine',
      activity: 'Morning Prep',
    );
    SharedPreferences.setMockInitialValues({
      'dayTasks': jsonEncode([task.toJson()]),
    });

    await tester.pumpWidget(
      MaterialApp(
        home: DayCalendarScreen(
          storageService: StorageService(),
          alarmService: AlarmService(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Day Calendar'), findsOneWidget);
    expect(find.textContaining('Tap any hour to add'), findsOneWidget);
    expect(find.textContaining('Morning Prep'), findsOneWidget);
  });

  testWidgets('day calendar shows recurring weekly schedule entries', (
    tester,
  ) async {
    final today = DateTime.now();
    final schedule = WeeklyScheduleItem(
      id: 'weekly-today',
      weekday: today.weekday,
      startTime: const TimeOfDay(hour: 6, minute: 20),
      endTime: const TimeOfDay(hour: 6, minute: 50),
      category: 'Routine',
      activity: 'Recurring morning plan',
    );
    SharedPreferences.setMockInitialValues({
      'weeklySchedule': jsonEncode([schedule.toJson()]),
    });

    await tester.pumpWidget(
      MaterialApp(
        home: DayCalendarScreen(
          storageService: StorageService(),
          alarmService: AlarmService(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.textContaining('Recurring morning plan'), findsOneWidget);
    expect(find.textContaining('Weekly · Routine'), findsOneWidget);
  });

  testWidgets('day calendar shows manual and shift alarm times', (
    tester,
  ) async {
    final today = DateTime.now();
    final alarm = ManualAlarm(
      id: 'wake-up-call',
      label: 'Wake Up Call',
      time: const TimeOfDay(hour: 5, minute: 15),
      weekdays: {today.weekday},
    );
    final shift = Shift(
      date: DateTime(today.year, today.month, today.day),
      type: ShiftType.middleShift,
    );
    SharedPreferences.setMockInitialValues({
      'manualAlarms': jsonEncode([alarm.toJson()]),
      'shifts': jsonEncode([shift.toJson()]),
    });

    await tester.pumpWidget(
      MaterialApp(
        home: DayCalendarScreen(
          storageService: StorageService(),
          alarmService: AlarmService(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('05:15 · Wake Up Call'), findsOneWidget);
    expect(find.text('09:40 · Middle shift alarms'), findsOneWidget);
    expect(find.text('Task alarm · shift starts at 11:00'), findsOneWidget);
  });
}
