import 'dart:convert';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:excel_community/excel_community.dart';
import 'package:go_router/go_router.dart';
import 'package:http/http.dart' as http;
import 'package:intl/intl.dart';
import '../models/shift.dart';
import '../services/alarm_service.dart';
import '../services/csv_parser.dart';
import '../services/storage_service.dart';

class ImportScreen extends StatefulWidget {
  final StorageService storageService;
  final AlarmService alarmService;

  const ImportScreen({
    super.key,
    required this.storageService,
    required this.alarmService,
  });

  @override
  State<ImportScreen> createState() => _ImportScreenState();
}

class _ImportScreenState extends State<ImportScreen> {
  List<Shift> _parsedShifts = [];
  bool _hasParsed = false;
  bool _scheduling = false;
  bool _loadingLink = false;
  bool _clearingSavedData = false;
  final TextEditingController _linkController = TextEditingController();

  @override
  void dispose() {
    _linkController.dispose();
    super.dispose();
  }

  Future<void> _pickFile() async {
    try {
      final result = await FilePicker.platform.pickFiles(
        type: FileType.custom,
        allowedExtensions: ['csv', 'xls', 'xlsx'],
        withData: true,
      );
      if (result == null || result.files.isEmpty) return;

      final bytes = result.files.first.bytes;
      if (bytes == null) {
        _showError('Could not read file bytes.');
        return;
      }

      final fileName = result.files.first.name.toLowerCase();
      final shifts = _parseBytes(bytes, fileName);
      _setParsedShifts(shifts);
      if (shifts.isEmpty) {
        _showError(
          'No dated shift rows found. Import a roster with a date and a '
          'recognized shift type, such as "Tuesday;15-Dec-26;Middle Shift WFH".',
        );
      }
    } catch (e) {
      _showError('Could not parse file — check the format');
    }
  }

  Future<void> _importFromLink() async {
    final text = _linkController.text.trim();
    if (text.isEmpty) {
      _showError('Enter an Excel or CSV link');
      return;
    }

    setState(() => _loadingLink = true);
    try {
      final uri = Uri.parse(text);
      if (!uri.hasScheme || (!uri.isScheme('http') && !uri.isScheme('https'))) {
        throw const FormatException('Invalid web link');
      }

      Object? lastError;
      http.Response? response;
      for (final candidate in _downloadCandidates(uri)) {
        try {
          final candidateResponse = await http.get(candidate);
          if (candidateResponse.statusCode >= 200 &&
              candidateResponse.statusCode < 300 &&
              candidateResponse.bodyBytes.isNotEmpty) {
            response = candidateResponse;
            break;
          }
          lastError = 'Download failed (${candidateResponse.statusCode})';
        } catch (e) {
          lastError = e;
        }
      }
      if (response == null) {
        throw Exception(lastError ?? 'Download failed');
      }

      final contentDisposition =
          response.headers['content-disposition']?.toLowerCase() ?? '';
      final contentType = response.headers['content-type']?.toLowerCase() ?? '';
      final fileName = contentDisposition.contains('.xlsx')
          ? 'alarms.xlsx'
          : contentDisposition.contains('.xls')
          ? 'alarms.xls'
          : contentDisposition.contains('.csv')
          ? 'alarms.csv'
          : contentType.contains('spreadsheet') ||
                contentType.contains('excel') ||
                contentType.contains('officedocument')
          ? 'alarms.xlsx'
          : uri.path.toLowerCase();
      final shifts = _parseBytes(response.bodyBytes, fileName);
      _setParsedShifts(shifts);
      if (shifts.isEmpty) {
        throw Exception(
          'No dated shift rows found. Check that the file contains a date '
          'and a recognized shift type.',
        );
      }
    } catch (e) {
      final message = e.toString().replaceFirst('Exception: ', '');
      _showError(message);
    } finally {
      if (mounted) setState(() => _loadingLink = false);
    }
  }

  List<Uri> _downloadCandidates(Uri uri) {
    if (uri.host == 'docs.google.com' &&
        uri.path.contains('/spreadsheets/d/')) {
      final idMatch = RegExp(r'/spreadsheets/d/([^/]+)').firstMatch(uri.path);
      if (idMatch != null) {
        return [
          Uri.parse(
            'https://docs.google.com/spreadsheets/d/${idMatch.group(1)}/export?format=xlsx',
          ),
          uri,
        ];
      }
    }

    if (uri.host.endsWith('sharepoint.com')) {
      final candidates = <Uri>[];
      final layoutIndex = uri.path.indexOf('/_layouts/15/Doc.aspx');
      if (layoutIndex > 0) {
        final directPath = uri.path.substring(0, layoutIndex);
        candidates.add(
          Uri(
            scheme: uri.scheme,
            host: uri.host,
            path: directPath,
            queryParameters: const {'download': '1'},
          ),
        );

        final fileName = uri.queryParameters['file'];
        final personalIndex = uri.path.indexOf('/personal/');
        if (personalIndex >= 0 && fileName != null) {
          final personalPath = uri.path.substring(personalIndex, layoutIndex);
          for (final folder in ['Documents', 'Shared Documents']) {
            final sourceUrl =
                '${uri.scheme}://${uri.host}$personalPath/$folder/${Uri.decodeComponent(fileName)}';
            candidates.add(
              Uri(
                scheme: uri.scheme,
                host: uri.host,
                path: '$personalPath/_layouts/15/download.aspx',
                queryParameters: {'SourceUrl': sourceUrl},
              ),
            );
          }
        }
      }
      candidates.add(Uri.parse('${uri.toString()}&download=1'));
      candidates.add(uri);
      return candidates;
    }

    final candidates = <Uri>[uri];
    if (!uri.queryParameters.containsKey('download')) {
      candidates.insert(
        0,
        Uri(
          scheme: uri.scheme,
          host: uri.host,
          path: uri.path,
          queryParameters: {...uri.queryParameters, 'download': '1'},
        ),
      );
    }
    return candidates;
  }

  List<Shift> _parseBytes(List<int> bytes, String fileName) {
    if (fileName.endsWith('.xlsx') ||
        fileName.endsWith('.xls') ||
        (bytes.length >= 4 &&
            bytes[0] == 0x50 &&
            bytes[1] == 0x4B &&
            bytes[2] == 0x03 &&
            bytes[3] == 0x04)) {
      return _parseExcel(bytes);
    }

    final csvContent = utf8.decode(bytes);
    return CsvParser.parseCsv(csvContent);
  }

  List<Shift> _parseExcel(List<int> bytes) {
    final excel = Excel.decodeBytes(bytes);
    final shifts = <Shift>[];

    for (final table in excel.tables.values) {
      final rows = table.rows
          .map(
            (row) => row.map((cell) {
              final value = cell?.value;
              return _dateFromCell(value) ?? _cellText(value);
            }).toList(),
          )
          .toList();
      shifts.addAll(CsvParser.parseRows(rows));
    }
    return shifts;
  }

  DateTime? _dateFromCell(CellValue? value) {
    if (value is DateCellValue) {
      return value.asDateTimeLocal();
    }
    if (value is DateTimeCellValue) {
      return value.asDateTimeLocal();
    }

    final text = _cellText(value);
    if (text.isEmpty) return null;

    for (final pattern in const [
      'dd-MMM-yy',
      'dd-MMM-yyyy',
      'yyyy-MM-dd',
      'dd/MM/yyyy',
      'd/M/yyyy',
    ]) {
      final date = DateFormat(pattern).tryParseStrict(text);
      if (date != null) return date;
    }

    return DateTime.tryParse(text);
  }

  String _cellText(CellValue? value) {
    if (value == null) return '';
    if (value is TextCellValue) return value.value.text?.trim() ?? '';
    if (value is IntCellValue) return value.value.toString();
    if (value is DoubleCellValue) return value.value.toString();
    if (value is FormulaCellValue) {
      return _cellText(value.cachedValue);
    }
    return value.toString().trim();
  }

  void _setParsedShifts(List<Shift> shifts) {
    if (!mounted) return;
    setState(() {
      _parsedShifts = shifts;
      _hasParsed = true;
    });
  }

  Future<void> _confirmAndSchedule() async {
    if (_parsedShifts.isEmpty) {
      _showError('There are no shifts to schedule.');
      return;
    }
    setState(() => _scheduling = true);
    try {
      final rules = await widget.storageService.loadRules();
      final nightBefore = await widget.storageService.loadNightBefore();
      final toneId = await widget.storageService.loadAlarmTone();
      final previouslyScheduledShifts = await widget.storageService
          .loadShifts();
      await widget.alarmService.scheduleAll(
        _parsedShifts,
        rules,
        nightBefore,
        toneId: toneId,
        previouslyScheduledShifts: previouslyScheduledShifts,
      );
      await widget.storageService.saveShifts(_parsedShifts);

      if (mounted) {
        context.go(
          '/',
          extra: {'importSuccess': true, 'count': _parsedShifts.length},
        );
      }
    } catch (e) {
      setState(() => _scheduling = false);
      _showError('Failed to schedule alarms: $e');
    }
  }

  Future<void> _clearSavedExcelData() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Delete saved Excel information?'),
        content: const Text(
          'This removes the imported shift schedule and cancels its shift '
          'alarms. Manual alarms, settings, and Day Calendar tasks will remain.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Keep data'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    setState(() => _clearingSavedData = true);
    try {
      final savedShifts = await widget.storageService.loadShifts();
      await widget.alarmService.cancelShiftAlarms(savedShifts);
      await widget.storageService.clearShifts();
      if (!mounted) return;
      setState(() => _clearingSavedData = false);
      _showMessage('Saved Excel schedule and its shift alarms were deleted.');
    } catch (error) {
      if (!mounted) return;
      setState(() => _clearingSavedData = false);
      _showError('Could not delete the saved Excel schedule: $error');
    }
  }

  void _showError(String message) {
    _showMessage(message);
  }

  void _showMessage(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          onPressed: _scheduling ? null : () => context.go('/'),
          icon: const Icon(Icons.arrow_back_rounded),
          tooltip: 'Back',
        ),
        leadingWidth: 56,
        title: const Text(
          'Import Alarms',
          style: TextStyle(fontWeight: FontWeight.w800),
        ),
      ),
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, constraints) {
            return Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 480),
                child: SingleChildScrollView(
                  keyboardDismissBehavior:
                      ScrollViewKeyboardDismissBehavior.onDrag,
                  padding: const EdgeInsets.fromLTRB(24, 16, 24, 24),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 20,
                          vertical: 28,
                        ),
                        decoration: BoxDecoration(
                          color: colors.surface,
                          borderRadius: BorderRadius.circular(22),
                        ),
                        child: Column(
                          children: [
                            Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Container(
                                  width: 58,
                                  height: 58,
                                  alignment: Alignment.center,
                                  decoration: BoxDecoration(
                                    color: colors.surfaceContainer,
                                    borderRadius: BorderRadius.circular(10),
                                  ),
                                  child: Text(
                                    'XLS',
                                    style: TextStyle(
                                      color: colors.primary,
                                      fontWeight: FontWeight.w900,
                                    ),
                                  ),
                                ),
                                Padding(
                                  padding: EdgeInsets.symmetric(horizontal: 12),
                                  child: Icon(
                                    Icons.sync_alt,
                                    color: colors.primary,
                                    size: 34,
                                  ),
                                ),
                                Container(
                                  width: 58,
                                  height: 58,
                                  alignment: Alignment.center,
                                  decoration: BoxDecoration(
                                    color: colors.primary,
                                    borderRadius: BorderRadius.circular(10),
                                  ),
                                  child: Icon(
                                    Icons.schedule,
                                    color: colors.onPrimary,
                                    size: 30,
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 16),
                            Text(
                              'Import from File',
                              style: TextStyle(
                                color: colors.onSurface,
                                fontSize: 16,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                            const SizedBox(height: 6),
                            Text(
                              'Import a dated shift roster, one shift per row. '
                              'Use a date and a shift type, for example '
                              '"Tuesday;15-Dec-26;Middle Shift WFH". '
                              'Comma, semicolon, and tab-separated CSV files '
                              'are supported.',
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                color: colors.onSurfaceVariant,
                                fontSize: 12,
                              ),
                            ),
                            const SizedBox(height: 18),
                            SizedBox(
                              width: double.infinity,
                              height: 48,
                              child: FilledButton.icon(
                                icon: const Icon(Icons.cloud_upload_outlined),
                                label: const Text(
                                  'Choose File',
                                  style: TextStyle(fontWeight: FontWeight.w800),
                                ),
                                style: FilledButton.styleFrom(
                                  backgroundColor: colors.primary,
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(14),
                                  ),
                                ),
                                onPressed: _scheduling ? null : _pickFile,
                              ),
                            ),
                            const SizedBox(height: 10),
                            SizedBox(
                              width: double.infinity,
                              height: 46,
                              child: OutlinedButton.icon(
                                icon: const Icon(Icons.view_week_outlined),
                                label: const Text('Import Weekly Schedule'),
                                onPressed: _scheduling
                                    ? null
                                    : () => context.push('/import/weekly'),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 16),
                      const SizedBox(height: 18),
                      Center(
                        child: Text(
                          'or',
                          style: TextStyle(
                            color: colors.onSurfaceVariant,
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                      const SizedBox(height: 8),
                      TextField(
                        controller: _linkController,
                        enabled: !_scheduling && !_loadingLink,
                        keyboardType: TextInputType.url,
                        textInputAction: TextInputAction.go,
                        decoration: const InputDecoration(
                          labelText: 'Excel or CSV link',
                          hintText: 'https://example.com/shifts.xlsx',
                          border: OutlineInputBorder(),
                        ),
                        onSubmitted: (_) => _importFromLink(),
                      ),
                      const SizedBox(height: 8),
                      OutlinedButton.icon(
                        icon: _loadingLink
                            ? const SizedBox(
                                height: 18,
                                width: 18,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                ),
                              )
                            : const Icon(Icons.link),
                        label: const Text(
                          'Import from Excel Link',
                          style: TextStyle(fontWeight: FontWeight.w800),
                        ),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: colors.primary,
                          side: BorderSide(color: colors.primary),
                          minimumSize: const Size.fromHeight(48),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14),
                          ),
                        ),
                        onPressed: _scheduling || _loadingLink
                            ? null
                            : _importFromLink,
                      ),
                      const SizedBox(height: 12),
                      OutlinedButton.icon(
                        icon: _clearingSavedData
                            ? const SizedBox(
                                width: 18,
                                height: 18,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                ),
                              )
                            : const Icon(Icons.delete_outline),
                        label: const Text('Clear saved Excel information'),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: colors.error,
                          side: BorderSide(color: colors.error),
                          minimumSize: const Size.fromHeight(48),
                        ),
                        onPressed:
                            _scheduling || _loadingLink || _clearingSavedData
                            ? null
                            : _clearSavedExcelData,
                      ),
                      if (_hasParsed) ...[
                        const SizedBox(height: 16),
                        if (_parsedShifts.isEmpty)
                          Text(
                            'No dated shifts were found. A weekly activity '
                            'plan is different from a dated shift roster.',
                            style: TextStyle(color: colors.error),
                          )
                        else ...[
                          Text(
                            '${_parsedShifts.length} shift(s) found',
                            style: Theme.of(context).textTheme.titleMedium,
                          ),
                          const SizedBox(height: 8),
                          ConstrainedBox(
                            constraints: const BoxConstraints(maxHeight: 220),
                            child: ListView.builder(
                              shrinkWrap: true,
                              itemCount: _parsedShifts.length,
                              itemBuilder: (context, index) {
                                final shift = _parsedShifts[index];
                                return ListTile(
                                  dense: true,
                                  leading: const Icon(Icons.schedule),
                                  title: Text(
                                    DateFormat(
                                      'EEE d MMM yyyy',
                                    ).format(shift.date),
                                  ),
                                  subtitle: Text(shift.type.displayName),
                                );
                              },
                            ),
                          ),
                          const SizedBox(height: 16),
                          FilledButton(
                            onPressed: _scheduling ? null : _confirmAndSchedule,
                            style: FilledButton.styleFrom(
                              backgroundColor: colors.primary,
                              minimumSize: const Size.fromHeight(48),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(14),
                              ),
                            ),
                            child: _scheduling
                                ? const SizedBox(
                                    height: 20,
                                    width: 20,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                    ),
                                  )
                                : const Text('Confirm & Schedule Alarms'),
                          ),
                        ],
                      ],
                    ],
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}
