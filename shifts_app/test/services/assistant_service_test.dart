import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shifts_app/models/manual_alarm.dart';
import 'package:shifts_app/services/assistant_service.dart';

void main() {
  test('sends alarm context and parses an update proposal', () async {
    late Map<String, dynamic> requestBody;
    final service = AssistantService(
      baseUrl: 'https://assistant.example.test',
      client: MockClient((request) async {
        requestBody = jsonDecode(request.body) as Map<String, dynamic>;
        return http.Response(
          jsonEncode({
            'action': 'update',
            'message': 'Move the weekday alarm to 06:30?',
            'alarmId': 'weekday',
            'label': null,
            'hour': 6,
            'minute': 30,
            'weekdays': null,
            'scheduledDate': null,
            'enabled': null,
            'toneId': null,
          }),
          200,
        );
      }),
    );
    addTearDown(service.dispose);

    final proposal = await service.interpret(
      transcript: 'Move my weekday alarm to half past six',
      alarms: const [
        ManualAlarm(
          id: 'weekday',
          label: 'Weekday',
          time: TimeOfDay(hour: 6, minute: 0),
          weekdays: {1, 2, 3, 4, 5},
        ),
      ],
      clarificationContext: 'Assistant clarification: which weekday alarm?',
    );

    expect(proposal.action, 'update');
    expect(proposal.alarmId, 'weekday');
    expect(proposal.hour, 6);
    expect(proposal.minute, 30);
    expect(requestBody['transcript'], 'Move my weekday alarm to half past six');
    expect(
      requestBody['clarificationContext'],
      'Assistant clarification: which weekday alarm?',
    );
    expect((requestBody['alarms'] as List).single['id'], 'weekday');
  });

  test('rejects malformed assistant proposals', () async {
    final service = AssistantService(
      baseUrl: 'https://assistant.example.test',
      client: MockClient(
        (_) async => http.Response(
          jsonEncode({
            'action': 'create',
            'message': 'Create it',
            'scheduledDate': 'not-a-date',
          }),
          200,
        ),
      ),
    );
    addTearDown(service.dispose);

    await expectLater(
      service.interpret(transcript: 'Create an alarm', alarms: const []),
      throwsA(isA<AssistantServiceException>()),
    );
  });
}
