import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/database/database.dart';
import '../../core/database/enums.dart';
import '../../core/format.dart';
import '../../core/labels.dart';
import '../../core/space_color.dart';
import '../../core/theme.dart';
import '../../core/widgets/app_card.dart';
import '../../core/widgets/app_form_sheet.dart';
import '../../core/widgets/app_toast.dart';
import '../backup/backup_page.dart';
import '../daily_reports/daily_calendar.dart';
import '../daily_reports/day_detail_page.dart';
import '../daily_reports/daily_report_list_page.dart';
import '../daily_reports/daily_report_providers.dart';
import '../data_overview/data_overview_providers.dart';
import '../income_records/income_record_providers.dart';
import '../projects/project_detail_page.dart';
import '../projects/project_providers.dart';
import '../projects/project_schedule.dart';
import '../search/search_page.dart';
import '../spaces/space_providers.dart';
import '../stats/stats_page.dart';
import '../todos/todo_providers.dart';
import '../work_logs/cross_night.dart';
import '../work_logs/work_log_providers.dart';
import '../work_logs/work_segment_rows.dart';
import 'home_overview.dart';
import 'home_overview_providers.dart';
import 'home_shortcuts.dart';

class HomePage extends ConsumerStatefulWidget {
  const HomePage({super.key});

  @override
  ConsumerState<HomePage> createState() => _HomePageState();
}

class _HomePageState extends ConsumerState<HomePage> {
  late DateTime _now;
  late DateTime _selected;
  DateTime? _viewedMonth;
  Timer? _clock;
  final GlobalKey _selectedCardKey = GlobalKey();

  @override
  void initState() {
    super.initState();
    _now = DateTime.now();
    _selected = dayOf(_now);
    _clock = Timer.periodic(const Duration(seconds: 30), (_) {
      if (mounted) setState(() => _now = DateTime.now());
    });
  }

  @override
  void dispose() {
    _clock?.cancel();
    super.dispose();
  }

  Future<void> _openDay(DateTime date, {bool readOnly = false}) =>
      Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => DayDetailPage(date: date, readOnly: readOnly),
        ),
      );

  void _openProject(Project project) => Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (_) => ProjectDetailPage(projectId: project.id),
    ),
  );

  void _openProjectSection(int section) {
    ref.read(projectHubSectionProvider.notifier).select(section);
    shellTabRequest.value = 1;
  }

  void _openUnreceivedIncomes() {
    ref.read(incomeUnreceivedOnlyProvider.notifier).setEnabled(true);
    _openProjectSection(1);
  }

  void _openTodosTab() => shellTabRequest.value = 2;

  void _openBackupPage() => Navigator.of(context).push(
    MaterialPageRoute<void>(builder: (_) => const BackupPage()),
  );

  Future<void> _openOverviewSettings() async {
    final current =
        ref.read(overviewMetricsProvider).value ?? defaultOverviewMetrics;
    final selected = await showModalBottomSheet<List<OverviewMetric>>(
      context: context,
      isScrollControlled: true,
      builder: (_) => _OverviewCustomizeSheet(initial: current),
    );
    if (selected == null || !mounted) return;
    try {
      await ref.read(overviewMetricsProvider.notifier).save(selected);
    } catch (_) {
      if (mounted) {
        showAppToast(context, '保存失败，请稍后重试', tone: AppToastTone.error);
      }
    }
  }

  void _handleMonthChanged(DateTime month) {
    if (!mounted) return;
    final normalized = DateTime(month.year, month.month, 1);
    final isCurrent =
        normalized.year == _now.year && normalized.month == _now.month;
    setState(() => _viewedMonth = isCurrent ? null : normalized);
  }

  void _revealSelectedCard() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final cardContext = _selectedCardKey.currentContext;
      if (cardContext == null) return;
      Scrollable.ensureVisible(
        cardContext,
        duration: const Duration(milliseconds: 240),
        curve: Curves.easeOut,
        alignmentPolicy: ScrollPositionAlignmentPolicy.keepVisibleAtEnd,
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final reports =
        ref.watch(dailyReportsProvider).value ?? const <DailyReport>[];
    final logs = ref.watch(allWorkLogsProvider).value ?? const <WorkLog>[];
    final segments =
        ref.watch(allWorkLogSegmentsProvider).value ?? const <WorkLogSegment>[];
    final segmentsByLog = groupSegmentsByLog(segments);
    final projects = ref.watch(projectListProvider).value ?? const <Project>[];
    final spaces = ref.watch(spaceListProvider).value ?? const <Space>[];

    final today = dayOf(_now);
    final reportByDate = <DateTime, DailyReport>{};
    for (final report in reports) {
      reportByDate[dayOf(report.date)] = report;
    }
    final logsByDate = <DateTime, List<WorkLog>>{};
    for (final log in logs) {
      logsByDate.putIfAbsent(dayOf(log.date), () => []).add(log);
    }
    final spaceById = {for (final space in spaces) space.id: space};
    final projectById = {for (final project in projects) project.id: project};
    final projectDates = projectScheduleDates(projects);
    final todos = ref.watch(todoListProvider).value ?? const <Todo>[];
    final todoDates = <DateTime>{
      for (final todo in todos)
        if (!todo.done) dayOf(todo.dueDate),
    };
    final incomes =
        ref.watch(allIncomeRecordsProvider).value ?? const <IncomeRecord>[];
    final viewedMonth = _viewedMonth ?? DateTime(today.year, today.month, 1);
    final monthMinutes = logs
        .where(
          (l) =>
              l.date.year == viewedMonth.year &&
              l.date.month == viewedMonth.month,
        )
        .fold(0, (sum, l) => sum + l.minutes);
    final monthIncome = incomes
        .where(
          (r) =>
              r.date.year == viewedMonth.year &&
              r.date.month == viewedMonth.month,
        )
        .fold(0, (sum, r) => sum + r.amount);
    final unreceivedAmount = incomes
        .where((r) => !r.received)
        .fold(0, (sum, r) => sum + r.amount);
    final todayTodoCount = todos
        .where((todo) => !todo.done && dayOf(todo.dueDate) == today)
        .length;
    final weekStart = DateTime(
      today.year,
      today.month,
      today.day - (today.weekday - 1),
    );
    final weekEnd = DateTime(
      weekStart.year,
      weekStart.month,
      weekStart.day + 7,
    );
    final weekMinutes = logs
        .where((log) {
          final day = dayOf(log.date);
          return !day.isBefore(weekStart) && day.isBefore(weekEnd);
        })
        .fold(0, (sum, log) => sum + log.minutes);
    final unsubmittedLogCount = logs
        .where((log) => !log.dingtalkSubmitted)
        .length;
    final overviewMetrics =
        ref.watch(overviewMetricsProvider).value ?? defaultOverviewMetrics;
    final lastBackupAt = ref.watch(lastBackupAtProvider);
    final overviewItems = <OverviewMetric, _OverviewItem>{
      OverviewMetric.monthWork: _OverviewItem(
        key: const Key('home_stat_work'),
        value: formatHours(monthMinutes),
        label: OverviewMetric.monthWork.label,
        onTap: () => _openProjectSection(0),
      ),
      OverviewMetric.monthIncome: _OverviewItem(
        key: const Key('home_stat_income'),
        value: formatYuanCompact(monthIncome),
        label: OverviewMetric.monthIncome.label,
        onTap: () => _openProjectSection(1),
      ),
      OverviewMetric.unreceived: _OverviewItem(
        key: const Key('home_stat_unreceived'),
        value: formatYuanCompact(unreceivedAmount),
        label: OverviewMetric.unreceived.label,
        valueColor: unreceivedAmount > 0 ? scheme.error : null,
        onTap: _openUnreceivedIncomes,
      ),
      OverviewMetric.todayTodos: _OverviewItem(
        key: const Key('home_stat_todos'),
        value: '$todayTodoCount 条',
        label: OverviewMetric.todayTodos.label,
        valueColor: todayTodoCount > 0 ? scheme.tertiary : null,
        onTap: _openTodosTab,
      ),
      OverviewMetric.unsubmittedWork: _OverviewItem(
        key: const Key('home_stat_unsubmitted'),
        value: '$unsubmittedLogCount 条',
        label: OverviewMetric.unsubmittedWork.label,
        valueColor: unsubmittedLogCount > 0 ? scheme.error : null,
        onTap: () => _openProjectSection(0),
      ),
      OverviewMetric.weekWork: _OverviewItem(
        key: const Key('home_stat_week_work'),
        value: formatHours(weekMinutes),
        label: OverviewMetric.weekWork.label,
        onTap: () => _openProjectSection(0),
      ),
      OverviewMetric.lastBackup: _OverviewItem(
        key: const Key('home_stat_last_backup'),
        value: formatOverviewBackupTime(lastBackupAt),
        label: OverviewMetric.lastBackup.label,
        onTap: _openBackupPage,
      ),
    };

    ({String summary, String? detail}) summaryFor(DateTime month) {
      final monthReports = reports.where(
        (r) => r.date.year == month.year && r.date.month == month.month,
      );
      final monthMinutes = logs
          .where(
            (l) => l.date.year == month.year && l.date.month == month.month,
          )
          .fold(0, (sum, l) => sum + l.minutes);
      final summary = monthReports.isEmpty && monthMinutes == 0
          ? '本月还没有记录'
          : '本月 ${monthReports.length} 天有日志 · 加班 ${formatHours(monthMinutes)}';

      final minutesByKind = <SpaceKind, int>{};
      for (final log in logs) {
        if (log.date.year != month.year || log.date.month != month.month) {
          continue;
        }
        final project = projectById[log.projectId];
        if (project == null) continue;
        final space = spaceById[project.spaceId];
        if (space == null) continue;
        minutesByKind.update(
          space.kind,
          (value) => value + log.minutes,
          ifAbsent: () => log.minutes,
        );
      }
      final parts = SpaceKind.values
          .where((kind) => (minutesByKind[kind] ?? 0) > 0)
          .map(
            (kind) =>
                '${spaceKindLabel(kind)} ${formatHours(minutesByKind[kind]!)}',
          )
          .toList();
      return (
        summary: summary,
        detail: parts.length > 1 ? parts.join(' · ') : null,
      );
    }

    DailyReport? selectedReport;
    for (final report in reports) {
      if (dayOf(report.date) == _selected) {
        selectedReport = report;
        break;
      }
    }
    final selectedTitle = selectedReport?.title.trim() ?? '';
    final selectedLogs = logsByDate[_selected] ?? const <WorkLog>[];
    final selectedWork = dayWorkBreakdown(selectedLogs, segmentsByLog);
    final logDates = <DateTime>{for (final log in logs) dayOf(log.date)};
    final selectedProjects = projectsOnDay(projects, _selected)
        .map((project) => (project: project, space: spaceById[project.spaceId]))
        .toList();

    return Scaffold(
      appBar: AppBar(
        title: const Text('首页'),
        actions: [
          IconButton(
            key: const Key('open_stats'),
            tooltip: '统计',
            icon: const Icon(Icons.insights_outlined),
            onPressed: () => Navigator.of(
              context,
            ).push(MaterialPageRoute<void>(builder: (_) => const StatsPage())),
          ),
          IconButton(
            key: const Key('open_search'),
            tooltip: '搜索',
            icon: const Icon(Icons.search),
            onPressed: () => Navigator.of(
              context,
            ).push(MaterialPageRoute<void>(builder: (_) => const SearchPage())),
          ),
          const SizedBox(width: 8),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        key: const Key('create_daily'),
        heroTag: 'fab_home',
        onPressed: () => _openDay(today),
        icon: const Icon(Icons.edit_outlined),
        label: const Text('写今天'),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 96),
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${formatDate(_now)} · ${weekdayLabel(_now)}',
                      key: const Key('home_datetime'),
                      style: TextStyle(
                        fontSize: AppType.label,
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: AppSpacing.xs),
                    Text(
                      formatTime(_now),
                      style: const TextStyle(
                        fontSize: AppType.display,
                        height: 1,
                        fontWeight: FontWeight.w600,
                        letterSpacing: -1,
                      ),
                    ),
                  ],
                ),
              ),
              TextButton(
                key: const Key('open_log_list'),
                onPressed: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => const DailyReportListPage(),
                  ),
                ),
                style: TextButton.styleFrom(
                  minimumSize: Size.zero,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 4,
                    vertical: 4,
                  ),
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
                child: Text(
                  '全部日志',
                  style: TextStyle(
                    fontSize: AppType.caption,
                    color: scheme.secondary,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.sm),
          Container(
            padding: const EdgeInsets.fromLTRB(10, 10, 10, 12),
            decoration: BoxDecoration(
              color: scheme.surface,
              borderRadius: BorderRadius.circular(AppRadius.card),
              boxShadow: Theme.of(context).brightness == Brightness.dark
                  ? AppShadows.softDark
                  : AppShadows.soft,
            ),
            child: DailyCalendar(
              initialMonth: DateTime(today.year, today.month, 1),
              selected: _selected,
              reportDates: reportByDate.keys.toSet(),
              logDates: logDates,
              todoDates: todoDates,
              projectDates: projectDates,
              onMonthChanged: _handleMonthChanged,
              summaryFor: summaryFor,
              onSelect: (day) {
                setState(() => _selected = day);
                _revealSelectedCard();
              },
            ),
          ),
          const SizedBox(height: AppSpacing.lg),
          _OverviewStrip(
            items: [
              for (final metric in overviewMetrics) overviewItems[metric]!,
            ],
            onCustomize: _openOverviewSettings,
          ),
          const SizedBox(height: AppSpacing.lg),
          _SelectedDayCard(
            key: _selectedCardKey,
            date: _selected,
            title: selectedTitle,
            work: selectedWork,
            projects: selectedProjects,
            onTap: () =>
                _openDay(_selected, readOnly: selectedTitle.isNotEmpty),
            onOpenProject: _openProject,
          ),
        ],
      ),
    );
  }
}

class _OverviewItem {
  const _OverviewItem({
    required this.key,
    required this.value,
    required this.label,
    required this.onTap,
    this.valueColor,
  });

  final Key key;
  final String value;
  final String label;
  final VoidCallback onTap;
  final Color? valueColor;
}

class _OverviewStrip extends StatelessWidget {
  const _OverviewStrip({required this.items, required this.onCustomize});

  final List<_OverviewItem> items;
  final VoidCallback onCustomize;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final divider = Container(width: 1, height: 30, color: scheme.outline);

    return AppCard(
      padding: EdgeInsets.zero,
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 8, 8, 6),
            child: Row(
              children: [
                const Expanded(
                  child: Text(
                    '本月概览',
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ),
                InkWell(
                  key: const Key('home_overview_customize'),
                  borderRadius: BorderRadius.circular(10),
                  onTap: onCustomize,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 8,
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.tune,
                          size: 14,
                          color: scheme.secondary,
                        ),
                        const SizedBox(width: 4),
                        Text(
                          '自定义',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w500,
                            color: scheme.secondary,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
          Divider(
            height: 1,
            thickness: 1,
            indent: 14,
            endIndent: 14,
            color: scheme.outlineVariant,
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(4, 8, 4, 10),
            child: Row(
              children: [
                for (var i = 0; i < items.length; i++) ...[
                  if (i > 0) divider,
                  _StatCell(
                    key: items[i].key,
                    value: items[i].value,
                    label: items[i].label,
                    onTap: items[i].onTap,
                    valueColor: items[i].valueColor,
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _OverviewCustomizeSheet extends StatefulWidget {
  const _OverviewCustomizeSheet({required this.initial});

  final List<OverviewMetric> initial;

  @override
  State<_OverviewCustomizeSheet> createState() =>
      _OverviewCustomizeSheetState();
}

class _OverviewCustomizeSheetState extends State<_OverviewCustomizeSheet> {
  late List<OverviewMetric> _selected = List.of(widget.initial);
  String? _error;

  void _toggle(OverviewMetric metric) {
    setState(() {
      _error = null;
      if (_selected.contains(metric)) {
        _selected.remove(metric);
      } else if (_selected.length >= defaultOverviewMetrics.length) {
        _error = '最多选择 4 项，请先取消一项';
      } else {
        _selected.add(metric);
      }
    });
  }

  void _reset() {
    setState(() {
      _selected = List.of(defaultOverviewMetrics);
      _error = null;
    });
  }

  void _save() {
    if (_selected.length != defaultOverviewMetrics.length) {
      setState(() => _error = '请选择 4 项');
      return;
    }
    Navigator.of(context).pop(List.of(_selected));
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;

    return AppFormSheet(
      title: '自定义概览',
      onSave: _save,
      saving: false,
      error: _error,
      saveKey: const Key('overview_save'),
      footer: Padding(
        padding: const EdgeInsets.only(top: 4),
        child: TextButton(
          key: const Key('overview_reset'),
          onPressed: _reset,
          child: const Text('恢复默认'),
        ),
      ),
      children: [
        Text(
          '选择 4 项显示在首页概览条，按选择顺序排列。',
          style: TextStyle(fontSize: 12, color: scheme.onSurfaceVariant),
        ),
        const SizedBox(height: 8),
        for (final metric in OverviewMetric.values) ...[
          InkWell(
            key: Key('overview_option_${metric.name}'),
            borderRadius: BorderRadius.circular(8),
            onTap: () => _toggle(metric),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 11),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      metric.label,
                      style: const TextStyle(fontSize: 14.5),
                    ),
                  ),
                  Icon(
                    _selected.contains(metric)
                        ? Icons.check_circle
                        : Icons.radio_button_unchecked,
                    size: 20,
                    color: _selected.contains(metric)
                        ? scheme.primary
                        : scheme.outline,
                  ),
                ],
              ),
            ),
          ),
          if (metric != OverviewMetric.values.last)
            Divider(height: 1, color: scheme.outlineVariant),
        ],
      ],
    );
  }
}

class _StatCell extends StatelessWidget {
  const _StatCell({
    super.key,
    required this.value,
    required this.label,
    required this.onTap,
    this.valueColor,
  });

  final String value;
  final String label;
  final VoidCallback onTap;
  final Color? valueColor;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;

    return Expanded(
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 3),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                value,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: AppType.body,
                  fontWeight: FontWeight.w600,
                  letterSpacing: -0.2,
                  color: valueColor ?? scheme.onSurface,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                label,
                maxLines: 1,
                style: TextStyle(
                  fontSize: AppType.label,
                  color: scheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SelectedDayCard extends StatelessWidget {
  const _SelectedDayCard({
    super.key,
    required this.date,
    required this.title,
    required this.work,
    required this.projects,
    required this.onTap,
    required this.onOpenProject,
  });

  final DateTime date;
  final String title;
  final DayWorkBreakdown work;
  final List<({Project project, Space? space})> projects;
  final VoidCallback onTap;
  final ValueChanged<Project> onOpenProject;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final hasDayEntry = title.isNotEmpty || work.hasWork;
    final isEmpty = !hasDayEntry && projects.isEmpty;

    return AppCard(
      key: const Key('selected_day'),
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text(
                '${formatMonthDay(date)} · ${weekdayLabel(date)}',
                style: const TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const Spacer(),
              TextButton(
                key: const Key('edit_selected_day'),
                onPressed: onTap,
                style: TextButton.styleFrom(
                  minimumSize: Size.zero,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 6,
                    vertical: 2,
                  ),
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
                child: Text(
                  title.isEmpty ? '写日志 ›' : '查看日志 ›',
                  style: TextStyle(fontSize: 12, color: scheme.secondary),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          if (isEmpty)
            Text(
              '这天还没有记录',
              style: TextStyle(fontSize: 13, color: scheme.onSurfaceVariant),
            )
          else ...[
            if (hasDayEntry) ...[
              SizedBox(
                width: double.infinity,
                child: InkWell(
                  key: const Key('selected_log'),
                  borderRadius: BorderRadius.circular(8),
                  onTap: onTap,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    child: Text(
                      title.isEmpty ? '这天的日报还没写' : title,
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
                  ),
                ),
              ),
              if (work.hasWork) ...[
                const SizedBox(height: 8),
                WorkSegmentSection(breakdown: work),
              ],
            ],
            if (projects.isNotEmpty) ...[
              if (hasDayEntry) ...[
                const SizedBox(height: 12),
                Container(height: 1, color: scheme.outlineVariant),
                const SizedBox(height: 10),
              ],
              Text(
                '项目',
                style: TextStyle(
                  fontSize: 11,
                  letterSpacing: 1,
                  color: scheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 4),
              ...projects.map(
                (entry) => _SelectedProjectRow(
                  entry: entry,
                  onTap: () => onOpenProject(entry.project),
                ),
              ),
            ],
          ],
        ],
      ),
    );
  }
}

class _SelectedProjectRow extends StatelessWidget {
  const _SelectedProjectRow({required this.entry, required this.onTap});

  final ({Project project, Space? space}) entry;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final space = entry.space;
    final dotColor = space == null
        ? scheme.onSurfaceVariant
        : spaceColor(space.color, Theme.of(context).brightness);

    return InkWell(
      key: ValueKey('selected_project_${entry.project.id}'),
      borderRadius: BorderRadius.circular(10),
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Row(
          children: [
            Container(
              width: 6,
              height: 6,
              decoration: BoxDecoration(
                color: dotColor,
                shape: BoxShape.circle,
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                entry.project.name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 14),
              ),
            ),
            Icon(Icons.chevron_right, size: 16, color: scheme.onSurfaceVariant),
          ],
        ),
      ),
    );
  }
}
