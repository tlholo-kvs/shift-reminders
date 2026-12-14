import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shifts_app/models/manual_alarm.dart';
import 'package:shifts_app/screens/home_screen.dart';
import 'package:shifts_app/services/alarm_service.dart';
import 'package:shifts_app/services/storage_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets('dashboard timeline uses saved alarms for today', (tester) async {
    final today = DateTime.now();
    final alarm = ManualAlarm(
      id: 'morning-reminder',
      label: 'Morning appointment',
      time: const TimeOfDay(hour: 8, minute: 30),
      weekdays: {today.weekday},
    );
    SharedPreferences.setMockInitialValues({
      'manualAlarms': jsonEncode([alarm.toJson()]),
    });

    await tester.pumpWidget(
      MaterialApp(
        home: HomeScreen(
          storageService: StorageService(),
          alarmService: AlarmService(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Good Morning'), findsOneWidget);
    expect(find.text("TODAY'S SCHEDULE"), findsOneWidget);
    expect(find.text('Your alarms'), findsNothing);
    expect(find.text('08:30 AM · Morning appointment'), findsOneWidget);
    expect(find.text('Recurring'), findsOneWidget);
  });
}
