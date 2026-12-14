import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shifts_app/models/manual_alarm.dart';
import 'package:shifts_app/screens/home_screen.dart';
import 'package:shifts_app/services/alarm_service.dart';
import 'package:shifts_app/services/storage_service.dart';
import 'package:shifts_app/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets('a new dashboard entry shows a different quote', (tester) async {
    SharedPreferences.setMockInitialValues({'quoteIndex': 0});

    HomeScreen dashboard() => HomeScreen(
      key: UniqueKey(),
      storageService: StorageService(),
      alarmService: AlarmService(),
    );

    await tester.pumpWidget(MaterialApp(home: dashboard()));
    await tester.pumpAndSettle();
    final firstQuote = tester.widget<Text>(find.textContaining('“')).data;

    await tester.pumpWidget(MaterialApp(home: dashboard()));
    await tester.pumpAndSettle();
    final nextQuote = tester.widget<Text>(find.textContaining('“')).data;

    expect(nextQuote, isNot(firstQuote));
  });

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

    final greeting = switch (AppTheme.periodAt(today)) {
      AppDayPeriod.morning => 'Good Morning',
      AppDayPeriod.afternoon => 'Good Afternoon',
      AppDayPeriod.night => 'Good Evening',
    };
    expect(find.text(greeting), findsOneWidget);
    expect(find.text('CURRENT TIME'), findsOneWidget);
    expect(find.text("TODAY'S SCHEDULE"), findsOneWidget);
    expect(find.text('Your alarms'), findsNothing);
    final scheduleText = tester.widget<Text>(
      find.textContaining('Morning appointment').last,
    );
    expect(
      scheduleText.data,
      matches(RegExp(r'^\d{2}:\d{2} · Morning appointment$')),
    );
    expect(find.text('Recurring'), findsOneWidget);
  });
}
