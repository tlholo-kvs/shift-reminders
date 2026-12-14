import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../models/manual_alarm.dart';
import '../services/alarm_service.dart';

class AlarmTonePicker extends StatelessWidget {
  final String title;
  final String toneId;
  final AlarmService alarmService;
  final ValueChanged<String> onChanged;

  const AlarmTonePicker({
    super.key,
    required this.title,
    required this.toneId,
    required this.alarmService,
    required this.onChanged,
  });

  Future<void> _chooseTone(BuildContext context) async {
    final selectedToneId = await showDialog<String>(
      context: context,
      barrierDismissible: false,
      builder: (context) =>
          _AlarmToneDialog(selectedToneId: toneId, alarmService: alarmService),
    );
    if (selectedToneId != null) onChanged(selectedToneId);
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return ListTile(
      leading: Icon(Icons.music_note_outlined, color: colors.onSurfaceVariant),
      title: Text(title),
      subtitle: Text(AlarmTone.find(toneId).name),
      trailing: Icon(Icons.chevron_right, color: colors.onSurfaceVariant),
      onTap: () => _chooseTone(context),
    );
  }
}

class _AlarmToneDialog extends StatefulWidget {
  final String selectedToneId;
  final AlarmService alarmService;

  const _AlarmToneDialog({
    required this.selectedToneId,
    required this.alarmService,
  });

  @override
  State<_AlarmToneDialog> createState() => _AlarmToneDialogState();
}

class _AlarmToneDialogState extends State<_AlarmToneDialog> {
  String? _previewingToneId;
  String? _errorMessage;
  Timer? _previewTimer;

  @override
  void dispose() {
    _previewTimer?.cancel();
    if (_previewingToneId != null) {
      unawaited(widget.alarmService.stopAlarmTonePreview());
    }
    super.dispose();
  }

  Future<void> _togglePreview(String toneId) async {
    _previewTimer?.cancel();
    setState(() => _errorMessage = null);

    if (_previewingToneId == toneId) {
      await _stopPreview();
      return;
    }

    if (_previewingToneId != null) {
      await _stopPreview();
      if (_errorMessage != null) return;
    }

    try {
      await widget.alarmService.previewAlarmTone(toneId);
      if (!mounted) return;
      setState(() => _previewingToneId = toneId);
      _previewTimer = Timer(const Duration(seconds: 15), () {
        if (mounted && _previewingToneId == toneId) {
          setState(() => _previewingToneId = null);
        }
      });
    } on PlatformException catch (error) {
      if (!mounted) return;
      setState(() {
        _errorMessage =
            'Could not play this preview: ${error.message ?? error.code}';
      });
    } on MissingPluginException {
      if (!mounted) return;
      setState(
        () => _errorMessage =
            'Alarm tone preview is not available on this device.',
      );
    } on UnsupportedError catch (error) {
      if (!mounted) return;
      setState(() => _errorMessage = error.message);
    }
  }

  Future<bool> _stopPreview() async {
    _previewTimer?.cancel();
    try {
      await widget.alarmService.stopAlarmTonePreview();
      if (mounted) setState(() => _previewingToneId = null);
      return true;
    } on PlatformException catch (error) {
      if (!mounted) return false;
      setState(() {
        _errorMessage =
            'Could not stop the preview: ${error.message ?? error.code}';
      });
      return false;
    } on MissingPluginException {
      if (!mounted) return false;
      setState(
        () => _errorMessage =
            'Alarm tone preview is not available on this device.',
      );
      return false;
    }
  }

  Future<void> _selectTone(String toneId) async {
    if (_previewingToneId != null && !await _stopPreview()) return;
    if (!mounted) return;
    Navigator.of(context).pop(toneId);
  }

  Future<void> _close() async {
    if (_previewingToneId != null && !await _stopPreview()) return;
    if (!mounted) return;
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return AlertDialog(
      title: const Text('Choose alarm tone'),
      content: SizedBox(
        width: double.maxFinite,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              widget.alarmService.supportsTonePreview
                  ? 'Preview a tone, then tap it to choose.'
                  : 'Tone previews are currently available on Android.',
              style: TextStyle(color: colors.onSurfaceVariant),
            ),
            const SizedBox(height: 8),
            ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 360),
              child: ListView(
                shrinkWrap: true,
                children: [
                  for (final tone in AlarmTone.tones)
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      title: Text(tone.name),
                      selected: tone.id == widget.selectedToneId,
                      trailing: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (tone.id == widget.selectedToneId)
                            Icon(Icons.check, color: colors.primary),
                          IconButton(
                            tooltip: _previewingToneId == tone.id
                                ? 'Stop preview'
                                : 'Preview ${tone.name}',
                            onPressed: widget.alarmService.supportsTonePreview
                                ? () => _togglePreview(tone.id)
                                : null,
                            icon: Icon(
                              _previewingToneId == tone.id
                                  ? Icons.stop_circle_outlined
                                  : Icons.play_circle_outline,
                            ),
                          ),
                        ],
                      ),
                      onTap: () => _selectTone(tone.id),
                    ),
                ],
              ),
            ),
            if (_errorMessage != null) ...[
              const SizedBox(height: 8),
              Text(_errorMessage!, style: TextStyle(color: colors.error)),
            ],
          ],
        ),
      ),
      actions: [TextButton(onPressed: _close, child: const Text('Cancel'))],
    );
  }
}
