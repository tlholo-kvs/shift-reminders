import 'package:csv/csv.dart';
import 'package:intl/intl.dart';
import '../models/shift.dart';

class CsvParser {
  static List<Shift> parseCsv(String csvContent) {
    return parseRows(parseDelimitedRows(csvContent));
  }

  static List<List<dynamic>> parseDelimitedRows(String csvContent) {
    final content = csvContent
        .replaceFirst('\uFEFF', '')
        .replaceAll('\r\n', '\n')
        .replaceAll('\r', '\n')
        .replaceAll('\n', '\r\n');
    List<List<dynamic>>? bestRows;
    var bestScore = -1;

    for (final delimiter in [',', ';', '\t']) {
      final rows = CsvToListConverter(
        fieldDelimiter: delimiter,
      ).convert(content);
      final score = rows.fold<int>(
        0,
        (total, row) =>
            total +
            row.where((cell) => cell.toString().trim().isNotEmpty).length,
      );
      if (score > bestScore) {
        bestRows = rows;
        bestScore = score;
      }
    }

    return bestRows ?? const [];
  }

  static List<Shift> parseRows(List<List<dynamic>> rows) {
    final shifts = <Shift>[];

    final header = _findHeader(rows);
    if (header != null) {
      for (final row in rows.skip(header.rowIndex + 1)) {
        if (header.dateIndex >= row.length || header.shiftIndex >= row.length) {
          continue;
        }
        final shift = _shiftFromCells(
          row[header.dateIndex],
          row[header.shiftIndex],
        );
        if (shift != null) shifts.add(shift);
      }
      return shifts;
    }

    for (final row in rows) {
      DateTime? date;
      ShiftType? type;
      for (final cell in row) {
        date ??= _parseDate(cell);
        type ??= _parseShiftType(cell);
      }
      if (date != null && type != null) {
        shifts.add(Shift(date: date, type: type));
      }
    }
    return shifts;
  }

  static _ShiftHeader? _findHeader(List<List<dynamic>> rows) {
    for (
      var rowIndex = 0;
      rowIndex < rows.length && rowIndex < 10;
      rowIndex++
    ) {
      final row = rows[rowIndex];
      int? dateIndex;
      int? shiftIndex;
      for (var column = 0; column < row.length; column++) {
        final header = row[column].toString().toLowerCase().replaceAll(
          RegExp(r'[^a-z]'),
          '',
        );
        if (const {
          'date',
          'shiftdate',
          'workdate',
          'scheduleddate',
        }.contains(header)) {
          dateIndex = column;
        }
        if (const {
          'shift',
          'shifttype',
          'workshift',
          'type',
        }.contains(header)) {
          shiftIndex = column;
        }
      }
      if (dateIndex != null && shiftIndex != null && dateIndex != shiftIndex) {
        return _ShiftHeader(rowIndex, dateIndex, shiftIndex);
      }
    }
    return null;
  }

  static Shift? _shiftFromCells(Object? dateValue, Object? shiftValue) {
    final date = _parseDate(dateValue);
    final type = _parseShiftType(shiftValue);
    if (date == null || type == null) return null;
    return Shift(date: date, type: type);
  }

  static DateTime? _parseDate(Object? value) {
    if (value is DateTime) return value;
    if (value == null) return null;
    final text = value.toString().trim();
    if (text.isEmpty) return null;

    for (final pattern in const [
      'dd-MMM-yy',
      'dd-MMM-yyyy',
      'yyyy-MM-dd',
      'dd/MM/yyyy',
      'd/M/yyyy',
      'MM/dd/yyyy',
      'M/d/yyyy',
    ]) {
      final date = DateFormat(pattern).tryParseStrict(text);
      if (date != null) return date;
    }
    return DateTime.tryParse(text);
  }

  static ShiftType? _parseShiftType(Object? value) {
    if (value == null) return null;
    try {
      return ShiftType.fromString(value.toString().trim());
    } on ArgumentError {
      return null;
    }
  }
}

class _ShiftHeader {
  final int rowIndex;
  final int dateIndex;
  final int shiftIndex;

  const _ShiftHeader(this.rowIndex, this.dateIndex, this.shiftIndex);
}
