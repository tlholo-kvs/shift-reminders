import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import '../models/day_task.dart';
import '../models/manual_alarm.dart';
import '../models/shift.dart';
import '../models/shift_rule.dart';
import '../models/weekly_schedule_item.dart';
import '../services/alarm_service.dart';
import '../services/storage_service.dart';
import '../widgets/morning_dashboard_components.dart';

class DayCalendarScreen extends StatefulWidget {
  final StorageService storageService;
  final AlarmService alarmService;

  const DayCalendarScreen({
    super.key,
    required this.storageService,
    required this.alarmService,
  });

  @override
  State<DayCalendarScreen> createState() => _DayCalendarScreenState();
}

class _CalendarBlock {
  final int startMinute;
  final int endMinute;
  final String title;
  final String subtitle;
  final DayTask? task;
  final Shift? shift;
  final bool isAlarm;
  final bool isRecurring;

  const _CalendarBlock({
    required this.startMinute,
    required this.endMinute,
    required this.title,
    required this.subtitle,
    this.task,
    this.shift,
    this.isAlarm = false,
    this.isRecurring = false,
  });
}

class _DayCalendarScreenState extends State<DayCalendarScreen> {
  static const _firstHour = 0;
  static const _lastHour = 24;
  static const _hourHeight = 68.0;

  late DateTime _selectedDate;
  DateTime _now = DateTime.now();
  List<DayTask> _tasks = [];
  List<WeeklyScheduleItem> _weeklySchedule = [];
  List<Shift> _shifts = [];
  List<ShiftRule> _rules = [];
  List<ManualAlarm> _manualAlarms = [];
  bool _loading = true;
  late final AppLifecycleListener _lifecycleListener;
  late final Timer _clockTimer;

  @override
  void initState() {
    super.initState();
    final now = DateTime.now();
    _selectedDate = DateTime(now.year, now.month, now.day);
    _lifecycleListener = AppLifecycleListener(onResume: _loadData);
    _clockTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() => _now = DateTime.now());
    });
    _loadData();
  }

  @override
  void dispose() {
    _clockTimer.cancel();
    _lifecycleListener.dispose();
    super.dispose();
  }

  Future<void> _loadData() async {
    final results = await Future.wait([
      widget.storageService.loadDayTasks(),
      widget.storageService.loadShifts(),
      widget.storageService.loadRules(),
      widget.storageService.loadManualAlarms(),
      widget.storageService.loadWeeklySchedule(),
    ]);
    if (!mounted) return;
    setState(() {
      _tasks = results[0] as List<DayTask>;
      _shifts = results[1] as List<Shift>;
      _rules = results[2] as List<ShiftRule>;
      _manualAlarms = results[3] as List<ManualAlarm>;
      _weeklySchedule = results[4] as List<WeeklyScheduleItem>;
      _now = DateTime.now();
      _loading = false;
    });
  }

  DateTime _weekStart(DateTime date) {
    final day = DateTime(date.year, date.month, date.day);
    return day.subtract(Duration(days: day.weekday - 1));
  }

  List<DateTime> get _weekDays {
    final monday = _weekStart(_selectedDate);
    return List.generate(7, (index) => monday.add(Duration(days: index)));
  }

  bool _isSameDate(DateTime a, DateTime b) =>
      a.year == b.year && a.month == b.month && a.day == b.day;

  ShiftRule? _ruleFor(Shift shift) {
    for (final rule in _rules) {
      if (rule.type == shift.type) return rule;
    }
    return null;
  }

  List<_CalendarBlock> get _blocks {
    final blocks = <_CalendarBlock>[];
    for (final task in _tasks.where(
      (task) => _isSameDate(task.date, _selectedDate),
    )) {
      final start = task.startTime.hour * 60 + task.startTime.minute;
      final end = task.endTime.hour * 60 + task.endTime.minute;
      if (end <= _firstHour * 60 || start >= _lastHour * 60) continue;
      blocks.add(
        _CalendarBlock(
          startMinute: start,
          endMinute: end,
          title: task.activity,
          subtitle: task.instructions.isEmpty
              ? task.category
              : '${task.category} · ${task.instructions}',
          task: task,
        ),
      );
    }

    for (final item in _weeklySchedule.where(
      (item) => item.weekday == _selectedDate.weekday,
    )) {
      final start = item.startTime.hour * 60 + item.startTime.minute;
      final end = item.endTime.hour * 60 + item.endTime.minute;
      blocks.add(
        _CalendarBlock(
          startMinute: start,
          endMinute: end,
          title: item.activity,
          isRecurring: true,
          subtitle: item.instructions.isEmpty
              ? 'Weekly · ${item.category}'
              : 'Weekly · ${item.category} · ${item.instructions}',
        ),
      );
    }

    for (final alarm in _manualAlarms.where(
      (alarm) => _alarmOccursOn(alarm, _selectedDate),
    )) {
      final start = alarm.time.hour * 60 + alarm.time.minute;
      blocks.add(
        _CalendarBlock(
          startMinute: start,
          endMinute: math.min(start + 15, _lastHour * 60),
          title: alarm.label.isEmpty ? 'Wake alarm' : alarm.label,
          subtitle: alarm.weekdays.isEmpty
              ? 'One-time wake alarm'
              : 'Repeating wake alarm',
          isAlarm: true,
        ),
      );
    }

    for (final shift in _shifts.where(
      (shift) =>
          _isSameDate(shift.date, _selectedDate) && shift.type != ShiftType.off,
    )) {
      final rule = _ruleFor(shift);
      if (rule == null) continue;
      final start = rule.shiftStart.hour * 60 + rule.shiftStart.minute;
      final alarmStart = rule.alarmTime.hour * 60 + rule.alarmTime.minute;
      blocks.add(
        _CalendarBlock(
          startMinute: alarmStart,
          endMinute: math.min(alarmStart + 15, _lastHour * 60),
          title:
              rule.type == ShiftType.middleShift ||
                  rule.type == ShiftType.middleShiftWFH
              ? 'Middle shift alarms'
              : '${rule.displayName} · Task alarm',
          subtitle:
              'Task alarm · shift starts at ${_clock(rule.shiftStart.hour * 60 + rule.shiftStart.minute)}',
          isAlarm: true,
        ),
      );
      blocks.add(
        _CalendarBlock(
          startMinute: start,
          endMinute: math.min(start + 8 * 60, _lastHour * 60),
          title: '${rule.displayName} · Work',
          subtitle: 'Shift',
          shift: shift,
        ),
      );
    }

    blocks.sort((a, b) => a.startMinute.compareTo(b.startMinute));
    return blocks;
  }

  bool _alarmOccursOn(ManualAlarm alarm, DateTime date) {
    if (!alarm.enabled) return false;
    if (alarm.weekdays.isNotEmpty) {
      return alarm.weekdays.contains(date.weekday);
    }
    return alarm.scheduledDate != null &&
        _isSameDate(alarm.scheduledDate!, date);
  }

  String _clock(int minuteOfDay) {
    final hour = minuteOfDay ~/ 60;
    final minute = minuteOfDay % 60;
    return '${hour.toString().padLeft(2, '0')}:${minute.toString().padLeft(2, '0')}';
  }

  Future<void> _openTaskEditor({int? startMinute, DayTask? existing}) async {
    final result = await showDialog<DayTask>(
      context: context,
      builder: (context) => _DayTaskEditorDialog(
        date: _selectedDate,
        existing: existing,
        initialStartMinute: startMinute,
      ),
    );
    if (result == null || !mounted) return;
    setState(() {
      final index = _tasks.indexWhere((task) => task.id == result.id);
      if (index == -1) {
        _tasks.add(result);
      } else {
        _tasks[index] = result;
      }
      _tasks.sort((a, b) {
        final dateOrder = a.date.compareTo(b.date);
        if (dateOrder != 0) return dateOrder;
        final aMinutes = a.startTime.hour * 60 + a.startTime.minute;
        final bMinutes = b.startTime.hour * 60 + b.startTime.minute;
        return aMinutes.compareTo(bMinutes);
      });
    });
    await widget.storageService.saveDayTasks(_tasks);
  }

  Future<void> _toggleComplete(DayTask task) async {
    setState(() {
      final index = _tasks.indexWhere((item) => item.id == task.id);
      if (index != -1) {
        _tasks[index] = task.copyWith(isCompleted: !task.isCompleted);
      }
    });
    await widget.storageService.saveDayTasks(_tasks);
  }

  Future<void> _deleteTask(DayTask task) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Remove task?'),
        content: Text('Remove "${task.activity}" from this day?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Keep'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Remove'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    setState(() => _tasks.removeWhere((item) => item.id == task.id));
    await widget.storageService.saveDayTasks(_tasks);
  }

  Future<void> _showTaskActions(DayTask task) async {
    await showModalBottomSheet<void>(
      context: context,
      builder: (sheetContext) => SafeArea(
        child: Wrap(
          children: [
            ListTile(
              leading: const Icon(Icons.edit_outlined),
              title: const Text('Edit task'),
              onTap: () {
                Navigator.pop(sheetContext);
                _openTaskEditor(existing: task);
              },
            ),
            ListTile(
              leading: const Icon(Icons.delete_outline),
              title: const Text('Remove from day'),
              onTap: () {
                Navigator.pop(sheetContext);
                _deleteTask(task);
              },
            ),
          ],
        ),
      ),
    );
  }

  void _showTestAlarmMessage() async {
    final toneId = await widget.storageService.loadAlarmTone();
    await widget.alarmService.scheduleMockAlarm(toneId: toneId);
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Test alarm scheduled for 10 seconds')),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final blocks = _blocks;
    final selectedIsToday = _isSameDate(_selectedDate, _now);
    final dayName = DateFormat('EEEE').format(_selectedDate);
    final canvasHeight = (_lastHour - _firstHour) * _hourHeight;

    return Theme(
      data: theme,
      child: SunriseBackground(
        child: Scaffold(
          backgroundColor: Colors.transparent,
          appBar: AppBar(
            backgroundColor: Colors.transparent,
            titleSpacing: 20,
            title: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Day Calendar',
                  style: TextStyle(fontWeight: FontWeight.w800),
                ),
                Text(
                  '$dayName · Productivity & Alarms',
                  style: TextStyle(
                    color: colors.onSurfaceVariant,
                    fontSize: 12,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ],
            ),
            actions: [
              TextButton.icon(
                onPressed: _showTestAlarmMessage,
                icon: const Icon(Icons.notifications_active_outlined, size: 17),
                label: const Text('Test Alarm'),
              ),
              const SizedBox(width: 8),
            ],
          ),
          body: _loading
              ? const Center(child: CircularProgressIndicator())
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(14, 8, 14, 12),
                      child: Row(
                        children: [
                          IconButton(
                            tooltip: 'Previous week',
                            visualDensity: VisualDensity.compact,
                            onPressed: () => setState(
                              () => _selectedDate = _selectedDate.subtract(
                                const Duration(days: 7),
                              ),
                            ),
                            icon: const Icon(Icons.chevron_left_rounded),
                          ),
                          Expanded(
                            child: SingleChildScrollView(
                              scrollDirection: Axis.horizontal,
                              child: Row(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  for (final date in _weekDays)
                                    Padding(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 3,
                                      ),
                                      child: _DayChip(
                                        date: date,
                                        selected: _isSameDate(
                                          date,
                                          _selectedDate,
                                        ),
                                        onTap: () => setState(
                                          () => _selectedDate = date,
                                        ),
                                      ),
                                    ),
                                ],
                              ),
                            ),
                          ),
                          IconButton(
                            tooltip: 'Next week',
                            visualDensity: VisualDensity.compact,
                            onPressed: () => setState(
                              () => _selectedDate = _selectedDate.add(
                                const Duration(days: 7),
                              ),
                            ),
                            icon: const Icon(Icons.chevron_right_rounded),
                          ),
                        ],
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
                      child: Text(
                        '$dayName (${blocks.length} ${blocks.length == 1 ? 'block' : 'blocks'}) · Tap any hour to add',
                        style: TextStyle(
                          color: colors.onSurfaceVariant,
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(14, 0, 14, 12),
                        child: GlassContainer(
                          borderRadius: 22,
                          opacity: 0.48,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Padding(
                                padding: const EdgeInsets.fromLTRB(
                                  14,
                                  12,
                                  14,
                                  4,
                                ),
                                child: Text(
                                  'DAY CALENDAR CARD',
                                  style: TextStyle(
                                    color: colors.onSurface,
                                    fontSize: 11,
                                    fontWeight: FontWeight.w800,
                                    letterSpacing: 0.8,
                                  ),
                                ),
                              ),
                              Expanded(
                                child: SingleChildScrollView(
                                  child: SizedBox(
                                    height: canvasHeight,
                                    child: Row(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        SizedBox(
                                          width: 48,
                                          child: Stack(
                                            children: [
                                              for (
                                                var hour = _firstHour;
                                                hour < _lastHour;
                                                hour++
                                              )
                                                Positioned(
                                                  top:
                                                      (hour - _firstHour) *
                                                      _hourHeight,
                                                  left: 0,
                                                  child: SizedBox(
                                                    height: _hourHeight,
                                                    child: Align(
                                                      alignment:
                                                          Alignment.topCenter,
                                                      child: Text(
                                                        '${hour.toString().padLeft(2, '0')}:00',
                                                        style: TextStyle(
                                                          color: colors
                                                              .onSurfaceVariant,
                                                          fontSize: 9,
                                                        ),
                                                      ),
                                                    ),
                                                  ),
                                                ),
                                            ],
                                          ),
                                        ),
                                        Expanded(
                                          child: _DayTimeline(
                                            firstHour: _firstHour,
                                            lastHour: _lastHour,
                                            hourHeight: _hourHeight,
                                            now: selectedIsToday ? _now : null,
                                            blocks: blocks,
                                            onTapHour: (hour) =>
                                                _openTaskEditor(
                                                  startMinute: hour * 60,
                                                ),
                                            onTapTask: (task) =>
                                                _openTaskEditor(existing: task),
                                            onLongPressTask: _showTaskActions,
                                            onCompleteTask: _toggleComplete,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
          floatingActionButton: _loading
              ? null
              : FloatingActionButton(
                  tooltip: 'Add task',
                  onPressed: () => _openTaskEditor(
                    startMinute: _now.hour * 60 + _now.minute,
                  ),
                  child: const Icon(Icons.add),
                ),
          bottomNavigationBar: SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
              child: GlassContainer(
                borderRadius: 28,
                opacity: 0.65,
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceAround,
                  children: [
                    DashboardNavItem(
                      icon: Icons.home_outlined,
                      label: 'Home',
                      selected: false,
                      onTap: () => context.go('/'),
                    ),
                    DashboardNavItem(
                      icon: Icons.calendar_today_rounded,
                      label: 'Day View',
                      selected: true,
                      onTap: () {},
                    ),
                    DashboardNavItem(
                      icon: Icons.alarm_rounded,
                      label: 'Alarms',
                      selected: false,
                      onTap: () => context.push('/alarms'),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _DayChip extends StatelessWidget {
  final DateTime date;
  final bool selected;
  final VoidCallback onTap;

  const _DayChip({
    required this.date,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Material(
      color: selected ? colors.primary : colors.surface.withValues(alpha: 0.7),
      borderRadius: BorderRadius.circular(13),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(13),
        child: SizedBox(
          width: 40,
          height: 48,
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text(
                DateFormat('EEE').format(date),
                style: TextStyle(
                  color: selected ? colors.onPrimary : colors.onSurfaceVariant,
                  fontSize: 9,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 3),
              Text(
                '${date.day}',
                style: TextStyle(
                  color: selected ? colors.onPrimary : colors.onSurface,
                  fontSize: 13,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _DayTimeline extends StatelessWidget {
  final int firstHour;
  final int lastHour;
  final double hourHeight;
  final DateTime? now;
  final List<_CalendarBlock> blocks;
  final ValueChanged<int> onTapHour;
  final ValueChanged<DayTask> onTapTask;
  final ValueChanged<DayTask> onLongPressTask;
  final ValueChanged<DayTask> onCompleteTask;

  const _DayTimeline({
    required this.firstHour,
    required this.lastHour,
    required this.hourHeight,
    required this.now,
    required this.blocks,
    required this.onTapHour,
    required this.onTapTask,
    required this.onLongPressTask,
    required this.onCompleteTask,
  });

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final height = (lastHour - firstHour) * hourHeight;
    final nowMinutes = now == null ? null : now!.hour * 60 + now!.minute;
    final nowTop = nowMinutes == null
        ? null
        : (nowMinutes - firstHour * 60) / 60 * hourHeight;

    return SizedBox(
      height: height,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          for (var hour = firstHour; hour < lastHour; hour++)
            Positioned(
              top: (hour - firstHour) * hourHeight,
              left: 0,
              right: 0,
              height: hourHeight,
              child: InkWell(
                onTap: () => onTapHour(hour),
                child: Container(
                  decoration: BoxDecoration(
                    border: Border(
                      top: BorderSide(
                        color: colors.outline.withValues(alpha: 0.45),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          for (final block in blocks)
            if (block.startMinute < lastHour * 60 &&
                block.endMinute > firstHour * 60)
              Positioned(
                top: math.max(
                  0,
                  (block.startMinute - firstHour * 60) / 60 * hourHeight,
                ),
                left: 5,
                right: 5,
                height: math.max(
                  block.isAlarm || block.isRecurring ? 44 : 38,
                  (math.min(block.endMinute, lastHour * 60) -
                          math.max(block.startMinute, firstHour * 60)) /
                      60 *
                      hourHeight,
                ),
                child: _CalendarBlockCard(
                  block: block,
                  onTap: block.task == null
                      ? null
                      : () => onTapTask(block.task!),
                  onLongPress: block.task == null
                      ? null
                      : () => onLongPressTask(block.task!),
                  onComplete: block.task == null
                      ? null
                      : () => onCompleteTask(block.task!),
                ),
              ),
          if (nowTop != null && nowTop >= 0 && nowTop <= height)
            Positioned(
              top: nowTop,
              left: 0,
              right: 0,
              child: IgnorePointer(
                child: Row(
                  children: [
                    Container(
                      width: 8,
                      height: 8,
                      decoration: BoxDecoration(
                        color: colors.primary,
                        shape: BoxShape.circle,
                      ),
                    ),
                    Expanded(
                      child: Container(height: 2, color: colors.primary),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 5,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: colors.primary,
                        borderRadius: BorderRadius.circular(5),
                      ),
                      child: Text(
                        DateFormat('HH:mm').format(now!),
                        style: TextStyle(
                          color: colors.onPrimary,
                          fontSize: 9,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _CalendarBlockCard extends StatelessWidget {
  final _CalendarBlock block;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;
  final VoidCallback? onComplete;

  const _CalendarBlockCard({
    required this.block,
    required this.onTap,
    required this.onLongPress,
    required this.onComplete,
  });

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final isShift = block.shift != null;
    final task = block.task;
    final color = block.isAlarm
        ? colors.primary.withValues(alpha: 0.18)
        : isShift
        ? colors.surfaceContainerHighest
        : colors.surfaceContainer;
    final duration = block.endMinute - block.startMinute;
    final compact = duration < 60;

    return Material(
      color: color.withValues(alpha: 0.92),
      borderRadius: BorderRadius.circular(10),
      child: InkWell(
        onTap: onTap,
        onLongPress: onLongPress,
        borderRadius: BorderRadius.circular(10),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${_clock(block.startMinute)} · ${block.title}',
                      maxLines: compact ? 1 : 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: colors.onSurface,
                        fontSize: 10,
                        fontWeight: FontWeight.w800,
                        decoration: task?.isCompleted == true
                            ? TextDecoration.lineThrough
                            : null,
                      ),
                    ),
                    if ((!compact || block.isAlarm || block.isRecurring) &&
                        block.subtitle.isNotEmpty) ...[
                      const SizedBox(height: 3),
                      Text(
                        block.subtitle,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: colors.onSurfaceVariant,
                          fontSize: 9,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              if (task != null)
                SizedBox(
                  width: 25,
                  height: 25,
                  child: IconButton(
                    tooltip: task.isCompleted
                        ? 'Mark task incomplete'
                        : 'Mark task complete',
                    padding: EdgeInsets.zero,
                    onPressed: onComplete,
                    icon: Icon(
                      task.isCompleted
                          ? Icons.check_circle
                          : Icons.circle_outlined,
                      size: 17,
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  String _clock(int minuteOfDay) {
    final hour = minuteOfDay ~/ 60;
    final minute = minuteOfDay % 60;
    return '${hour.toString().padLeft(2, '0')}:${minute.toString().padLeft(2, '0')}';
  }
}

class _DayTaskEditorDialog extends StatefulWidget {
  final DateTime date;
  final DayTask? existing;
  final int? initialStartMinute;

  const _DayTaskEditorDialog({
    required this.date,
    required this.existing,
    required this.initialStartMinute,
  });

  @override
  State<_DayTaskEditorDialog> createState() => _DayTaskEditorDialogState();
}

class _DayTaskEditorDialogState extends State<_DayTaskEditorDialog> {
  late final TextEditingController _activityController;
  late final TextEditingController _categoryController;
  late final TextEditingController _instructionsController;
  late TimeOfDay _startTime;
  late TimeOfDay _endTime;
  String? _error;

  @override
  void initState() {
    super.initState();
    final existing = widget.existing;
    final initial = (widget.initialStartMinute ?? 9 * 60).clamp(0, 23 * 60);
    _startTime =
        existing?.startTime ??
        TimeOfDay(hour: initial ~/ 60, minute: initial % 60);
    final endMinute = math.min(
      _startTime.hour * 60 + _startTime.minute + 60,
      23 * 60 + 59,
    );
    _endTime =
        existing?.endTime ??
        TimeOfDay(hour: endMinute ~/ 60, minute: endMinute % 60);
    _activityController = TextEditingController(text: existing?.activity ?? '');
    _categoryController = TextEditingController(
      text: existing?.category ?? 'Personal',
    );
    _instructionsController = TextEditingController(
      text: existing?.instructions ?? '',
    );
  }

  @override
  void dispose() {
    _activityController.dispose();
    _categoryController.dispose();
    _instructionsController.dispose();
    super.dispose();
  }

  int _minutes(TimeOfDay time) => time.hour * 60 + time.minute;

  Future<void> _chooseTime({required bool start}) async {
    final selected = await showTimePicker(
      context: context,
      initialTime: start ? _startTime : _endTime,
    );
    if (selected == null) return;
    setState(() {
      if (start) {
        _startTime = selected;
      } else {
        _endTime = selected;
      }
      _error = null;
    });
  }

  void _save() {
    final activity = _activityController.text.trim();
    if (activity.isEmpty) {
      setState(() => _error = 'Enter a task name.');
      return;
    }
    if (_minutes(_endTime) <= _minutes(_startTime)) {
      setState(() => _error = 'End time must be after start time.');
      return;
    }
    final existing = widget.existing;
    Navigator.pop(
      context,
      DayTask(
        id: existing?.id ?? DateTime.now().microsecondsSinceEpoch.toString(),
        date: widget.date,
        startTime: _startTime,
        endTime: _endTime,
        category: _categoryController.text.trim().isEmpty
            ? 'Personal'
            : _categoryController.text.trim(),
        activity: activity,
        instructions: _instructionsController.text.trim(),
        isCompleted: existing?.isCompleted ?? false,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.existing == null ? 'Add task' : 'Edit task'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: _activityController,
              autofocus: true,
              textCapitalization: TextCapitalization.sentences,
              decoration: const InputDecoration(labelText: 'Task'),
            ),
            TextField(
              controller: _categoryController,
              textCapitalization: TextCapitalization.words,
              decoration: const InputDecoration(labelText: 'Category'),
            ),
            TextField(
              controller: _instructionsController,
              textCapitalization: TextCapitalization.sentences,
              decoration: const InputDecoration(labelText: 'Notes'),
              minLines: 1,
              maxLines: 3,
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: () => _chooseTime(start: true),
                    child: Text('Start ${_startTime.format(context)}'),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: OutlinedButton(
                    onPressed: () => _chooseTime(start: false),
                    child: Text('End ${_endTime.format(context)}'),
                  ),
                ),
              ],
            ),
            if (_error != null) ...[
              const SizedBox(height: 8),
              Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  _error!,
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
              ),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        FilledButton(onPressed: _save, child: const Text('Save')),
      ],
    );
  }
}
