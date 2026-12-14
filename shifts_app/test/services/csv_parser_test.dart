import 'package:flutter_test/flutter_test.dart';
import 'package:shifts_app/models/shift.dart';
import 'package:shifts_app/services/csv_parser.dart';

void main() {
  test('parses semicolon-delimited dated shift rows', () {
    final shifts = CsvParser.parseCsv(
      'Tuesday;15-Dec-26;Middle Shift WFH\n'
      'Wednesday;16-Dec-26;Middle Shift',
    );

    expect(shifts, hasLength(2));
    expect(shifts.first.date, DateTime(2026, 12, 15));
    expect(shifts.first.type, ShiftType.middleShiftWFH);
    expect(shifts.last.type, ShiftType.middleShift);
  });

  test('uses date and shift headers instead of fixed column positions', () {
    final shifts = CsvParser.parseCsv(
      'Shift Type,Notes,Work Date\n'
      'Late Shift WFH,remote,2026-12-21',
    );

    expect(shifts, hasLength(1));
    expect(shifts.single.date, DateTime(2026, 12, 21));
    expect(shifts.single.type, ShiftType.lateShiftWFH);
  });

  test('does not interpret a weekly activity plan as shift alarms', () {
    final shifts = CsvParser.parseCsv(
      'Day,Start Time,End Time,Category,Activity,Instructions / Notes\n'
      'Monday,06:20,06:50,Morning Routine,Wake Up & Morning Prep,Prepare',
    );

    expect(shifts, isEmpty);
  });
}
