import 'package:flutter/material.dart';

class WeeklyScheduleItem {
  final String id;
  final int weekday;
  final TimeOfDay startTime;
  final TimeOfDay endTime;
  final String category;
  final String activity;
  final String instructions;

  const WeeklyScheduleItem({
    required this.id,
    required this.weekday,
    required this.startTime,
    required this.endTime,
    required this.category,
    required this.activity,
    this.instructions = '',
  });

  Map<String, dynamic> toJson() => {
    'id': id,
    'weekday': weekday,
    'startHour': startTime.hour,
    'startMinute': startTime.minute,
    'endHour': endTime.hour,
    'endMinute': endTime.minute,
    'category': category,
    'activity': activity,
    'instructions': instructions,
  };

  factory WeeklyScheduleItem.fromJson(Map<String, dynamic> json) =>
      WeeklyScheduleItem(
        id: json['id'] as String,
        weekday: json['weekday'] as int,
        startTime: TimeOfDay(
          hour: json['startHour'] as int,
          minute: json['startMinute'] as int,
        ),
        endTime: TimeOfDay(
          hour: json['endHour'] as int,
          minute: json['endMinute'] as int,
        ),
        category: json['category'] as String,
        activity: json['activity'] as String,
        instructions: json['instructions'] as String? ?? '',
      );
}
