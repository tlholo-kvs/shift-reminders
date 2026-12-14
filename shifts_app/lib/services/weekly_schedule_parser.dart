import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../models/weekly_schedule_item.dart';
import 'csv_parser.dart';

class WeeklyScheduleParser {
  static const _weekdayNumbers = {
    'monday': DateTime.monday,
    'tuesday': DateTime.tuesday,
    'wednesday': DateTime.wednesday,
    'thursday': DateTime.thursday,
    'friday': DateTime.friday,
    'saturday': DateTime.saturday,
    'sunday': DateTime.sunday,
  };

  static List<WeeklyScheduleItem> parseCsv(String content) =>
      parseRows(CsvParser.parseDelimitedRows(content));

  static List<WeeklyScheduleItem> parseRows(List<List<dynamic>> rows) {
    final header = _findHeader(rows);
    if (header == null) return [];

    final items = <WeeklyScheduleItem>[];
    var rowNumber = 0;
    for (final row in rows.skip(header.rowIndex + 1)) {
      if ([
        header.weekday,
        header.startTime,
        header.endTime,
        header.category,
        header.activity,
      ].any((index) => index >= row.length)) {
        continue;
      }

      final weekday = _weekday(row[header.weekday]);
      final startTime = _time(row[header.startTime]);
      final endTime = _time(row[header.endTime]);
      final category = row[header.category].toString().trim();
      final activity = row[header.activity].toString().trim();
      if (weekday == null ||
          startTime == null ||
          endTime == null ||
          _minutes(endTime) <= _minutes(startTime) ||
          activity.isEmpty) {
        continue;
      }

      final instructions =
          header.instructions == null || header.instructions! >= row.length
          ? ''
          : row[header.instructions!].toString().trim();
      items.add(
        WeeklyScheduleItem(
          id: 'weekly-$rowNumber',
          weekday: weekday,
          startTime: startTime,
          endTime: endTime,
          category: category.isEmpty ? 'Routine' : category,
          activity: activity,
          instructions: instructions,
        ),
      );
      rowNumber++;
    }
    return items;
  }

  static _WeeklyScheduleHeader? _findHeader(List<List<dynamic>> rows) {
    for (
      var rowIndex = 0;
      rowIndex < rows.length && rowIndex < 10;
      rowIndex++
    ) {
      int? weekday;
      int? startTime;
      int? endTime;
      int? category;
      int? activity;
      int? instructions;

      for (var column = 0; column < rows[rowIndex].length; column++) {
        final value = rows[rowIndex][column]
            .toString()
            .toLowerCase()
            .replaceAll(RegExp(r'[^a-z]'), '');
        if (const {'day', 'weekday'}.contains(value)) weekday = column;
        if (const {'starttime', 'start'}.contains(value)) startTime = column;
        if (const {'endtime', 'end'}.contains(value)) endTime = column;
        if (value == 'category') category = column;
        if (const {'activity', 'task', 'event'}.contains(value)) {
          activity = column;
        }
        if (const {
          'instructions',
          'instructionsnotes',
          'instructionnotes',
          'notes',
          'description',
        }.contains(value)) {
          instructions = column;
        }
      }

      if (weekday != null &&
          startTime != null &&
          endTime != null &&
          category != null &&
          activity != null) {
        return _WeeklyScheduleHeader(
          rowIndex,
          weekday,
          startTime,
          endTime,
          category,
          activity,
          instructions,
        );
      }
    }
    return null;
  }

  static int? _weekday(Object? value) =>
      _weekdayNumbers[value?.toString().trim().toLowerCase()];

  static TimeOfDay? _time(Object? value) {
    if (value is TimeOfDay) return value;
    if (value is DateTime) {
      return TimeOfDay(hour: value.hour, minute: value.minute);
    }
    if (value is Duration) {
      return TimeOfDay(hour: value.inHours % 24, minute: value.inMinutes % 60);
    }
    if (value is num && value >= 0 && value < 1) {
      final minutes = (value * 24 * 60).round() % (24 * 60);
      return TimeOfDay(hour: minutes ~/ 60, minute: minutes % 60);
    }

    final text = value?.toString().trim() ?? '';
    for (final pattern in const ['HH:mm', 'H:mm', 'h:mm a', 'hh:mm a']) {
      final parsed = DateFormat(pattern).tryParseStrict(text);
      if (parsed != null) {
        return TimeOfDay(hour: parsed.hour, minute: parsed.minute);
      }
    }
    return null;
  }

  static int _minutes(TimeOfDay time) => time.hour * 60 + time.minute;
}

class _WeeklyScheduleHeader {
  final int rowIndex;
  final int weekday;
  final int startTime;
  final int endTime;
  final int category;
  final int activity;
  final int? instructions;

  const _WeeklyScheduleHeader(
    this.rowIndex,
    this.weekday,
    this.startTime,
    this.endTime,
    this.category,
    this.activity,
    this.instructions,
  );
}
