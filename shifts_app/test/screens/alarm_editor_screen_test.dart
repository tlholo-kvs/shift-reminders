import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shifts_app/screens/alarm_editor_screen.dart';
import 'package:shifts_app/services/alarm_service.dart';
import 'package:shifts_app/theme/app_theme.dart';
import 'package:shifts_app/widgets/alarm_tone_picker.dart';

void main() {
  testWidgets('new alarms use the configured default tone', (tester) async {
    tester.view.physicalSize = const Size(800, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: AlarmEditorScreen(
          defaultToneId: 'mixkit_alert_alarm_1005',
          alarmService: AlarmService(),
        ),
      ),
    );

    final toneSelector = tester.widget<AlarmTonePicker>(
      find.byType(AlarmTonePicker),
    );
    expect(toneSelector.toneId, 'mixkit_alert_alarm_1005');
  });

  testWidgets('new alarms default to once and can save without repeat days', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: AlarmEditorScreen(alarmService: AlarmService()),
      ),
    );

    expect(find.textContaining('Once ·'), findsOneWidget);
    final saveButton = tester.widget<FilledButton>(
      find.widgetWithText(FilledButton, 'Save alarm'),
    );
    expect(saveButton.onPressed, isNotNull);

    await tester.tap(find.text('M').first);
    await tester.pump();
    expect(find.text('Mon'), findsOneWidget);
    expect(find.textContaining('Once ·'), findsNothing);
  });
}
