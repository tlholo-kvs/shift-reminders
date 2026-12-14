import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import '../models/shift.dart';
import '../models/shift_rule.dart';
import '../models/manual_alarm.dart';
import '../services/alarm_service.dart';
import '../services/storage_service.dart';
import '../theme/app_theme.dart';
import '../widgets/morning_dashboard_components.dart';
import '../widgets/shift_tile.dart';

class HomeScreen extends StatefulWidget {
  final StorageService storageService;
  final AlarmService alarmService;
  final Map<String, dynamic>? importResult;

  const HomeScreen({
    super.key,
    required this.storageService,
    required this.alarmService,
    this.importResult,
  });

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _ManualAlarmCard extends StatelessWidget {
  final ManualAlarm alarm;
  final VoidCallback onTap;
  final VoidCallback onLongPress;
  final ValueChanged<bool> onChanged;

  const _ManualAlarmCard({
    required this.alarm,
    required this.onTap,
    required this.onLongPress,
    required this.onChanged,
  });

  String _formatTime(TimeOfDay time) {
    return '${time.hour.toString().padLeft(2, '0')}:${time.minute.toString().padLeft(2, '0')}';
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final days = alarm.weekdays.isEmpty
        ? alarm.scheduledDate == null
              ? 'Once'
              : 'Once · ${DateFormat('EEE d MMM').format(alarm.scheduledDate!)}'
        : alarm.weekdays
              .map(
                (day) =>
                    ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'][day - 1],
              )
              .join(', ');

    return Material(
      color: alarm.enabled ? colors.surface : colors.surfaceContainer,
      borderRadius: BorderRadius.circular(18),
      child: InkWell(
        onTap: onTap,
        onLongPress: onLongPress,
        borderRadius: BorderRadius.circular(18),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          child: Row(
            children: [
              SizedBox(
                width: 82,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: Text(
                        _formatTime(alarm.time),
                        style: TextStyle(
                          color: alarm.enabled
                              ? colors.onSurface
                              : colors.onSurfaceVariant,
                          fontSize: 25,
                          fontWeight: FontWeight.w800,
                          height: 1,
                        ),
                      ),
                    ),
                    const SizedBox(height: 4),
                  ],
                ),
              ),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(
                      alarm.label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: colors.onSurface,
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 5),
                    Text(
                      days,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: alarm.enabled
                            ? colors.primary
                            : colors.onSurfaceVariant,
                        fontSize: 10,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
              ),
              Switch(
                value: alarm.enabled,
                activeThumbColor: colors.onPrimary,
                activeTrackColor: colors.primary,
                inactiveThumbColor: colors.onSurfaceVariant,
                inactiveTrackColor: colors.surfaceContainerHighest,
                onChanged: onChanged,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ScheduleEntry {
  final DateTime time;
  final String title;
  final String tag;

  const _ScheduleEntry({
    required this.time,
    required this.title,
    required this.tag,
  });
}

class _HomeScreenState extends State<HomeScreen> {
  List<Shift> _shifts = [];
  List<ShiftRule> _rules = [];
  List<ManualAlarm> _manualAlarms = [];
  bool _loading = true;
  int _selectedNavIndex = 0;
  int _quoteIndex = 0;
  final GlobalKey _scheduleSectionKey = GlobalKey();
  final GlobalKey _alarmsSectionKey = GlobalKey();

  static const _quotes = [
    ('A fresh start begins with one small step.', 'Your reminder for today'),
    ('Make room for the morning you want.', 'Your reminder for today'),
    ('One step at a time is still moving forward.', 'Your reminder for today'),
  ];

  List<Shift> get _visibleShifts => _shifts
      .where((shift) => !shift.isPast && shift.type != ShiftType.off)
      .toList();

  @override
  void initState() {
    super.initState();
    _loadData();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final result = widget.importResult;
      if (result?['importSuccess'] != true) return;
      final count = result?['count'] ?? 0;
      final colors = Theme.of(context).colorScheme;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          behavior: SnackBarBehavior.floating,
          margin: const EdgeInsets.all(16),
          backgroundColor: colors.surface,
          content: Text(
            'Updated successfully — $count shift(s) imported',
            style: TextStyle(
              color: colors.onSurface,
              fontWeight: FontWeight.w800,
            ),
          ),
        ),
      );
    });
  }

  Future<void> _loadData() async {
    final shifts = await widget.storageService.loadShifts();
    final rules = await widget.storageService.loadRules();
    final manualAlarms = await widget.storageService.loadManualAlarms();
    if (mounted) {
      setState(() {
        _shifts = shifts;
        _rules = rules;
        _manualAlarms = manualAlarms;
        _loading = false;
      });
    }
  }

  ShiftRule? _ruleFor(Shift shift) {
    try {
      return _rules.firstWhere((r) => r.type == shift.type);
    } catch (_) {
      return null;
    }
  }

  List<_ScheduleEntry> _todaySchedule() {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final entries = <_ScheduleEntry>[];

    for (final alarm in _manualAlarms.where((alarm) => alarm.enabled)) {
      final occursToday = alarm.weekdays.isEmpty
          ? alarm.scheduledDate != null &&
                DateUtils.isSameDay(alarm.scheduledDate, today)
          : alarm.weekdays.contains(today.weekday);
      if (!occursToday) continue;

      entries.add(
        _ScheduleEntry(
          time: DateTime(
            today.year,
            today.month,
            today.day,
            alarm.time.hour,
            alarm.time.minute,
          ),
          title: alarm.label,
          tag: alarm.weekdays.isEmpty ? 'One-time' : 'Recurring',
        ),
      );
    }

    for (final shift in _visibleShifts) {
      if (!DateUtils.isSameDay(shift.date, today)) continue;
      final rule = _ruleFor(shift);
      if (rule == null) continue;
      entries.add(
        _ScheduleEntry(
          time: DateTime(
            today.year,
            today.month,
            today.day,
            rule.alarmTime.hour,
            rule.alarmTime.minute,
          ),
          title: rule.displayName,
          tag: 'Shift block',
        ),
      );
    }

    entries.sort((a, b) => a.time.compareTo(b.time));
    return entries;
  }

  Future<void> _scrollToSection(GlobalKey key, int index) async {
    setState(() => _selectedNavIndex = index);
    final targetContext = key.currentContext;
    if (targetContext == null) return;
    await Scrollable.ensureVisible(
      targetContext,
      duration: const Duration(milliseconds: 350),
      curve: Curves.easeInOut,
    );
  }

  Future<void> _saveManualAlarms() async {
    await widget.storageService.saveManualAlarms(_manualAlarms);
    await widget.alarmService.scheduleManualAlarms(_manualAlarms);
  }

  Future<void> _editManualAlarm(ManualAlarm alarm) async {
    final result = await context.push<ManualAlarm>(
      '/alarm/editor',
      extra: alarm,
    );
    if (result == null) return;
    setState(() {
      final index = _manualAlarms.indexWhere((item) => item.id == result.id);
      if (index != -1) _manualAlarms[index] = result;
    });
    await _saveManualAlarms();
  }

  Future<void> _deleteManualAlarm(ManualAlarm alarm) async {
    final colors = Theme.of(context).colorScheme;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
        title: const Text('Delete alarm?'),
        content: Text('Remove "${alarm.label}" and its schedule?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: colors.error),
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    setState(() {
      _manualAlarms.removeWhere((item) => item.id == alarm.id);
    });
    await _saveManualAlarms();
  }

  Future<void> _showManualAlarmActions(ManualAlarm alarm) async {
    final colors = Theme.of(context).colorScheme;
    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: colors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (sheetContext) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.edit_outlined),
              title: const Text('Edit alarm'),
              onTap: () {
                Navigator.of(sheetContext).pop();
                _editManualAlarm(alarm);
              },
            ),
            ListTile(
              leading: Icon(Icons.delete_outline, color: colors.error),
              title: Text(
                'Delete alarm',
                style: TextStyle(color: colors.error),
              ),
              onTap: () {
                Navigator.of(sheetContext).pop();
                _deleteManualAlarm(alarm);
              },
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _deleteShift(Shift shift) async {
    final colors = Theme.of(context).colorScheme;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
        title: const Text('Delete shift alarm?'),
        content: Text('Remove the alarm for ${shift.type.displayName}?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: colors.error),
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    setState(() {
      _shifts.removeWhere(
        (item) => item.date == shift.date && item.type == shift.type,
      );
    });
    await widget.storageService.saveShifts(_shifts);
    final nightBefore = await widget.storageService.loadNightBefore();
    final toneId = await widget.storageService.loadAlarmTone();
    await widget.alarmService.scheduleAll(
      _shifts,
      _rules,
      nightBefore,
      toneId: toneId,
    );
  }

  Future<void> _showShiftAlarmActions(Shift shift) async {
    final colors = Theme.of(context).colorScheme;
    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: colors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (sheetContext) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.edit_outlined),
              title: const Text('Edit alarm'),
              onTap: () {
                Navigator.of(sheetContext).pop();
                context.go('/rules');
              },
            ),
            ListTile(
              leading: Icon(Icons.delete_outline, color: colors.error),
              title: Text(
                'Delete alarm',
                style: TextStyle(color: colors.error),
              ),
              onTap: () {
                Navigator.of(sheetContext).pop();
                _deleteShift(shift);
              },
            ),
          ],
        ),
      ),
    );
  }

  ({DateTime? time, String label, String source}) _nextAlarm() {
    final now = DateTime.now();
    DateTime? next;
    String label = 'No upcoming alarm';
    String source = 'Not scheduled';

    for (final alarm in _manualAlarms.where((alarm) => alarm.enabled)) {
      if (alarm.weekdays.isEmpty) {
        final date = alarm.scheduledDate;
        if (date == null) continue;
        final candidate = DateTime(
          date.year,
          date.month,
          date.day,
          alarm.time.hour,
          alarm.time.minute,
        );
        if (candidate.isAfter(now) &&
            (next == null || candidate.isBefore(next))) {
          next = candidate;
          label = alarm.label;
          source = alarm.weekdays.isEmpty
              ? 'One-time alarm'
              : 'Recurring alarm';
        }
        continue;
      }

      for (final weekday in alarm.weekdays) {
        var candidate = DateTime(
          now.year,
          now.month,
          now.day,
          alarm.time.hour,
          alarm.time.minute,
        );
        while (candidate.weekday != weekday || !candidate.isAfter(now)) {
          candidate = candidate.add(const Duration(days: 1));
        }
        if (next == null || candidate.isBefore(next)) {
          next = candidate;
          label = alarm.label;
          source = 'Recurring alarm';
        }
      }
    }

    for (final shift in _visibleShifts) {
      final rule = _ruleFor(shift);
      if (rule == null) continue;
      final candidate = DateTime(
        shift.date.year,
        shift.date.month,
        shift.date.day,
        rule.alarmTime.hour,
        rule.alarmTime.minute,
      );
      if (candidate.isAfter(now) &&
          (next == null || candidate.isBefore(next))) {
        next = candidate;
        label = rule.displayName;
        source = 'Shift block';
      }
    }

    return (time: next, label: label, source: source);
  }

  Future<void> _scheduleTestAlarm() async {
    final toneId = await widget.storageService.loadAlarmTone();
    await widget.alarmService.scheduleMockAlarm(toneId: toneId);
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Test alarm scheduled for 10 seconds')),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = AppTheme.light;
    final colors = theme.colorScheme;
    final accent = colors.primary;
    final nextAlarm = _nextAlarm();
    final todaySchedule = _todaySchedule();
    final quote = _quotes[_quoteIndex];
    final dateLabel = DateFormat('EEEE, MMM d').format(DateTime.now());

    return Theme(
      data: theme,
      child: SunriseBackground(
        child: Scaffold(
          backgroundColor: Colors.transparent,
          body: _loading
              ? const Center(child: CircularProgressIndicator())
              : SafeArea(
                  child: ListView(
                    padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text(
                                'Good Morning',
                                style: TextStyle(
                                  fontSize: 26,
                                  fontWeight: FontWeight.w700,
                                  color: Color(0xFF2B1E1A),
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                dateLabel,
                                style: const TextStyle(
                                  fontSize: 14,
                                  color: Color(0xFF5C4740),
                                ),
                              ),
                            ],
                          ),
                          IconButton(
                            tooltip: 'Settings',
                            onPressed: () => context.go('/rules'),
                            icon: const Icon(
                              Icons.settings_outlined,
                              color: Color(0xFF5C4740),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      Align(
                        alignment: Alignment.centerRight,
                        child: GlassContainer(
                          borderRadius: 14,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 8,
                          ),
                          child: InkWell(
                            onTap: _scheduleTestAlarm,
                            child: const Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  Icons.notifications_active,
                                  size: 18,
                                  color: Color(0xFFF26A4F),
                                ),
                                SizedBox(width: 6),
                                Text(
                                  'Test Alarm',
                                  style: TextStyle(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w600,
                                    color: Color(0xFF2B1E1A),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 20),
                      GlassContainer(
                        padding: const EdgeInsets.all(16),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Icon(
                              Icons.format_quote_rounded,
                              color: Color(0xFFF26A4F),
                              size: 28,
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    '“${quote.$1}”',
                                    style: const TextStyle(
                                      fontSize: 14,
                                      fontStyle: FontStyle.italic,
                                      fontWeight: FontWeight.w500,
                                      color: Color(0xFF2B1E1A),
                                    ),
                                  ),
                                  const SizedBox(height: 6),
                                  Text(
                                    '— ${quote.$2}',
                                    style: const TextStyle(
                                      fontSize: 12,
                                      color: Color(0xFF5C4740),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            IconButton(
                              tooltip: 'Show another quote',
                              onPressed: () => setState(
                                () => _quoteIndex =
                                    (_quoteIndex + 1) % _quotes.length,
                              ),
                              icon: const Icon(
                                Icons.refresh_rounded,
                                size: 20,
                                color: Color(0xFF5C4740),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 20),
                      GlassContainer(
                        opacity: 0.55,
                        padding: const EdgeInsets.all(20),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                const Text(
                                  'Up Next',
                                  style: TextStyle(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w600,
                                    color: Color(0xFFF26A4F),
                                  ),
                                ),
                                StatusChip(label: nextAlarm.source),
                              ],
                            ),
                            const SizedBox(height: 6),
                            Text(
                              nextAlarm.time == null
                                  ? '--:--'
                                  : DateFormat(
                                      'hh:mm a',
                                    ).format(nextAlarm.time!),
                              style: const TextStyle(
                                fontSize: 34,
                                fontWeight: FontWeight.w800,
                                color: Color(0xFF2B1E1A),
                              ),
                            ),
                            Text(
                              nextAlarm.label,
                              style: const TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.w600,
                                color: Color(0xFF2B1E1A),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 24),
                      Container(
                        key: _scheduleSectionKey,
                        alignment: Alignment.centerLeft,
                        child: const Text(
                          "TODAY'S SCHEDULE",
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            letterSpacing: 1.1,
                            color: Color(0xFF5C4740),
                          ),
                        ),
                      ),
                      const SizedBox(height: 12),
                      if (todaySchedule.isEmpty)
                        const GlassContainer(
                          padding: EdgeInsets.all(16),
                          child: Text(
                            'No alarms scheduled for today.',
                            style: TextStyle(color: Color(0xFF5C4740)),
                          ),
                        )
                      else
                        for (final entry in todaySchedule) ...[
                          ScheduleTimelineCard(
                            time: DateFormat('hh:mm a').format(entry.time),
                            title: entry.title,
                            tag: entry.tag,
                          ),
                          const SizedBox(height: 10),
                        ],
                      const SizedBox(height: 14),
                      Row(
                        key: _alarmsSectionKey,
                        children: [
                          Expanded(
                            child: Text(
                              'Your alarms',
                              style: TextStyle(
                                color: colors.onSurface,
                                fontSize: 22,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ),
                          Text(
                            '•',
                            style: TextStyle(
                              color: Color(0xFF22C55E),
                              fontSize: 18,
                              fontWeight: FontWeight.w900,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      if (_manualAlarms.isEmpty && _visibleShifts.isEmpty)
                        Padding(
                          padding: EdgeInsets.symmetric(vertical: 80),
                          child: Center(
                            child: Text(
                              'No alarms yet',
                              style: TextStyle(
                                color: colors.onSurface,
                                fontSize: 20,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ),
                        )
                      else ...[
                        for (final category in const [
                          'early',
                          'middle',
                          'late',
                          'anytime',
                        ])
                          Builder(
                            builder: (context) {
                              final categoryManualAlarms = category == 'anytime'
                                  ? _manualAlarms.where((alarm) {
                                      final id = alarm.id.toLowerCase();
                                      return !id.startsWith('shift_early') &&
                                          !id.startsWith('shift_middle') &&
                                          !id.startsWith('shift_late');
                                    }).toList()
                                  : <ManualAlarm>[];
                              final categoryShifts = category == 'anytime'
                                  ? <Shift>[]
                                  : _visibleShifts.where((shift) {
                                      if (category == 'early') {
                                        return shift.type ==
                                                ShiftType.earlyShift ||
                                            shift.type ==
                                                ShiftType.earlyShiftWFH;
                                      }
                                      if (category == 'middle') {
                                        return shift.type ==
                                                ShiftType.middleShift ||
                                            shift.type ==
                                                ShiftType.middleShiftWFH;
                                      }
                                      return shift.type ==
                                              ShiftType.lateShift ||
                                          shift.type == ShiftType.lateShiftWFH;
                                    }).toList();
                              final count =
                                  categoryManualAlarms.length +
                                  categoryShifts.length;
                              if (count == 0) return const SizedBox.shrink();
                              final title =
                                  '${category[0].toUpperCase()}${category.substring(1)}';
                              return Padding(
                                padding: const EdgeInsets.only(bottom: 8),
                                child: GlassContainer(
                                  borderRadius: 18,
                                  child: ExpansionTile(
                                    backgroundColor: Colors.transparent,
                                    collapsedBackgroundColor:
                                        Colors.transparent,
                                    initiallyExpanded: category == 'anytime',
                                    tilePadding: const EdgeInsets.symmetric(
                                      horizontal: 16,
                                    ),
                                    childrenPadding: const EdgeInsets.fromLTRB(
                                      8,
                                      0,
                                      8,
                                      8,
                                    ),
                                    iconColor: colors.primary,
                                    collapsedIconColor: colors.onSurfaceVariant,
                                    title: Text(
                                      '$title alarms',
                                      style: TextStyle(
                                        color: colors.onSurface,
                                        fontWeight: FontWeight.w800,
                                        fontSize: 15,
                                      ),
                                    ),
                                    trailing: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Container(
                                          width: 28,
                                          height: 28,
                                          alignment: Alignment.center,
                                          decoration: BoxDecoration(
                                            color: colors.primary,
                                            shape: BoxShape.circle,
                                          ),
                                          child: Text(
                                            '$count',
                                            style: TextStyle(
                                              color: colors.onPrimary,
                                              fontSize: 12,
                                              fontWeight: FontWeight.w800,
                                            ),
                                          ),
                                        ),
                                        const SizedBox(width: 6),
                                        const Icon(Icons.expand_more),
                                      ],
                                    ),
                                    children: [
                                      for (
                                        var i = 0;
                                        i < categoryManualAlarms.length;
                                        i++
                                      )
                                        Padding(
                                          padding: const EdgeInsets.only(
                                            bottom: 8,
                                          ),
                                          child: SizedBox(
                                            height: 84,
                                            child: _ManualAlarmCard(
                                              alarm: categoryManualAlarms[i],
                                              onTap: () => context.push(
                                                '/category/$category',
                                              ),
                                              onLongPress: () =>
                                                  _showManualAlarmActions(
                                                    categoryManualAlarms[i],
                                                  ),
                                              onChanged: (enabled) async {
                                                final index = _manualAlarms
                                                    .indexWhere(
                                                      (item) =>
                                                          item.id ==
                                                          categoryManualAlarms[i]
                                                              .id,
                                                    );
                                                if (index == -1) return;
                                                setState(() {
                                                  _manualAlarms[index] =
                                                      _manualAlarms[index]
                                                          .copyWith(
                                                            enabled: enabled,
                                                          );
                                                });
                                                await _saveManualAlarms();
                                              },
                                            ),
                                          ),
                                        ),
                                      for (final shift in categoryShifts)
                                        Padding(
                                          padding: const EdgeInsets.only(
                                            bottom: 8,
                                          ),
                                          child: SizedBox(
                                            height: 84,
                                            child: ShiftTile(
                                              shift: shift,
                                              rule: _ruleFor(shift),
                                              onTap: () => context.push(
                                                '/category/$category',
                                              ),
                                              onLongPress: () =>
                                                  _showShiftAlarmActions(shift),
                                            ),
                                          ),
                                        ),
                                    ],
                                  ),
                                ),
                              );
                            },
                          ),
                      ],
                    ],
                  ),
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
                      icon: Icons.alarm_rounded,
                      label: 'Alarms',
                      selected: _selectedNavIndex == 0,
                      onTap: () => _scrollToSection(_alarmsSectionKey, 0),
                    ),
                    DashboardNavItem(
                      icon: Icons.calendar_today_rounded,
                      label: 'Schedule',
                      selected: _selectedNavIndex == 1,
                      onTap: () => _scrollToSection(_scheduleSectionKey, 1),
                    ),
                    IconButton.filled(
                      tooltip: 'Add alarm',
                      onPressed: () async {
                        final defaultToneId = await widget.storageService
                            .loadAlarmTone();
                        if (!context.mounted) return;
                        final result = await context.push<ManualAlarm>(
                          Uri(
                            path: '/alarm/editor',
                            queryParameters: {'defaultToneId': defaultToneId},
                          ).toString(),
                        );
                        if (result == null) return;
                        setState(() => _manualAlarms.add(result));
                        await _saveManualAlarms();
                      },
                      icon: const Icon(Icons.add),
                      style: IconButton.styleFrom(
                        backgroundColor: accent,
                        foregroundColor: colors.onPrimary,
                      ),
                    ),
                    DashboardNavItem(
                      icon: Icons.table_chart_rounded,
                      label: 'Excel Sync',
                      selected: false,
                      onTap: () =>
                          context.push('/import').then((_) => _loadData()),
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
