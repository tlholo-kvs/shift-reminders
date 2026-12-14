import 'package:flutter_test/flutter_test.dart';
import 'package:shifts_app/services/weekly_schedule_parser.dart';

void main() {
  test('parses recurring activities from comma-delimited CSV', () {
    final items = WeeklyScheduleParser.parseCsv(
      'Day,Start Time,End Time,Category,Activity,Instructions / Notes\n'
      'Monday,06:20,06:50,Morning Routine,Wake Up & Prep,"Review, then plan"',
    );

    expect(items, hasLength(1));
    expect(items.single.weekday, DateTime.monday);
    expect(items.single.startTime.hour, 6);
    expect(items.single.startTime.minute, 20);
    expect(items.single.endTime.hour, 6);
    expect(items.single.endTime.minute, 50);
    expect(items.single.instructions, 'Review, then plan');
  });

  test('accepts weekday and event columns in a different order', () {
    final items = WeeklyScheduleParser.parseCsv(
      'Activity,Weekday,End,Start,Category\n'
      'Study session,Tuesday,18:45,17:15,Studies',
    );

    expect(items, hasLength(1));
    expect(items.single.weekday, DateTime.tuesday);
    expect(items.single.startTime.hour, 17);
    expect(items.single.startTime.minute, 15);
  });
}
