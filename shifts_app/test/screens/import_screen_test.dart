import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shifts_app/screens/import_screen.dart';
import 'package:shifts_app/services/alarm_service.dart';
import 'package:shifts_app/services/storage_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets('clearing saved Excel data requires confirmation', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    await tester.pumpWidget(
      MaterialApp(
        home: ImportScreen(
          storageService: StorageService(),
          alarmService: AlarmService(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final clearButton = find.text('Clear saved Excel information');
    await tester.ensureVisible(clearButton);
    await tester.pumpAndSettle();
    await tester.tap(clearButton);
    await tester.pumpAndSettle();

    expect(find.text('Delete saved Excel information?'), findsOneWidget);
    expect(find.text('Keep data'), findsOneWidget);
    expect(
      find.textContaining('Manual alarms, settings, and Day Calendar tasks'),
      findsOneWidget,
    );
  });
}
