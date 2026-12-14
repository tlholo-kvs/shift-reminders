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
  late final AppLifecycleListener _lifecycleListener;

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
    _lifecycleListener = AppLifecycleListener(onResume: _loadData);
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

  @override
  void dispose() {
    _lifecycleListener.dispose();
    super.dispose();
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
                      selected: false,
                      onTap: () => context.push('/alarms'),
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
