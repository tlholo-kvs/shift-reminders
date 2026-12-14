import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shifts_app/services/alarm_service.dart';
import 'package:shifts_app/widgets/alarm_tone_picker.dart';

class _PreviewAlarmService extends AlarmService {
  final List<String> previewedToneIds = [];
  int stopCount = 0;

  @override
  bool get supportsTonePreview => true;

  @override
  Future<void> previewAlarmTone(String toneId) async {
    previewedToneIds.add(toneId);
  }

  @override
  Future<void> stopAlarmTonePreview() async {
    stopCount++;
  }
}

void main() {
  testWidgets('a tone can be previewed before it is selected', (tester) async {
    final alarmService = _PreviewAlarmService();
    String? selectedToneId;

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: AlarmTonePicker(
            title: 'Sound',
            toneId: 'mixkit_morning_clock_alarm_1003',
            alarmService: alarmService,
            onChanged: (toneId) => selectedToneId = toneId,
          ),
        ),
      ),
    );

    await tester.tap(find.text('Sound'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Preview Instrumental'));
    await tester.pumpAndSettle();

    expect(alarmService.previewedToneIds, ['instrumental']);
    expect(find.byTooltip('Stop preview'), findsOneWidget);

    await tester.tap(find.text('Alarm Song with Beat'));
    await tester.pumpAndSettle();

    expect(selectedToneId, 'alarm_song_with_beat');
    expect(alarmService.stopCount, 1);
  });
}
