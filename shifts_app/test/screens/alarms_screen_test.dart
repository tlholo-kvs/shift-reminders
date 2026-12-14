import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shifts_app/models/manual_alarm.dart';
import 'package:shifts_app/screens/alarms_screen.dart';
import 'package:shifts_app/services/alarm_service.dart';
import 'package:shifts_app/services/storage_service.dart';

void main() {
  testWidgets('alarms are shown on the dedicated screen', (tester) async {
    final alarm = ManualAlarm(
      id: 'morning-reminder',
      label: 'Morning appointment',
      time: const TimeOfDay(hour: 8, minute: 30),
      weekdays: {DateTime.now().weekday},
    );
    SharedPreferences.setMockInitialValues({
      'manualAlarms': jsonEncode([alarm.toJson()]),
    });

    await tester.pumpWidget(
      MaterialApp(
        home: AlarmsScreen(
          storageService: StorageService(),
          alarmService: AlarmService(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Your alarms'), findsOneWidget);
    expect(find.text('Wake alarms'), findsOneWidget);
    expect(find.text('Morning appointment'), findsOneWidget);
  });
}
