import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import '../models/manual_alarm.dart';
import '../models/shift.dart';
import '../models/shift_rule.dart';
import '../services/alarm_service.dart';
import '../services/storage_service.dart';
import '../theme/app_theme.dart';
import '../widgets/morning_dashboard_components.dart';
import '../widgets/shift_tile.dart';

class AlarmsScreen extends StatefulWidget {
  final StorageService storageService;
  final AlarmService alarmService;

  const AlarmsScreen({
    super.key,
    required this.storageService,
    required this.alarmService,
  });

  @override
  State<AlarmsScreen> createState() => _AlarmsScreenState();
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

class _AlarmsScreenState extends State<AlarmsScreen> {
  List<Shift> _shifts = [];
  List<ShiftRule> _rules = [];
  List<ManualAlarm> _manualAlarms = [];
  bool _loading = true;
  late final AppLifecycleListener _lifecycleListener;

  @override
  void initState() {
    super.initState();
    _lifecycleListener = AppLifecycleListener(onResume: _loadData);
    _loadData();
  }

  @override
  void dispose() {
    _lifecycleListener.dispose();
    super.dispose();
  }

  Future<void> _loadData() async {
    final results = await Future.wait([
      widget.storageService.loadShifts(),
      widget.storageService.loadRules(),
      widget.storageService.loadManualAlarms(),
    ]);
    if (!mounted) return;
    setState(() {
      _shifts = results[0] as List<Shift>;
      _rules = results[1] as List<ShiftRule>;
      _manualAlarms = results[2] as List<ManualAlarm>;
      _loading = false;
    });
  }

  List<Shift> get _visibleShifts => _shifts
      .where((shift) => !shift.isPast && shift.type != ShiftType.off)
      .toList();

  ShiftRule? _ruleFor(Shift shift) {
    for (final rule in _rules) {
      if (rule.type == shift.type) return rule;
    }
    return null;
  }

  Future<void> _saveManualAlarms() async {
    await widget.storageService.saveManualAlarms(_manualAlarms);
    await widget.alarmService.scheduleManualAlarms(_manualAlarms);
  }

  Future<void> _addManualAlarm() async {
    final defaultToneId = await widget.storageService.loadAlarmTone();
    if (!mounted) return;
    final result = await context.push<ManualAlarm>(
      Uri(
        path: '/alarm/editor',
        queryParameters: {'defaultToneId': defaultToneId},
      ).toString(),
    );
    if (result == null || !mounted) return;
    setState(() => _manualAlarms.add(result));
    await _saveManualAlarms();
  }

  Future<void> _editManualAlarm(ManualAlarm alarm) async {
    final result = await context.push<ManualAlarm>(
      '/alarm/editor',
      extra: alarm,
    );
    if (result == null || !mounted) return;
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
    if (confirmed != true || !mounted) return;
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
    if (confirmed != true || !mounted) return;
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

  Future<void> _toggleManualAlarm(ManualAlarm alarm, bool enabled) async {
    final index = _manualAlarms.indexWhere((item) => item.id == alarm.id);
    if (index == -1) return;
    setState(() {
      _manualAlarms[index] = _manualAlarms[index].copyWith(enabled: enabled);
    });
    await _saveManualAlarms();
  }

  @override
  Widget build(BuildContext context) {
    final theme = AppTheme.light;
    final colors = theme.colorScheme;

    return Theme(
      data: theme,
      child: SunriseBackground(
        child: Scaffold(
          backgroundColor: Colors.transparent,
          appBar: AppBar(
            backgroundColor: Colors.transparent,
            elevation: 0,
            leading: IconButton(
              tooltip: 'Back',
              icon: const Icon(Icons.arrow_back_rounded),
              onPressed: () => context.go('/'),
            ),
            title: const Text(
              'Your alarms',
              style: TextStyle(fontWeight: FontWeight.w800),
            ),
            actions: [
              IconButton(
                tooltip: 'Excel Sync',
                onPressed: () =>
                    context.push('/import').then((_) => _loadData()),
                icon: const Icon(Icons.table_chart_rounded),
              ),
              IconButton(
                tooltip: 'Add alarm',
                onPressed: _loading ? null : _addManualAlarm,
                icon: const Icon(Icons.add_rounded),
              ),
            ],
          ),
          body: _loading
              ? const Center(child: CircularProgressIndicator())
              : SafeArea(
                  top: false,
                  child: ListView(
                    padding: const EdgeInsets.fromLTRB(20, 12, 20, 32),
                    children: [
                      Text(
                        'Manage your wake alarms and shift task alarms.',
                        style: TextStyle(
                          color: colors.onSurfaceVariant,
                          fontSize: 14,
                        ),
                      ),
                      const SizedBox(height: 16),
                      if (_manualAlarms.isEmpty && _visibleShifts.isEmpty)
                        GlassContainer(
                          padding: const EdgeInsets.all(24),
                          child: Column(
                            children: [
                              Icon(
                                Icons.alarm_rounded,
                                size: 40,
                                color: colors.primary,
                              ),
                              const SizedBox(height: 10),
                              Text(
                                'No alarms yet',
                                style: TextStyle(
                                  color: colors.onSurface,
                                  fontSize: 18,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                              const SizedBox(height: 6),
                              Text(
                                'Add an anytime alarm or import your shifts.',
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  color: colors.onSurfaceVariant,
                                ),
                              ),
                              const SizedBox(height: 16),
                              FilledButton.icon(
                                onPressed: _addManualAlarm,
                                icon: const Icon(Icons.add),
                                label: const Text('Add alarm'),
                              ),
                            ],
                          ),
                        )
                      else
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
                              final title = category == 'anytime'
                                  ? 'Wake alarms'
                                  : '${category[0].toUpperCase()}${category.substring(1)} task alarms';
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
                                      title,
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
                                              onChanged: (enabled) =>
                                                  _toggleManualAlarm(
                                                    categoryManualAlarms[i],
                                                    enabled,
                                                  ),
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
                  ),
                ),
          floatingActionButton: _loading
              ? null
              : FloatingActionButton(
                  tooltip: 'Add alarm',
                  onPressed: _addManualAlarm,
                  child: const Icon(Icons.add),
                ),
        ),
      ),
    );
  }
}
