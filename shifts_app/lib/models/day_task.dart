import 'package:flutter/material.dart';

class DayTask {
  final String id;
  final DateTime date;
  final TimeOfDay startTime;
  final TimeOfDay endTime;
  final String category;
  final String activity;
  final String instructions;
  final bool isCompleted;

  const DayTask({
    required this.id,
    required this.date,
    required this.startTime,
    required this.endTime,
    required this.category,
    required this.activity,
    this.instructions = '',
    this.isCompleted = false,
  });

  DayTask copyWith({
    DateTime? date,
    TimeOfDay? startTime,
    TimeOfDay? endTime,
    String? category,
    String? activity,
    String? instructions,
    bool? isCompleted,
  }) {
    return DayTask(
      id: id,
      date: date ?? this.date,
      startTime: startTime ?? this.startTime,
      endTime: endTime ?? this.endTime,
      category: category ?? this.category,
      activity: activity ?? this.activity,
      instructions: instructions ?? this.instructions,
      isCompleted: isCompleted ?? this.isCompleted,
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'date': DateTime(date.year, date.month, date.day).toIso8601String(),
    'startHour': startTime.hour,
    'startMinute': startTime.minute,
    'endHour': endTime.hour,
    'endMinute': endTime.minute,
    'category': category,
    'activity': activity,
    'instructions': instructions,
    'isCompleted': isCompleted,
  };

  factory DayTask.fromJson(Map<String, dynamic> json) {
    final date = DateTime.parse(json['date'] as String);
    return DayTask(
      id: json['id'] as String,
      date: DateTime(date.year, date.month, date.day),
      startTime: TimeOfDay(
        hour: json['startHour'] as int,
        minute: json['startMinute'] as int,
      ),
      endTime: TimeOfDay(
        hour: json['endHour'] as int,
        minute: json['endMinute'] as int,
      ),
      category: json['category'] as String? ?? 'Personal',
      activity: json['activity'] as String? ?? 'Task',
      instructions: json['instructions'] as String? ?? '',
      isCompleted: json['isCompleted'] as bool? ?? false,
    );
  }
}
