import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import '../models/manual_alarm.dart';

class AssistantProposal {
  final String action;
  final String message;
  final String? alarmId;
  final String? label;
  final int? hour;
  final int? minute;
  final Set<int>? weekdays;
  final DateTime? scheduledDate;
  final bool? enabled;
  final String? toneId;

  const AssistantProposal({
    required this.action,
    required this.message,
    this.alarmId,
    this.label,
    this.hour,
    this.minute,
    this.weekdays,
    this.scheduledDate,
    this.enabled,
    this.toneId,
  });

  factory AssistantProposal.fromJson(Map<String, dynamic> json) {
    final weekdayValues = json['weekdays'];
    final dateValue = json['scheduledDate'];
    final parsedDate = dateValue is String ? DateTime.tryParse(dateValue) : null;
    if (dateValue != null && parsedDate == null) {
      throw const FormatException('Invalid scheduled date.');
    }
    if (weekdayValues != null && weekdayValues is! List) {
      throw const FormatException('Invalid repeat days.');
    }
    if (weekdayValues is List && weekdayValues.any((day) => day is! num)) {
      throw const FormatException('Invalid repeat days.');
    }
    return AssistantProposal(
      action: json['action'] as String,
      message: json['message'] as String,
      alarmId: json['alarmId'] as String?,
      label: json['label'] as String?,
      hour: json['hour'] as int?,
      minute: json['minute'] as int?,
      weekdays: weekdayValues is List
          ? weekdayValues.whereType<num>().map((day) => day.toInt()).toSet()
          : null,
      scheduledDate: parsedDate,
      enabled: json['enabled'] as bool?,
      toneId: json['toneId'] as String?,
    );
  }
}

class AssistantService {
  final http.Client _client;
  final String _baseUrl;

  AssistantService({
    http.Client? client,
    String? baseUrl,
  }) : _client = client ?? http.Client(),
       _baseUrl =
           baseUrl ??
           const String.fromEnvironment('ASSISTANT_API_BASE_URL');

  void dispose() => _client.close();

  Future<AssistantProposal> interpret({
    required String transcript,
    required List<ManualAlarm> alarms,
    String? clarificationContext,
  }) async {
    if (_baseUrl.trim().isEmpty) {
      throw const AssistantServiceException(
        'The assistant API URL is not configured for this app build.',
      );
    }

    final now = DateTime.now();
    final localDate =
        '${now.year.toString().padLeft(4, '0')}-'
        '${now.month.toString().padLeft(2, '0')}-'
        '${now.day.toString().padLeft(2, '0')}';
    final response = await _client
        .post(
          Uri.parse(
            '${_baseUrl.replaceFirst(RegExp(r'/+$'), '')}/assistant/commands',
          ),
          headers: const {'content-type': 'application/json'},
          body: jsonEncode({
            'transcript': transcript,
            'localDate': localDate,
            if (clarificationContext != null)
              'clarificationContext': clarificationContext,
            'alarms': alarms.map((alarm) => alarm.toJson()).toList(),
          }),
        )
        .timeout(const Duration(seconds: 25));

    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw AssistantServiceException(
        'The assistant request failed (${response.statusCode}). Please try again.',
      );
    }

    try {
      final decoded = jsonDecode(response.body);
      if (decoded is! Map<String, dynamic>) {
        throw const FormatException('Expected an assistant proposal object.');
      }
      return AssistantProposal.fromJson(decoded);
    } on FormatException catch (error) {
      debugPrint('Invalid assistant response: $error');
      throw const AssistantServiceException(
        'The assistant returned an invalid response. Please try again.',
      );
    } on TypeError catch (error) {
      debugPrint('Invalid assistant response fields: $error');
      throw const AssistantServiceException(
        'The assistant returned an invalid response. Please try again.',
      );
    }
  }
}

class AssistantServiceException implements Exception {
  final String message;

  const AssistantServiceException(this.message);

  @override
  String toString() => message;
}
