import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:speech_to_text/speech_recognition_result.dart';
import 'package:speech_to_text/speech_to_text.dart' as stt;

import '../models/manual_alarm.dart';
import '../services/assistant_service.dart';

final _speechRecognizer = _SpeechRecognizer();

class VoiceAssistantDialog extends StatefulWidget {
  final List<ManualAlarm> alarms;
  final Future<void> Function(AssistantProposal proposal) onApply;

  const VoiceAssistantDialog({
    super.key,
    required this.alarms,
    required this.onApply,
  });

  @override
  State<VoiceAssistantDialog> createState() => _VoiceAssistantDialogState();
}

class _VoiceAssistantDialogState extends State<VoiceAssistantDialog> {
  final AssistantService _assistant = AssistantService();
  final TextEditingController _transcriptController = TextEditingController();
  bool _speechAvailable = false;
  bool _isListening = false;
  bool _isLoading = false;
  bool _isApplying = false;
  String? _error;
  String? _clarificationContext;
  AssistantProposal? _proposal;

  @override
  void initState() {
    super.initState();
    _speechRecognizer.listening.addListener(_onSpeechStateChanged);
    _speechRecognizer.error.addListener(_onSpeechStateChanged);
    _initializeSpeech();
  }

  @override
  void dispose() {
    _speechRecognizer.listening.removeListener(_onSpeechStateChanged);
    _speechRecognizer.error.removeListener(_onSpeechStateChanged);
    _transcriptController.dispose();
    _speechRecognizer.speech.cancel();
    _assistant.dispose();
    super.dispose();
  }

  Future<void> _initializeSpeech() async {
    try {
      final available = await _speechRecognizer.initialize();
      if (mounted) setState(() => _speechAvailable = available);
    } catch (error) {
      if (mounted) {
        setState(() => _error = 'Speech recognition could not start: $error');
      }
    }
  }

  void _onSpeechStateChanged() {
    if (!mounted) return;
    setState(() {
      _isListening = _speechRecognizer.listening.value;
      _error = _speechRecognizer.error.value;
    });
  }

  Future<void> _toggleListening() async {
    _speechRecognizer.error.value = null;
    setState(() => _error = null);
    if (_isListening) {
      await _speechRecognizer.speech.stop();
      return;
    }
    if (!_speechAvailable) {
      setState(() {
        _error =
            'Speech recognition is unavailable. You can type your command instead.';
      });
      return;
    }
    try {
      await _speechRecognizer.speech.listen(
        onResult: _onSpeechResult,
        listenFor: const Duration(seconds: 20),
        pauseFor: const Duration(seconds: 4),
      );
      if (mounted) {
        setState(() => _isListening = _speechRecognizer.speech.isListening);
      }
    } catch (error) {
      if (mounted) {
        setState(() => _error = 'Speech recognition failed: $error');
      }
    }
  }

  void _onSpeechResult(SpeechRecognitionResult result) {
    if (!mounted) return;
    _transcriptController.value = TextEditingValue(
      text: result.recognizedWords,
      selection: TextSelection.collapsed(
        offset: result.recognizedWords.length,
      ),
    );
    if (result.finalResult) {
      setState(() => _isListening = false);
    }
  }

  Future<void> _interpret() async {
    final transcript = _transcriptController.text.trim();
    if (transcript.isEmpty || _isLoading) return;

    FocusScope.of(context).unfocus();
    setState(() {
      _isLoading = true;
      _error = null;
      _proposal = null;
    });
    try {
      final proposal = await _assistant.interpret(
        transcript: transcript,
        alarms: widget.alarms,
        clarificationContext: _clarificationContext,
      );
      if (!mounted) return;
      const actions = {'list', 'create', 'update', 'delete', 'clarify'};
      if (!actions.contains(proposal.action)) {
        throw const AssistantServiceException(
          'The assistant returned an unsupported action.',
        );
      }
      if (proposal.action == 'update' || proposal.action == 'delete') {
        final exists = widget.alarms.any(
          (alarm) => alarm.id == proposal.alarmId,
        );
        if (!exists) {
          throw const AssistantServiceException(
            'The assistant could not match that command to an existing alarm.',
          );
        }
      }
      _validateProposal(proposal);
      if (proposal.action == 'clarify') {
        final context = [
          if (_clarificationContext != null) _clarificationContext!,
          'User request: $transcript',
          'Assistant clarification: ${proposal.message}',
        ].join('\n');
        _clarificationContext = context.length <= 1_000
            ? context
            : context.substring(context.length - 1_000);
      } else {
        _clarificationContext = null;
      }
      setState(() => _proposal = proposal);
    } catch (error) {
      if (mounted) setState(() => _error = error.toString());
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  void _validateProposal(AssistantProposal proposal) {
    final weekdays = proposal.weekdays;
    if (weekdays != null && weekdays.any((day) => day < 1 || day > 7)) {
      throw const AssistantServiceException(
        'The assistant returned invalid repeat days. Please rephrase the command.',
      );
    }
    if (proposal.hour != null && (proposal.hour! < 0 || proposal.hour! > 23)) {
      throw const AssistantServiceException(
        'The assistant returned an invalid hour.',
      );
    }
    if (proposal.minute != null &&
        (proposal.minute! < 0 || proposal.minute! > 59)) {
      throw const AssistantServiceException(
        'The assistant returned an invalid minute.',
      );
    }
    if (proposal.action == 'create' &&
        (proposal.hour == null || proposal.minute == null)) {
      throw const AssistantServiceException(
        'The assistant needs more information to create that alarm.',
      );
    }
    if (proposal.action == 'create' && proposal.weekdays == null) {
      throw const AssistantServiceException(
        'The assistant needs to know whether this alarm repeats.',
      );
    }
    if (proposal.action == 'create' &&
        proposal.weekdays!.isEmpty &&
        proposal.scheduledDate == null) {
      throw const AssistantServiceException(
        'The assistant needs a date for this one-time alarm.',
      );
    }
    if (proposal.action == 'create' &&
        (proposal.label == null ||
            proposal.label!.trim().isEmpty ||
            proposal.label!.trim().length > 60)) {
      throw const AssistantServiceException(
        'The assistant needs a valid alarm label.',
      );
    }
    if (proposal.label != null &&
        (proposal.label!.trim().isEmpty ||
            proposal.label!.trim().length > 60)) {
      throw const AssistantServiceException(
        'The assistant returned an invalid alarm label.',
      );
    }
    if (proposal.action == 'update' &&
        proposal.weekdays?.isEmpty == true &&
        proposal.scheduledDate == null) {
      final existing = widget.alarms
          .where((alarm) => alarm.id == proposal.alarmId)
          .firstOrNull;
      if (existing != null && existing.weekdays.isNotEmpty) {
        throw const AssistantServiceException(
          'The assistant needs a date to change this to a one-time alarm.',
        );
      }
    }
    if (proposal.toneId != null &&
        !AlarmTone.tones.any((tone) => tone.id == proposal.toneId)) {
      throw const AssistantServiceException(
        'The assistant returned an unavailable alarm sound.',
      );
    }
    if (proposal.action == 'update' &&
        proposal.label == null &&
        proposal.hour == null &&
        proposal.minute == null &&
        proposal.weekdays == null &&
        proposal.scheduledDate == null &&
        proposal.enabled == null &&
        proposal.toneId == null) {
      throw const AssistantServiceException(
        'The assistant did not identify a change to make.',
      );
    }
  }

  Future<void> _apply() async {
    final proposal = _proposal;
    if (proposal == null || _isApplying) return;
    setState(() {
      _isApplying = true;
      _error = null;
    });
    try {
      await widget.onApply(proposal);
      if (mounted) Navigator.of(context).pop();
    } catch (error) {
      if (mounted) setState(() => _error = error.toString());
    } finally {
      if (mounted) setState(() => _isApplying = false);
    }
  }

  String _alarmDetails(ManualAlarm alarm) {
    final time =
        '${alarm.time.hour.toString().padLeft(2, '0')}:'
        '${alarm.time.minute.toString().padLeft(2, '0')}';
    final repeat = alarm.weekdays.isEmpty
        ? 'Once · ${DateFormat('EEE d MMM').format(alarm.scheduledDate ?? DateTime.now())}'
        : alarm.weekdays
              .toList()
              .sorted()
              .map(
                (day) =>
                    ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'][day - 1],
              )
              .join(', ');
    final tone = AlarmTone.find(alarm.toneId).name;
    final state = alarm.enabled ? 'enabled' : 'disabled';
    return '${alarm.label} at $time · $repeat · $state · $tone';
  }

  String _proposalDetails(AssistantProposal proposal) {
    if (proposal.action == 'list') {
      if (widget.alarms.isEmpty) return 'You have no manual alarms yet.';
      return widget.alarms.map(_alarmDetails).join('\n');
    }
    if (proposal.action == 'create') {
      final time =
          '${(proposal.hour ?? 0).toString().padLeft(2, '0')}:'
          '${(proposal.minute ?? 0).toString().padLeft(2, '0')}';
      final days = proposal.weekdays ?? const <int>{};
      final repeat = days.isEmpty
          ? 'Once · ${proposal.scheduledDate == null ? 'date not set' : DateFormat('EEE d MMM').format(proposal.scheduledDate!)}'
          : days
                .toList()
                .sorted()
                .map(
                  (day) =>
                      ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'][day - 1],
                )
                .join(', ');
      final tone = AlarmTone.find(
        proposal.toneId ?? AlarmTone.tones.first.id,
      ).name;
      final state = (proposal.enabled ?? true) ? 'enabled' : 'disabled';
      return '${proposal.label ?? 'Alarm'} at $time · $repeat · $state · $tone';
    }
    final existing = widget.alarms
        .where((alarm) => alarm.id == proposal.alarmId)
        .firstOrNull;
    if (existing == null) return proposal.message;
    if (proposal.action == 'delete') return _alarmDetails(existing);
    final updated = existing.copyWith(
      label: proposal.label,
      time: proposal.hour == null && proposal.minute == null
          ? null
          : TimeOfDay(
              hour: proposal.hour ?? existing.time.hour,
              minute: proposal.minute ?? existing.time.minute,
            ),
      weekdays: proposal.weekdays,
      scheduledDate: proposal.scheduledDate,
      clearScheduledDate:
          proposal.weekdays?.isNotEmpty == true &&
          existing.scheduledDate != null,
      enabled: proposal.enabled,
      toneId: proposal.toneId,
    );
    return '${_alarmDetails(existing)}\n→ ${_alarmDetails(updated)}';
  }

  bool get _requiresConfirmation =>
      _proposal != null &&
      const {'create', 'update', 'delete'}.contains(_proposal!.action);

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final proposal = _proposal;

    return AlertDialog(
      title: const Text('Voice assistant'),
      content: SizedBox(
        width: 420,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                _isListening
                    ? 'Listening…'
                    : 'Ask about your manual alarms or request a change.',
                style: TextStyle(color: colors.onSurfaceVariant),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _transcriptController,
                minLines: 1,
                maxLines: 3,
                textInputAction: TextInputAction.send,
                onSubmitted: (_) => _interpret(),
                decoration: InputDecoration(
                  hintText: 'e.g. Set a weekday alarm for 6:30',
                  border: const OutlineInputBorder(),
                  suffixIcon: IconButton(
                    tooltip: _isListening ? 'Stop listening' : 'Speak',
                    onPressed: _isLoading ? null : _toggleListening,
                    icon: Icon(
                      _isListening ? Icons.stop_circle : Icons.mic_none,
                      color: _isListening ? colors.error : colors.primary,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 8),
              Align(
                alignment: Alignment.centerRight,
                child: FilledButton.icon(
                  onPressed: _isLoading ? null : _interpret,
                  icon: _isLoading
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.auto_awesome),
                  label: Text(_isLoading ? 'Thinking…' : 'Interpret command'),
                ),
              ),
              if (proposal != null) ...[
                const SizedBox(height: 12),
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: colors.surfaceContainerHighest,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        proposal.action == 'list'
                            ? 'Your manual alarms'
                            : proposal.message,
                        style: TextStyle(
                          color: colors.onSurface,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      if (proposal.action != 'clarify' &&
                          proposal.action != 'list') ...[
                        const SizedBox(height: 8),
                        Text(
                          _proposalDetails(proposal),
                          style: TextStyle(color: colors.onSurfaceVariant),
                        ),
                      ],
                      if (proposal.action == 'list') ...[
                        const SizedBox(height: 8),
                        Text(
                          _proposalDetails(proposal),
                          style: TextStyle(color: colors.onSurfaceVariant),
                        ),
                      ],
                    ],
                  ),
                ),
              ],
              if (_error != null) ...[
                const SizedBox(height: 12),
                Text(
                  _error!,
                  style: TextStyle(color: colors.error),
                ),
              ],
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: _isApplying ? null : () => Navigator.of(context).pop(),
          child: Text(_requiresConfirmation ? 'Cancel' : 'Close'),
        ),
        if (_requiresConfirmation)
          FilledButton(
            onPressed: _isApplying ? null : _apply,
            child: Text(_isApplying ? 'Applying…' : 'Confirm change'),
          ),
      ],
    );
  }
}

class _SpeechRecognizer {
  final stt.SpeechToText speech = stt.SpeechToText();
  final ValueNotifier<bool> listening = ValueNotifier(false);
  final ValueNotifier<String?> error = ValueNotifier(null);

  bool _initialized = false;
  bool _available = false;

  Future<bool> initialize() async {
    if (_initialized) return _available;
    _available = await speech.initialize(
      onStatus: (status) => listening.value = status == 'listening',
      onError: (error) {
        listening.value = false;
        this.error.value = error.errorMsg;
      },
    );
    _initialized = true;
    return _available;
  }
}

extension on List<int> {
  List<int> sorted() => [...this]..sort();
}

extension on Iterable<ManualAlarm> {
  ManualAlarm? get firstOrNull {
    final iterator = this.iterator;
    return iterator.moveNext() ? iterator.current : null;
  }
}
