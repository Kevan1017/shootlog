import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/database/database.dart';
import '../../core/format.dart';
import '../../core/widgets/app_card.dart';
import '../../core/widgets/app_empty_state.dart';
import '../../core/widgets/app_form_sheet.dart';
import '../../core/widgets/app_toast.dart';
import '../work_logs/cross_night.dart';
import '../work_logs/work_log_providers.dart';
import '../work_logs/work_segment_rows.dart';
import 'daily_report_providers.dart';
import 'day_detail_page.dart';
import 'log_text.dart';

enum _LogMode { day, week, month, year }

class DailyReportListPage extends ConsumerStatefulWidget {
  const DailyReportListPage({super.key});

  @override
  ConsumerState<DailyReportListPage> createState() =>
      _DailyReportListPageState();
}

class _DailyReportListPageState extends ConsumerState<DailyReportListPage> {
  _LogMode _mode = _LogMode.day;
  bool _exporting = false;

  Future<void> _open(DateTime date, {bool readOnly = false}) =>
      Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => DayDetailPage(date: date, readOnly: readOnly),
        ),
      );

  Future<void> _copy(_ReportGroup group) async {
    await Clipboard.setData(
      ClipboardData(text: buildDailyLogText(group.reports)),
    );
    if (!mounted) return;
    showAppToast(context, '已复制到剪贴板', tone: AppToastTone.success);
  }

  Future<void> _export(_ReportGroup group) async {
    final name = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      builder: (_) => _ExportNameSheet(initial: group.label),
    );
    if (name == null || !mounted) return;

    setState(() => _exporting = true);
    try {
      await ref
          .read(logExporterProvider)
          .export(name: name, reports: group.reports);
    } on MissingPluginException catch (error) {
      debugPrint('导出失败（原生插件未注册）: $error');
      if (!mounted) return;
      showAppToast(context, '导出需要重启 App 后生效，请完全关闭再打开');
    } catch (error) {
      debugPrint('导出失败: $error');
      if (!mounted) return;
      showAppToast(
        context,
        kDebugMode ? '导出失败：$error' : '导出失败，请稍后重试',
        tone: AppToastTone.error,
      );
    } finally {
      if (mounted) setState(() => _exporting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final reports =
        ref.watch(dailyReportsProvider).value ?? const <DailyReport>[];
    final logs = ref.watch(allWorkLogsProvider).value ?? const <WorkLog>[];
    final segments =
        ref.watch(allWorkLogSegmentsProvider).value ?? const <WorkLogSegment>[];
    final segmentsByLog = groupSegmentsByLog(segments);
    final today = dayOf(DateTime.now());

    final reportDates = <DateTime, DailyReport>{};
    for (final report in reports) {
      reportDates[dayOf(report.date)] = report;
    }
    final logsByDate = <DateTime, List<WorkLog>>{};
    for (final log in logs) {
      logsByDate.putIfAbsent(dayOf(log.date), () => []).add(log);
    }

    return Scaffold(
      appBar: AppBar(title: const Text('日志')),
      floatingActionButton: FloatingActionButton.extended(
        key: const Key('create_daily_list'),
        heroTag: 'fab_log_list',
        onPressed: () => _open(today),
        icon: const Icon(Icons.edit_outlined),
        label: const Text('写今天'),
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
            child: SegmentedButton<_LogMode>(
              showSelectedIcon: false,
              segments: const [
                ButtonSegment(
                  value: _LogMode.day,
                  label: Text('日', key: Key('log_mode_day')),
                ),
                ButtonSegment(
                  value: _LogMode.week,
                  label: Text('周', key: Key('log_mode_week')),
                ),
                ButtonSegment(
                  value: _LogMode.month,
                  label: Text('月', key: Key('log_mode_month')),
                ),
                ButtonSegment(
                  value: _LogMode.year,
                  label: Text('年', key: Key('log_mode_year')),
                ),
              ],
              selected: {_mode},
              onSelectionChanged: (values) =>
                  setState(() => _mode = values.first),
            ),
          ),
          Expanded(
            child: _mode == _LogMode.day
                ? _dayList(today, reportDates, logsByDate, segmentsByLog)
                : _groupedList(reports),
          ),
        ],
      ),
    );
  }

  Widget _dayList(
    DateTime today,
    Map<DateTime, DailyReport> reportDates,
    Map<DateTime, List<WorkLog>> logsByDate,
    Map<int, List<WorkLogSegment>> segmentsByLog,
  ) {
    final dates = <DateTime>{...reportDates.keys, ...logsByDate.keys}.toList()
      ..sort((a, b) => b.compareTo(a));
    if (dates.isEmpty) return const _EmptyLogs();

    return ListView.separated(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
      itemCount: dates.length,
      separatorBuilder: (_, _) => const SizedBox(height: 10),
      itemBuilder: (context, index) {
        final date = dates[index];
        final dayLogs = logsByDate[date] ?? const <WorkLog>[];
        return _reportCard(
          date: date,
          report: reportDates[date],
          work: dayWorkBreakdown(dayLogs, segmentsByLog),
          today: today,
        );
      },
    );
  }

  Widget _groupedList(List<DailyReport> reports) {
    if (reports.isEmpty) return const _EmptyLogs();
    final groups = _groupReports(reports);
    final today = dayOf(DateTime.now());

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 96),
      children: [
        for (final group in groups) ...[
          _groupHeader(group),
          for (final report in group.reports)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: _reportCard(
                date: dayOf(report.date),
                report: report,
                today: today,
              ),
            ),
        ],
      ],
    );
  }

  Widget _groupHeader(_ReportGroup group) {
    final scheme = Theme.of(context).colorScheme;

    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 12, 0, 6),
      child: Row(
        children: [
          Text(
            group.label,
            style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w500),
          ),
          const SizedBox(width: 8),
          Text(
            '${group.reports.length} 篇',
            style: TextStyle(fontSize: 12, color: scheme.onSurfaceVariant),
          ),
          const Spacer(),
          IconButton(
            key: ValueKey(
              'copy_group_${_mode.name}_${formatDate(group.start)}',
            ),
            tooltip: '复制',
            visualDensity: VisualDensity.compact,
            onPressed: () => _copy(group),
            icon: const Icon(Icons.copy_outlined, size: 18),
          ),
          IconButton(
            key: ValueKey(
              'export_group_${_mode.name}_${formatDate(group.start)}',
            ),
            tooltip: '导出 Word',
            visualDensity: VisualDensity.compact,
            onPressed: _exporting ? null : () => _export(group),
            icon: const Icon(Icons.share_outlined, size: 18),
          ),
        ],
      ),
    );
  }

  Widget _reportCard({
    required DateTime date,
    required DailyReport? report,
    DayWorkBreakdown? work,
    required DateTime today,
  }) {
    final scheme = Theme.of(context).colorScheme;
    final content = report?.content?.trim() ?? '';
    final title = report?.title.trim() ?? '';

    return AppCard(
      key: ValueKey('daily_${formatDate(date)}'),
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text(
                '${formatMonthDay(date)} · ${weekdayLabel(date)}',
                style: const TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w500,
                ),
              ),
              const Spacer(),
              if (date == today)
                Text(
                  '今天',
                  style: TextStyle(
                    fontSize: 11,
                    color: scheme.onSurfaceVariant,
                  ),
                ),
            ],
          ),
          const SizedBox(height: 2),
          SizedBox(
            width: double.infinity,
            child: InkWell(
              key: ValueKey('daily_log_${formatDate(date)}'),
              borderRadius: BorderRadius.circular(8),
              onTap: () => _open(date, readOnly: report != null),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title.isEmpty ? '这天的日报还没写' : title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: title.isEmpty ? 13 : 15,
                        fontWeight: title.isEmpty
                            ? FontWeight.w400
                            : FontWeight.w500,
                        color: title.isEmpty
                            ? scheme.onSurfaceVariant
                            : scheme.onSurface,
                      ),
                    ),
                    if (content.isNotEmpty) ...[
                      const SizedBox(height: 4),
                      Text(
                        content,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 12.5,
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
          if (work != null && work.hasWork) ...[
            const SizedBox(height: 8),
            WorkSegmentSection(breakdown: work),
          ],
        ],
      ),
    );
  }

  List<_ReportGroup> _groupReports(List<DailyReport> reports) {
    final groups = <String, _ReportGroup>{};
    for (final report in reports) {
      final bounds = _boundsOf(dayOf(report.date));
      groups
          .putIfAbsent(
            bounds.key,
            () => _ReportGroup(bounds.start, bounds.end, bounds.label),
          )
          .reports
          .add(report);
    }
    final result = groups.values.toList()
      ..sort((a, b) => b.start.compareTo(a.start));
    for (final group in result) {
      group.reports.sort((a, b) => b.date.compareTo(a.date));
    }
    return result;
  }

  _GroupBounds _boundsOf(DateTime day) {
    switch (_mode) {
      case _LogMode.week:
        final start = day.subtract(Duration(days: day.weekday - 1));
        final end = start.add(const Duration(days: 6));
        return _GroupBounds(
          key: formatDate(start),
          start: start,
          end: end,
          label:
              '${start.year}年${start.month}月${start.day}日–'
              '${end.month}月${end.day}日',
        );
      case _LogMode.month:
        final start = DateTime(day.year, day.month, 1);
        return _GroupBounds(
          key: '${day.year}-${day.month}',
          start: start,
          end: DateTime(day.year, day.month + 1, 0),
          label: '${day.year}年${day.month}月',
        );
      case _LogMode.year:
        return _GroupBounds(
          key: '${day.year}',
          start: DateTime(day.year),
          end: DateTime(day.year, 12, 31),
          label: '${day.year}年',
        );
      case _LogMode.day:
        return _GroupBounds(
          key: formatDate(day),
          start: day,
          end: day,
          label: formatDate(day),
        );
    }
  }
}

class _GroupBounds {
  const _GroupBounds({
    required this.key,
    required this.start,
    required this.end,
    required this.label,
  });

  final String key;
  final DateTime start;
  final DateTime end;
  final String label;
}

class _ReportGroup {
  _ReportGroup(this.start, this.end, this.label);

  final DateTime start;
  final DateTime end;
  final String label;
  final List<DailyReport> reports = [];
}

class _EmptyLogs extends StatelessWidget {
  const _EmptyLogs();

  @override
  Widget build(BuildContext context) {
    return const AppEmptyState(
      icon: Icons.edit_note_outlined,
      title: '还没有记录',
      hint: '点右下角「写今天」开始',
    );
  }
}

class _ExportNameSheet extends StatefulWidget {
  const _ExportNameSheet({required this.initial});

  final String initial;

  @override
  State<_ExportNameSheet> createState() => _ExportNameSheetState();
}

class _ExportNameSheetState extends State<_ExportNameSheet> {
  late final _controller = TextEditingController(text: widget.initial);
  String? _error;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _submit() {
    final value = _controller.text.trim();
    if (value.isEmpty) {
      setState(() => _error = '请输入文档名称');
      return;
    }
    Navigator.of(context).pop(value);
  }

  @override
  Widget build(BuildContext context) {
    return AppFormSheet(
      title: '导出 Word',
      onSave: _submit,
      saving: false,
      error: _error,
      saveKey: const Key('export_confirm'),
      saveLabel: '导出',
      children: [
        TextField(
          key: const Key('export_name'),
          controller: _controller,
          autofocus: true,
          decoration: const InputDecoration(
            labelText: '文档名称',
            suffixText: '.docx',
          ),
          onSubmitted: (_) => _submit(),
        ),
      ],
    );
  }
}
