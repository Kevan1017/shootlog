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
import '../daily_reports/daily_calendar.dart';
import '../daily_reports/day_detail_page.dart';
import '../daily_reports/daily_report_list_page.dart';
import '../daily_reports/daily_report_providers.dart';
import '../income_records/income_record_providers.dart';
import '../projects/project_detail_page.dart';
import '../projects/project_providers.dart';
import '../projects/project_schedule.dart';
import '../search/search_page.dart';
import '../spaces/space_providers.dart';
import '../todos/todo_providers.dart';
import '../work_logs/cross_night.dart';
import '../work_logs/work_log_providers.dart';
import '../work_logs/work_segment_rows.dart';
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
            minutes: monthMinutes,
            income: monthIncome,
            unreceived: unreceivedAmount,
            todoCount: todayTodoCount,
            onOpenWork: () => _openProjectSection(0),
            onOpenIncome: () => _openProjectSection(1),
            onOpenUnreceived: _openUnreceivedIncomes,
            onOpenTodos: _openTodosTab,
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

class _OverviewStrip extends StatelessWidget {
  const _OverviewStrip({
    required this.minutes,
    required this.income,
    required this.unreceived,
    required this.todoCount,
    required this.onOpenWork,
    required this.onOpenIncome,
    required this.onOpenUnreceived,
    required this.onOpenTodos,
  });

  final int minutes;
  final int income;
  final int unreceived;
  final int todoCount;
  final VoidCallback onOpenWork;
  final VoidCallback onOpenIncome;
  final VoidCallback onOpenUnreceived;
  final VoidCallback onOpenTodos;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final divider = Container(width: 1, height: 30, color: scheme.outline);

    return AppCard(
      padding: const EdgeInsets.symmetric(
        vertical: AppSpacing.md,
        horizontal: AppSpacing.xs,
      ),
      child: Row(
        children: [
          _StatCell(
            key: const Key('home_stat_work'),
            value: formatHours(minutes),
            label: '本月加班',
            onTap: onOpenWork,
          ),
          divider,
          _StatCell(
            key: const Key('home_stat_income'),
            value: formatYuanCompact(income),
            label: '本月收入',
            onTap: onOpenIncome,
          ),
          divider,
          _StatCell(
            key: const Key('home_stat_unreceived'),
            value: formatYuanCompact(unreceived),
            label: '未结款',
            valueColor: unreceived > 0 ? scheme.error : null,
            onTap: onOpenUnreceived,
          ),
          divider,
          _StatCell(
            key: const Key('home_stat_todos'),
            value: '$todoCount 条',
            label: '今日待办',
            valueColor: todoCount > 0 ? scheme.tertiary : null,
            onTap: onOpenTodos,
          ),
        ],
      ),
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
          padding: const EdgeInsets.symmetric(vertical: 4),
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
