import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shifts_app/models/manual_alarm.dart';
import 'package:shifts_app/screens/home_screen.dart';
import 'package:shifts_app/services/alarm_service.dart';
import 'package:shifts_app/services/storage_service.dart';
import 'package:shifts_app/theme/app_theme.dart';
import 'package:shifts_app/widgets/morning_dashboard_components.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _TestNotificationAlarmService extends AlarmService {
  bool testTaskNotificationSent = false;

  @override
  Future<void> showTestTaskNotification() async {
    testTaskNotificationSent = true;
  }
}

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

  testWidgets('dashboard can trigger a task test notification', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final alarmService = _TestNotificationAlarmService();

    await tester.pumpWidget(
      MaterialApp(
        home: HomeScreen(
          storageService: StorageService(),
          alarmService: alarmService,
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Test Task Notification'));
    await tester.pumpAndSettle();

    expect(alarmService.testTaskNotificationSent, isTrue);
    expect(find.text('Task test notification sent'), findsOneWidget);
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
    final clockFinder = find.byWidgetPredicate((widget) {
      if (widget is! Text || widget.data == null) return false;
      return RegExp(r'^\d{2}:\d{2}$').hasMatch(widget.data!) &&
          widget.textAlign == TextAlign.center;
    });
    expect(clockFinder, findsOneWidget);
    final clock = tester.widget<Text>(clockFinder);
    expect(clock.style?.fontSize, 34);
    expect(clock.textAlign, TextAlign.center);
    expect(
      find.ancestor(of: clockFinder, matching: find.byType(GlassContainer)),
      findsNothing,
    );
    expect(find.text("TODAY'S SCHEDULE"), findsOneWidget);
    expect(find.text('Your alarms'), findsNothing);
    await tester.drag(find.byType(ListView), const Offset(0, -600));
    await tester.pumpAndSettle();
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
