import 'dart:convert';

import 'package:excel_community/excel_community.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../models/weekly_schedule_item.dart';
import '../services/alarm_service.dart';
import '../services/storage_service.dart';
import '../services/weekly_schedule_parser.dart';
import '../widgets/morning_dashboard_components.dart';

class WeeklyScheduleImportScreen extends StatefulWidget {
  final StorageService storageService;
  final AlarmService alarmService;

  const WeeklyScheduleImportScreen({
    super.key,
    required this.storageService,
    required this.alarmService,
  });

  @override
  State<WeeklyScheduleImportScreen> createState() =>
      _WeeklyScheduleImportScreenState();
}

class _WeeklyScheduleImportScreenState
    extends State<WeeklyScheduleImportScreen> {
  List<WeeklyScheduleItem> _items = [];
  bool _hasSelectedFile = false;
  bool _loading = false;
  bool _saving = false;

  Future<void> _pickFile() async {
    try {
      final result = await FilePicker.platform.pickFiles(
        type: FileType.custom,
        allowedExtensions: ['csv', 'xls', 'xlsx'],
        withData: true,
      );
      if (result == null || result.files.isEmpty) return;
      final file = result.files.first;
      final bytes = file.bytes;
      if (bytes == null) {
        _showMessage('Could not read the selected file.');
        return;
      }

      setState(() => _loading = true);
      final items = _parseFile(bytes, file.name.toLowerCase());
      if (!mounted) return;
      setState(() {
        _items = items;
        _hasSelectedFile = true;
        _loading = false;
      });
      if (items.isEmpty) {
        _showMessage(
          'No weekly activities found. The file needs Day, Start Time, '
          'End Time, Category, and Activity columns.',
        );
      }
    } catch (error) {
      if (!mounted) return;
      setState(() => _loading = false);
      _showMessage('Could not read the weekly schedule: $error');
    }
  }

  List<WeeklyScheduleItem> _parseFile(List<int> bytes, String fileName) {
    final isExcel =
        fileName.endsWith('.xls') ||
        fileName.endsWith('.xlsx') ||
        (bytes.length >= 4 &&
            bytes[0] == 0x50 &&
            bytes[1] == 0x4B &&
            bytes[2] == 0x03 &&
            bytes[3] == 0x04);
    if (!isExcel) {
      return WeeklyScheduleParser.parseCsv(utf8.decode(bytes));
    }

    final workbook = Excel.decodeBytes(bytes);
    final items = <WeeklyScheduleItem>[];
    for (final sheet in workbook.tables.values) {
      final rows = sheet.rows
          .map((row) => row.map((cell) => _cellValue(cell?.value)).toList())
          .toList();
      items.addAll(WeeklyScheduleParser.parseRows(rows));
    }
    return items;
  }

  Object? _cellValue(CellValue? value) {
    if (value == null) return '';
    if (value is TextCellValue) return value.value.text?.trim() ?? '';
    if (value is IntCellValue) return value.value;
    if (value is DoubleCellValue) return value.value;
    if (value is TimeCellValue) return value.asDuration();
    if (value is DateCellValue) return value.asDateTimeLocal();
    if (value is DateTimeCellValue) return value.asDateTimeLocal();
    if (value is FormulaCellValue) return _cellValue(value.cachedValue);
    return value.toString().trim();
  }

  Future<void> _saveSchedule() async {
    if (_items.isEmpty) return;
    final shouldReplace = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Replace weekly schedule?'),
        content: const Text(
          'This replaces the previously imported weekly schedule. '
          'Manual Day Calendar tasks and shift alarms will be kept. '
          'Weekly activities appear in the calendar and send a notification '
          'with the task sound when they start; they do not create ringing alarms.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Replace schedule'),
          ),
        ],
      ),
    );
    if (shouldReplace != true || !mounted) return;

    setState(() => _saving = true);
    try {
      final previousItems = await widget.storageService.loadWeeklySchedule();
      await widget.alarmService.replaceWeeklyTaskNotifications(
        previousItems,
        _items,
      );
      await widget.storageService.saveWeeklySchedule(_items);
      if (!mounted) return;
      context.go('/day');
    } catch (error) {
      if (!mounted) return;
      setState(() => _saving = false);
      _showMessage('Could not save the schedule or its notifications: $error');
    }
  }

  void _showMessage(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(message)));
  }

  String _weekday(int weekday) => const [
    'Monday',
    'Tuesday',
    'Wednesday',
    'Thursday',
    'Friday',
    'Saturday',
    'Sunday',
  ][weekday - 1];

  String _time(TimeOfDay time) =>
      '${time.hour.toString().padLeft(2, '0')}:'
      '${time.minute.toString().padLeft(2, '0')}';

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return SunriseBackground(
      child: Scaffold(
        backgroundColor: Colors.transparent,
        appBar: AppBar(
          backgroundColor: Colors.transparent,
          title: const Text(
            'Import Weekly Schedule',
            style: TextStyle(fontWeight: FontWeight.w800),
          ),
        ),
        body: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 560),
              child: ListView(
                padding: const EdgeInsets.all(20),
                children: [
                  Text(
                    'Import recurring weekday activities from CSV or Excel. '
                    'They appear in Day Calendar and send a notification at '
                    'each start time, but do not ring like alarms.',
                    style: TextStyle(color: colors.onSurfaceVariant),
                  ),
                  const SizedBox(height: 16),
                  FilledButton.icon(
                    onPressed: _loading || _saving ? null : _pickFile,
                    icon: _loading
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.file_open_outlined),
                    label: const Text('Choose weekly schedule file'),
                  ),
                  if (_hasSelectedFile) ...[
                    const SizedBox(height: 20),
                    if (_items.isEmpty)
                      const Text('No weekly activities found.')
                    else ...[
                      Text(
                        '${_items.length} recurring activities found',
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                      const SizedBox(height: 8),
                      for (final item in _items)
                        ListTile(
                          dense: true,
                          contentPadding: EdgeInsets.zero,
                          title: Text(item.activity),
                          subtitle: Text(
                            '${_weekday(item.weekday)} · '
                            '${_time(item.startTime)}–${_time(item.endTime)} · '
                            '${item.category}',
                          ),
                        ),
                      const SizedBox(height: 12),
                      FilledButton(
                        onPressed: _saving ? null : _saveSchedule,
                        child: _saving
                            ? const CircularProgressIndicator()
                            : const Text('Save Weekly Schedule'),
                      ),
                    ],
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
