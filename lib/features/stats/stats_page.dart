import 'dart:math' as math;

import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/database/database.dart';
import '../../core/database/enums.dart';
import '../../core/format.dart';
import '../../core/labels.dart';
import '../../core/theme.dart';
import '../../core/widgets/app_card.dart';
import '../../core/widgets/app_section_label.dart';
import '../../core/widgets/app_toast.dart';
import '../../core/widgets/export_name_sheet.dart';
import '../daily_reports/daily_report_providers.dart';
import '../income_records/income_record_providers.dart';
import '../projects/project_providers.dart';
import '../spaces/space_providers.dart';
import '../todos/todo_providers.dart';
import '../work_logs/work_log_providers.dart';
import 'period_report_export.dart';
import 'period_summary.dart';
import 'work_stats.dart';

class StatsPage extends StatelessWidget {
  const StatsPage({super.key});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return DefaultTabController(
      length: 2,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('统计'),
          bottom: TabBar(
            labelColor: scheme.onSurface,
            unselectedLabelColor: scheme.onSurfaceVariant,
            indicatorColor: scheme.secondary,
            dividerColor: scheme.outline,
            tabs: const [
              Tab(key: Key('stats_tab_period'), text: '周报 / 月报'),
              Tab(key: Key('stats_tab_work'), text: '工时统计'),
            ],
          ),
        ),
        body: const TabBarView(
          children: [_PeriodSummaryTab(), _WorkHoursStatsTab()],
        ),
      ),
    );
  }
}

class _PeriodSummaryTab extends ConsumerStatefulWidget {
  const _PeriodSummaryTab();

  @override
  ConsumerState<_PeriodSummaryTab> createState() => _PeriodSummaryTabState();
}

class _PeriodSummaryTabState extends ConsumerState<_PeriodSummaryTab> {
  PeriodKind _kind = PeriodKind.month;
  late DateTime _anchor = dayOf(DateTime.now());
  bool _exporting = false;
  final GlobalKey<_SummaryEditorState> _editorKey =
      GlobalKey<_SummaryEditorState>();

  void _shift(int steps) {
    setState(() => _anchor = dayOf(PeriodBounds.of(_kind, _anchor).shift(steps).start));
  }

  void _changeKind(PeriodKind kind) {
    setState(() {
      _kind = kind;
      _anchor = dayOf(DateTime.now());
    });
  }

  Future<void> _copySummary() async {
    final text = _editorKey.currentState?.text.trim() ?? '';
    if (text.isEmpty) {
      showAppToast(context, '摘要为空，先填写内容', tone: AppToastTone.info);
      return;
    }
    await Clipboard.setData(ClipboardData(text: text));
    if (!mounted) return;
    showAppToast(context, '已复制摘要到剪贴板', tone: AppToastTone.success);
  }

  Future<void> _exportSummary(PeriodBounds bounds) async {
    final content = _editorKey.currentState?.text.trim() ?? '';
    if (content.isEmpty) {
      showAppToast(context, '摘要为空，先填写内容', tone: AppToastTone.info);
      return;
    }
    final name = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      builder: (_) => ExportNameSheet(initial: bounds.fileLabel),
    );
    if (name == null || !mounted) return;

    setState(() => _exporting = true);
    try {
      await ref
          .read(periodReportExporterProvider)
          .export(name: name, content: content);
    } on MissingPluginException catch (error) {
      debugPrint('导出失败（原生插件未注册）: $error');
      if (!mounted) return;
      showAppToast(context, '导出需要重启 App 后生效，请完全关闭再打开');
    } catch (error) {
      debugPrint('导出失败: $error');
      if (!mounted) return;
      showAppToast(
        context,
        '导出失败，请稍后重试',
        tone: AppToastTone.error,
      );
    } finally {
      if (mounted) setState(() => _exporting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final reports =
        ref.watch(dailyReportsProvider).value ?? const <DailyReport>[];
    final logs = ref.watch(allWorkLogsProvider).value ?? const <WorkLog>[];
    final projects =
        ref.watch(projectListProvider).value ?? const <Project>[];
    final spaces = ref.watch(spaceListProvider).value ?? const <Space>[];
    final incomes =
        ref.watch(allIncomeRecordsProvider).value ?? const <IncomeRecord>[];
    final todos = ref.watch(todoListProvider).value ?? const <Todo>[];

    final bounds = PeriodBounds.of(_kind, _anchor);
    final aggregate = buildPeriodAggregate(
      bounds: bounds,
      reports: reports,
      logs: logs,
      projects: projects,
      spaces: spaces,
      incomes: incomes,
      todos: todos,
    );
    final defaultSummary = buildPeriodSummaryText(aggregate);

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 40),
      children: [
        SegmentedButton<PeriodKind>(
          showSelectedIcon: false,
          segments: const [
            ButtonSegment(
              value: PeriodKind.week,
              label: Text('周报', key: Key('period_kind_week')),
            ),
            ButtonSegment(
              value: PeriodKind.month,
              label: Text('月报', key: Key('period_kind_month')),
            ),
          ],
          selected: {_kind},
          onSelectionChanged: (values) => _changeKind(values.first),
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            IconButton(
              key: const Key('period_prev'),
              tooltip: '上一期',
              onPressed: () => _shift(-1),
              icon: const Icon(Icons.chevron_left_rounded),
            ),
            Expanded(
              child: Text(
                bounds.label,
                key: const Key('period_label'),
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ),
            IconButton(
              key: const Key('period_next'),
              tooltip: '下一期',
              onPressed: () => _shift(1),
              icon: const Icon(Icons.chevron_right_rounded),
            ),
          ],
        ),
        const SizedBox(height: 8),
        AppCard(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 12),
          child: Column(
            children: [
              Row(
                children: [
                  Expanded(
                    child: _MetricTile(
                      label: '日报',
                      value: '${aggregate.reports.length} 篇',
                      valueKey: const Key('period_stat_reports'),
                    ),
                  ),
                  Expanded(
                    child: _MetricTile(
                      label: '加班',
                      value: formatHours(aggregate.totalMinutes),
                      valueKey: const Key('period_stat_minutes'),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: _MetricTile(
                      label: '完成待办',
                      value: '${aggregate.completedTodoCount} 项',
                      valueKey: const Key('period_stat_todos'),
                    ),
                  ),
                  Expanded(
                    child: _MetricTile(
                      label: '收入合计',
                      value: formatYuan(aggregate.incomeTotalCents),
                      valueKey: const Key('period_stat_income'),
                      detail:
                          '已收 ${formatYuan(aggregate.incomeReceivedCents)} · '
                          '未收 ${formatYuan(aggregate.incomeUnreceivedCents)}',
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: AppSpacing.xl),
        const AppSectionLabel('项目工时分布'),
        const SizedBox(height: AppSpacing.sm),
        AppCard(
          padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
          child: aggregate.projectWork.isEmpty
              ? Text(
                  '本周期暂无加班记录',
                  key: const Key('period_projects_empty'),
                  style: TextStyle(
                    fontSize: 13,
                    color: scheme.onSurfaceVariant,
                  ),
                )
              : Column(
                  children: [
                    for (var i = 0; i < aggregate.projectWork.length; i++) ...[
                      if (i > 0) const SizedBox(height: 12),
                      _ProjectBar(
                        key: ValueKey(
                          'period_project_${aggregate.projectWork[i].projectId}',
                        ),
                        name: aggregate.projectWork[i].projectName,
                        kind: aggregate.projectWork[i].spaceKind,
                        minutes: aggregate.projectWork[i].minutes,
                        logCount: aggregate.projectWork[i].logCount,
                        totalMinutes: aggregate.totalMinutes,
                      ),
                    ],
                  ],
                ),
        ),
        const SizedBox(height: AppSpacing.xl),
        const AppSectionLabel('可编辑摘要'),
        const SizedBox(height: AppSpacing.sm),
        AppCard(
          padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
          child: _SummaryEditor(
            key: _editorKey,
            periodKey: bounds.key,
            initialText: defaultSummary,
          ),
        ),
        const SizedBox(height: AppSpacing.md),
        Row(
          children: [
            Expanded(
              child: OutlinedButton.icon(
                key: const Key('period_copy'),
                onPressed: _copySummary,
                icon: const Icon(Icons.copy_outlined, size: 18),
                label: const Text('复制摘要'),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: FilledButton.icon(
                key: const Key('period_export'),
                onPressed: _exporting ? null : () => _exportSummary(bounds),
                icon: const Icon(Icons.share_outlined, size: 18),
                label: Text(_exporting ? '正在导出' : '导出 Word'),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class _MetricTile extends StatelessWidget {
  const _MetricTile({
    required this.label,
    required this.value,
    required this.valueKey,
    this.detail,
  });

  final String label;
  final String value;
  final Key valueKey;
  final String? detail;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: TextStyle(fontSize: 12, color: scheme.onSurfaceVariant),
          ),
          const SizedBox(height: 4),
          Text(
            value,
            key: valueKey,
            style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w600),
          ),
          if (detail != null) ...[
            const SizedBox(height: 3),
            Text(
              detail!,
              style: TextStyle(fontSize: 11, color: scheme.onSurfaceVariant),
            ),
          ],
        ],
      ),
    );
  }
}

class _ProjectBar extends StatelessWidget {
  const _ProjectBar({
    super.key,
    required this.name,
    required this.kind,
    required this.minutes,
    required this.logCount,
    required this.totalMinutes,
  });

  final String name;
  final SpaceKind kind;
  final int minutes;
  final int logCount;
  final int totalMinutes;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final ratio = totalMinutes <= 0 ? 0.0 : minutes / totalMinutes;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ),
            const SizedBox(width: 8),
            Text(
              '${spaceKindLabel(kind)} · ${formatHours(minutes)}',
              style: TextStyle(fontSize: 12, color: scheme.onSurfaceVariant),
            ),
          ],
        ),
        const SizedBox(height: 6),
        ClipRRect(
          borderRadius: BorderRadius.circular(4),
          child: LinearProgressIndicator(
            value: ratio,
            minHeight: 5,
            backgroundColor: scheme.outlineVariant,
            color: scheme.secondary,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          '$logCount 条 · ${_percent(ratio)}',
          style: TextStyle(fontSize: 11, color: scheme.onSurfaceVariant),
        ),
      ],
    );
  }
}

String _percent(double ratio) {
  final value = ratio * 100;
  if (value == 0) return '0%';
  final digits = value >= 10 ? 0 : 1;
  return '${value.toStringAsFixed(digits)}%';
}

class _SummaryEditor extends StatefulWidget {
  const _SummaryEditor({
    super.key,
    required this.periodKey,
    required this.initialText,
  });

  final String periodKey;
  final String initialText;

  @override
  State<_SummaryEditor> createState() => _SummaryEditorState();
}

class _SummaryEditorState extends State<_SummaryEditor> {
  late final TextEditingController _controller = TextEditingController(
    text: widget.initialText,
  );
  bool _dirty = false;

  String get text => _controller.text;

  @override
  void didUpdateWidget(covariant _SummaryEditor oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.periodKey != widget.periodKey) {
      _dirty = false;
      _sync(widget.initialText);
    } else if (!_dirty && oldWidget.initialText != widget.initialText) {
      _sync(widget.initialText);
    }
  }

  void _sync(String value) {
    if (_controller.text == value) return;
    _controller.value = TextEditingValue(
      text: value,
      selection: TextSelection.collapsed(offset: value.length),
    );
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return TextField(
      key: const Key('period_summary_input'),
      controller: _controller,
      maxLines: null,
      minLines: 8,
      onChanged: (_) => _dirty = true,
      style: const TextStyle(fontSize: 14, height: 1.55),
      decoration: const InputDecoration(
        filled: false,
        border: InputBorder.none,
        enabledBorder: InputBorder.none,
        focusedBorder: InputBorder.none,
        contentPadding: EdgeInsets.zero,
        isDense: true,
      ),
    );
  }
}

class _WorkHoursStatsTab extends ConsumerStatefulWidget {
  const _WorkHoursStatsTab();

  @override
  ConsumerState<_WorkHoursStatsTab> createState() => _WorkHoursStatsTabState();
}

class _WorkHoursStatsTabState extends ConsumerState<_WorkHoursStatsTab> {
  WorkStatsSpaceFilter _filter = WorkStatsSpaceFilter.all;
  late DateTime _month = DateTime(DateTime.now().year, DateTime.now().month, 1);

  void _shiftMonth(int steps) {
    final next = DateTime(_month.year, _month.month + steps, 1);
    final now = DateTime.now();
    final currentMonth = DateTime(now.year, now.month, 1);
    if (next.isAfter(currentMonth)) return;
    setState(() => _month = next);
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final logs = ref.watch(allWorkLogsProvider).value ?? const <WorkLog>[];
    final projects =
        ref.watch(projectListProvider).value ?? const <Project>[];
    final spaces = ref.watch(spaceListProvider).value ?? const <Space>[];
    final data = buildWorkStats(
      selectedMonth: _month,
      filter: _filter,
      logs: logs,
      projects: projects,
      spaces: spaces,
    );
    final now = DateTime.now();
    final isCurrentMonth =
        !_month.isBefore(DateTime(now.year, now.month, 1)) &&
        !_month.isAfter(DateTime(now.year, now.month, 1));
    final trendTotal = data.monthlyTrend.fold<int>(
      0,
      (sum, point) => sum + point.minutes,
    );

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 40),
      children: [
        SegmentedButton<WorkStatsSpaceFilter>(
          showSelectedIcon: false,
          segments: const [
            ButtonSegment(
              value: WorkStatsSpaceFilter.all,
              label: Text('全部', key: Key('work_stats_filter_all')),
            ),
            ButtonSegment(
              value: WorkStatsSpaceFilter.work,
              label: Text('工作', key: Key('work_stats_filter_work')),
            ),
            ButtonSegment(
              value: WorkStatsSpaceFilter.personal,
              label: Text('个人', key: Key('work_stats_filter_personal')),
            ),
          ],
          selected: {_filter},
          onSelectionChanged: (values) =>
              setState(() => _filter = values.first),
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            IconButton(
              key: const Key('work_stats_prev'),
              tooltip: '上个月',
              onPressed: () => _shiftMonth(-1),
              icon: const Icon(Icons.chevron_left_rounded),
            ),
            Expanded(
              child: Text(
                '${data.selectedMonth.year}年${data.selectedMonth.month}月',
                key: const Key('work_stats_month'),
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ),
            IconButton(
              key: const Key('work_stats_next'),
              tooltip: '下个月',
              onPressed: isCurrentMonth ? null : () => _shiftMonth(1),
              icon: const Icon(Icons.chevron_right_rounded),
            ),
          ],
        ),
        const SizedBox(height: 8),
        AppCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const Expanded(
                    child: Text(
                      '近 6 个月加班趋势',
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ),
                  Text(
                    '合计 ${formatHours(trendTotal)}',
                    key: const Key('work_stats_trend_total'),
                    style: TextStyle(
                      fontSize: 12,
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              SizedBox(
                height: 190,
                child: LineChart(
                  LineChartData(
                    minX: 0,
                    maxX: (data.monthlyTrend.length - 1).toDouble(),
                    minY: 0,
                    maxY: _chartMaxY(data),
                    borderData: FlBorderData(show: false),
                    gridData: FlGridData(
                      drawVerticalLine: false,
                      horizontalInterval: _chartMaxY(data) / 2,
                      getDrawingHorizontalLine: (_) =>
                          FlLine(color: scheme.outlineVariant, strokeWidth: 1),
                    ),
                    titlesData: FlTitlesData(
                      topTitles: const AxisTitles(
                        sideTitles: SideTitles(showTitles: false),
                      ),
                      rightTitles: const AxisTitles(
                        sideTitles: SideTitles(showTitles: false),
                      ),
                      leftTitles: AxisTitles(
                        sideTitles: SideTitles(
                          showTitles: true,
                          reservedSize: 38,
                          interval: _chartMaxY(data) / 2,
                          getTitlesWidget: (value, meta) {
                            if (value < 0) return const SizedBox.shrink();
                            return SideTitleWidget(
                              meta: meta,
                              space: 6,
                              child: Text(
                                '${formatHoursValue(value.round())}h',
                                style: TextStyle(
                                  fontSize: 10,
                                  color: scheme.onSurfaceVariant,
                                ),
                              ),
                            );
                          },
                        ),
                      ),
                      bottomTitles: AxisTitles(
                        sideTitles: SideTitles(
                          showTitles: true,
                          reservedSize: 26,
                          interval: 1,
                          getTitlesWidget: (value, meta) {
                            final index = value.round();
                            if (index < 0 ||
                                index >= data.monthlyTrend.length ||
                                value != index.toDouble()) {
                              return const SizedBox.shrink();
                            }
                            final month = data.monthlyTrend[index].month;
                            return SideTitleWidget(
                              meta: meta,
                              space: 6,
                              child: Text(
                                '${month.month}月',
                                style: TextStyle(
                                  fontSize: 10,
                                  color: scheme.onSurfaceVariant,
                                ),
                              ),
                            );
                          },
                        ),
                      ),
                    ),
                    lineTouchData: LineTouchData(
                      touchTooltipData: LineTouchTooltipData(
                        getTooltipColor: (_) => scheme.inverseSurface,
                        getTooltipItems: (spots) => spots.map((spot) {
                          final index = spot.x
                              .round()
                              .clamp(0, data.monthlyTrend.length - 1)
                              .toInt();
                          final point = data.monthlyTrend[index];
                          return LineTooltipItem(
                            '${point.month.year}年${point.month.month}月\n'
                            '${formatHours(point.minutes)}',
                            TextStyle(
                              fontSize: 12,
                              color: scheme.onInverseSurface,
                              fontWeight: FontWeight.w500,
                            ),
                          );
                        }).toList(),
                      ),
                    ),
                    lineBarsData: [
                      LineChartBarData(
                        spots: [
                          for (var i = 0; i < data.monthlyTrend.length; i++)
                            FlSpot(
                              i.toDouble(),
                              data.monthlyTrend[i].minutes.toDouble(),
                            ),
                        ],
                        isCurved: true,
                        preventCurveOverShooting: true,
                        color: scheme.secondary,
                        barWidth: 2.5,
                        isStrokeCapRound: true,
                        dotData: FlDotData(
                          show: true,
                          getDotPainter: (spot, percent, bar, index) =>
                              FlDotCirclePainter(
                                radius: 3.5,
                                color: scheme.secondary,
                                strokeWidth: 2,
                                strokeColor: scheme.surface,
                              ),
                        ),
                        belowBarData: BarAreaData(
                          show: true,
                          color: scheme.secondary.withValues(alpha: 0.10),
                        ),
                      ),
                    ],
                  ),
                  duration: const Duration(milliseconds: 180),
                ),
              ),
              if (trendTotal == 0) ...[
                const SizedBox(height: 8),
                Text(
                  '近 6 个月暂无加班记录',
                  key: const Key('work_stats_trend_empty'),
                  style: TextStyle(
                    fontSize: 12,
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: AppSpacing.lg),
        AppCard(
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${data.selectedMonth.month} 月合计',
                      style: TextStyle(
                        fontSize: 12,
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '${formatHours(data.selectedMonthMinutes)} · '
                      '${data.selectedMonthLogCount} 条',
                      key: const Key('work_stats_month_total'),
                      style: const TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
              Icon(
                Icons.schedule_rounded,
                size: 22,
                color: scheme.onSurfaceVariant,
              ),
            ],
          ),
        ),
        const SizedBox(height: AppSpacing.xl),
        const AppSectionLabel('项目耗时排行'),
        const SizedBox(height: AppSpacing.sm),
        AppCard(
          padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
          child: data.projectSlices.isEmpty
              ? Text(
                  '本月暂无加班记录',
                  key: const Key('work_stats_projects_empty'),
                  style: TextStyle(
                    fontSize: 13,
                    color: scheme.onSurfaceVariant,
                  ),
                )
              : Column(
                  children: [
                    for (var i = 0; i < data.projectSlices.length; i++) ...[
                      if (i > 0) const SizedBox(height: 14),
                      _RankedProjectRow(
                        key: ValueKey(
                          'work_stats_project_${data.projectSlices[i].projectId}',
                        ),
                        rank: i + 1,
                        slice: data.projectSlices[i],
                        totalMinutes: data.selectedMonthMinutes,
                      ),
                    ],
                  ],
                ),
        ),
      ],
    );
  }

  double _chartMaxY(WorkStatsData data) {
    var maxMinutes = 0;
    for (final point in data.monthlyTrend) {
      if (point.minutes > maxMinutes) maxMinutes = point.minutes;
    }
    return math.max(60.0, maxMinutes * 1.25);
  }
}

class _RankedProjectRow extends StatelessWidget {
  const _RankedProjectRow({
    super.key,
    required this.rank,
    required this.slice,
    required this.totalMinutes,
  });

  final int rank;
  final ProjectWorkSlice slice;
  final int totalMinutes;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final ratio = totalMinutes <= 0 ? 0.0 : slice.minutes / totalMinutes;

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: 22,
          height: 22,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: rank <= 3
                ? scheme.secondaryContainer
                : scheme.outlineVariant.withValues(alpha: 0.5),
            shape: BoxShape.circle,
          ),
          child: Text(
            '$rank',
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w600,
              color: rank <= 3
                  ? scheme.onSecondaryContainer
                  : scheme.onSurfaceVariant,
            ),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      slice.projectName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    formatHours(slice.minutes),
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 3),
              Text(
                '${spaceKindLabel(slice.spaceKind)} · ${slice.logCount} 条 · '
                '${_percent(ratio)}',
                style: TextStyle(
                  fontSize: 11,
                  color: scheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 7),
              ClipRRect(
                borderRadius: BorderRadius.circular(4),
                child: LinearProgressIndicator(
                  value: ratio,
                  minHeight: 5,
                  backgroundColor: scheme.outlineVariant,
                  color: scheme.secondary,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
