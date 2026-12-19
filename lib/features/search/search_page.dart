import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/database/database.dart';
import '../../core/database/enums.dart';
import '../../core/format.dart';
import '../../core/labels.dart';
import '../../core/theme.dart';
import '../../core/widgets/app_card.dart';
import '../../core/widgets/app_empty_state.dart';
import '../../core/widgets/app_section_label.dart';
import '../../core/widgets/choice_pill.dart';
import '../../core/widgets/date_picker_sheet.dart';
import '../../core/widgets/sheet_handle.dart';
import '../daily_reports/daily_report_providers.dart';
import '../daily_reports/day_detail_page.dart';
import '../income_records/income_record_form_sheet.dart';
import '../income_records/income_record_providers.dart';
import '../projects/project_detail_page.dart';
import '../projects/project_providers.dart';
import '../spaces/space_providers.dart';
import '../todos/todo_form_sheet.dart';
import '../todos/todo_labels.dart';
import '../todos/todo_providers.dart';
import '../work_logs/work_log_form_sheet.dart';
import '../work_logs/work_log_providers.dart';
import 'search_query.dart';

class SearchPage extends ConsumerStatefulWidget {
  const SearchPage({super.key});

  @override
  ConsumerState<SearchPage> createState() => _SearchPageState();
}

class _SearchPageState extends ConsumerState<SearchPage> {
  final _controller = TextEditingController();
  SearchFilters _filters = const SearchFilters();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _openReport(DailyReport report) => Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (_) => DayDetailPage(date: report.date, readOnly: true),
    ),
  );

  void _openProject(Project project) => Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (_) => ProjectDetailPage(projectId: project.id),
    ),
  );

  void _openIncome(IncomeRecord record) => showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    builder: (_) => IncomeRecordFormSheet(
      projectId: record.projectId,
      record: record,
    ),
  );

  void _openLog(WorkLog log) => showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    builder: (_) => WorkLogFormSheet(projectId: log.projectId, log: log),
  );

  void _openTodo(Todo todo) => showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    builder: (_) => TodoFormSheet(todo: todo),
  );

  Future<void> _openFilters(List<Space> spaces) async {
    final result = await showModalBottomSheet<SearchFilters>(
      context: context,
      isScrollControlled: true,
      builder: (_) => _SearchFilterSheet(initial: _filters, spaces: spaces),
    );
    if (result == null || !mounted) return;
    setState(() => _filters = result);
  }

  static String _snippet(String? text, {int max = 48}) {
    final flat = (text ?? '').replaceAll(RegExp(r'\s+'), ' ').trim();
    if (flat.isEmpty) return '';
    final chars = flat.characters;
    return chars.length <= max ? flat : '${chars.take(max)}…';
  }

  static String _reportMeta(DailyReport report) {
    final date = '${formatMonthDay(report.date)} · ${weekdayLabel(report.date)}';
    final snippet = _snippet(report.content);
    return snippet.isEmpty ? date : '$date · $snippet';
  }

  static String _projectMeta(Project project, Space? space) {
    final parts = [
      if (project.clientName != null && project.clientName!.trim().isNotEmpty)
        '客户：${project.clientName!.trim()}',
      if (space != null) space.name,
    ];
    return parts.isEmpty ? '未填客户' : parts.join(' · ');
  }

  static String _incomeMeta(IncomeRecord record) => [
    formatDate(record.date),
    if (record.event != null && record.event!.isNotEmpty) record.event!,
    if (record.note != null && record.note!.isNotEmpty) _snippet(record.note!),
  ].join(' · ');

  static String _todoMeta(Todo todo, Project? project) => [
    if (todo.done) '已完成',
    todoTimeLabel(todo.dueDate, DateTime.now()),
    if (project != null) project.name,
  ].join(' · ');

  static String _workLogMeta(WorkLog log) => [
    formatDate(log.date),
    '加班 ${formatHours(log.minutes)}',
    if (log.note != null && log.note!.trim().isNotEmpty) _snippet(log.note!),
  ].join(' · ');

  List<String> _filterParts(Map<int, Space> spaceById) {
    final parts = <String>[];
    if (_filters.from != null && _filters.to != null) {
      parts.add(
        '${formatDate(_filters.from!)} 至 ${formatDate(_filters.to!)}',
      );
    } else if (_filters.from != null) {
      parts.add('${formatDate(_filters.from!)} 起');
    } else if (_filters.to != null) {
      parts.add('截至 ${formatDate(_filters.to!)}');
    }
    if (_filters.spaceId != null) {
      parts.add(spaceById[_filters.spaceId]?.name ?? '未知空间');
    }
    if (_filters.projectStatus != null) {
      parts.add(projectStatusLabel(_filters.projectStatus!));
    }
    return parts;
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final query = _controller.text.trim();
    final q = query.toLowerCase();

    final reports =
        ref.watch(dailyReportsProvider).value ?? const <DailyReport>[];
    final todos = ref.watch(todoListProvider).value ?? const <Todo>[];
    final workLogs =
        ref.watch(allWorkLogsProvider).value ?? const <WorkLog>[];
    final projects = ref.watch(projectListProvider).value ?? const <Project>[];
    final incomes =
        ref.watch(allIncomeRecordsProvider).value ?? const <IncomeRecord>[];
    final spaces = ref.watch(spaceListProvider).value ?? const <Space>[];

    final spaceById = {for (final space in spaces) space.id: space};
    final projectById = {for (final project in projects) project.id: project};

    final results = searchRecords(
      query: q,
      filters: _filters,
      reports: reports,
      todos: todos,
      workLogs: workLogs,
      projects: projects,
      incomes: incomes,
    );

    return Scaffold(
      appBar: AppBar(
        titleSpacing: 0,
        title: TextField(
          key: const Key('search_field'),
          controller: _controller,
          autofocus: true,
          textInputAction: TextInputAction.search,
          onChanged: (_) => setState(() {}),
          style: const TextStyle(fontSize: AppType.body),
          decoration: InputDecoration(
            hintText: '搜索日志、待办、加班、项目、收入',
            isDense: true,
            prefixIcon: const Icon(Icons.search, size: 20),
            prefixIconConstraints: const BoxConstraints(minWidth: 40),
            suffixIcon: query.isEmpty
                ? null
                : IconButton(
                    key: const Key('search_clear'),
                    tooltip: '清除',
                    icon: const Icon(Icons.cancel, size: 18),
                    onPressed: () => setState(_controller.clear),
                  ),
            contentPadding: const EdgeInsets.symmetric(
              vertical: 10,
              horizontal: 4,
            ),
          ),
        ),
        actions: [
          IconButton(
            key: const Key('search_filter'),
            tooltip: '筛选',
            onPressed: () => _openFilters(spaces),
            icon: Badge(
              isLabelVisible: _filters.isActive,
              label: Text('${_filterParts(spaceById).length}'),
              child: const Icon(Icons.tune, size: 20),
            ),
          ),
          const SizedBox(width: 4),
        ],
      ),
      body: q.isEmpty
          ? _buildHints(scheme)
          : _buildResults(
              scheme: scheme,
              results: results,
              projectById: projectById,
              spaceById: spaceById,
            ),
    );
  }

  Widget _buildHints(ColorScheme scheme) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 40, 16, 24),
      children: [
        Center(
          child: Container(
            width: 56,
            height: 56,
            decoration: BoxDecoration(
              color: scheme.secondaryContainer,
              shape: BoxShape.circle,
            ),
            child: Icon(Icons.search, size: 26, color: scheme.secondary),
          ),
        ),
        const SizedBox(height: 16),
        const Center(
          child: Text(
            '搜索全部记录',
            style: TextStyle(fontSize: 16, fontWeight: FontWeight.w500),
          ),
        ),
        const SizedBox(height: 6),
        Center(
          child: Text(
            '输入关键词，同时搜索日报、待办、加班、项目和收入',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 12, color: scheme.onSurfaceVariant),
          ),
        ),
        const SizedBox(height: 28),
        _HintCard(
          icon: Icons.description_outlined,
          title: '日报',
          detail: '标题与正文',
        ),
        const SizedBox(height: 10),
        _HintCard(
          icon: Icons.checklist_outlined,
          title: '待办',
          detail: '标题与关联项目',
        ),
        const SizedBox(height: 10),
        _HintCard(
          icon: Icons.schedule_outlined,
          title: '加班',
          detail: '备注与关联项目',
        ),
        const SizedBox(height: 10),
        _HintCard(
          icon: Icons.folder_outlined,
          title: '项目',
          detail: '名称、客户与所在空间',
        ),
        const SizedBox(height: 10),
        _HintCard(
          icon: Icons.account_balance_wallet_outlined,
          title: '收入',
          detail: '事件、备注与关联项目',
        ),
      ],
    );
  }

  Widget _buildResults({
    required ColorScheme scheme,
    required SearchResults results,
    required Map<int, Project> projectById,
    required Map<int, Space> spaceById,
  }) {
    final filterParts = _filterParts(spaceById);

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
      children: [
        if (filterParts.isNotEmpty) ...[
          Container(
            key: const Key('search_filter_summary'),
            padding: const EdgeInsets.fromLTRB(12, 4, 4, 4),
            decoration: BoxDecoration(
              color: scheme.secondaryContainer.withValues(alpha: 0.5),
              borderRadius: BorderRadius.circular(AppRadius.field),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    '筛选：${filterParts.join(' · ')}',
                    style: TextStyle(
                      fontSize: 12,
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ),
                TextButton(
                  key: const Key('search_clear_filters'),
                  onPressed: () =>
                      setState(() => _filters = const SearchFilters()),
                  child: const Text('清除'),
                ),
              ],
            ),
          ),
          const SizedBox(height: 8),
        ],
        if (results.total == 0)
          const AppEmptyState(
            topPadding: 80,
            icon: Icons.search_off,
            title: '没有找到相关内容',
            hint: '换个关键词或调整筛选条件试试',
          )
        else ...[
          Text(
            '找到 ${results.total} 条结果',
            key: const Key('search_result_count'),
            style: TextStyle(fontSize: 12, color: scheme.onSurfaceVariant),
          ),
          if (results.reports.isNotEmpty) ...[
            const SizedBox(height: 14),
            AppSectionLabel('日志 · ${results.reports.length}'),
            const SizedBox(height: 8),
            _ResultCard(
              children: [
                for (final report in results.reports)
                  _ResultRow(
                    key: ValueKey('search_report_${report.id}'),
                    title: report.title,
                    subtitle: _reportMeta(report),
                    onTap: () => _openReport(report),
                  ),
              ],
            ),
          ],
          if (results.todos.isNotEmpty) ...[
            const SizedBox(height: 18),
            AppSectionLabel('待办 · ${results.todos.length}'),
            const SizedBox(height: 8),
            _ResultCard(
              children: [
                for (final todo in results.todos)
                  _ResultRow(
                    key: ValueKey('search_todo_${todo.id}'),
                    title: todo.title,
                    subtitle: _todoMeta(todo, projectById[todo.projectId]),
                    onTap: () => _openTodo(todo),
                  ),
              ],
            ),
          ],
          if (results.workLogs.isNotEmpty) ...[
            const SizedBox(height: 18),
            AppSectionLabel('加班 · ${results.workLogs.length}'),
            const SizedBox(height: 8),
            _ResultCard(
              children: [
                for (final log in results.workLogs)
                  _ResultRow(
                    key: ValueKey('search_worklog_${log.id}'),
                    title: projectById[log.projectId]?.name ?? '未知项目',
                    subtitle: _workLogMeta(log),
                    onTap: () => _openLog(log),
                  ),
              ],
            ),
          ],
          if (results.projects.isNotEmpty) ...[
            const SizedBox(height: 18),
            AppSectionLabel('项目 · ${results.projects.length}'),
            const SizedBox(height: 8),
            _ResultCard(
              children: [
                for (final project in results.projects)
                  _ResultRow(
                    key: ValueKey('search_project_${project.id}'),
                    title: project.name,
                    subtitle: _projectMeta(
                      project,
                      spaceById[project.spaceId],
                    ),
                    onTap: () => _openProject(project),
                  ),
              ],
            ),
          ],
          if (results.incomes.isNotEmpty) ...[
            const SizedBox(height: 18),
            AppSectionLabel('收入 · ${results.incomes.length}'),
            const SizedBox(height: 8),
            _ResultCard(
              children: [
                for (final record in results.incomes)
                  _ResultRow(
                    key: ValueKey('search_income_${record.id}'),
                    title: projectById[record.projectId]?.name ?? '未知项目',
                    subtitle: _incomeMeta(record),
                    trailing: Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Text(
                          formatYuan(record.amount),
                          style: const TextStyle(
                            fontSize: AppType.body,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(height: 3),
                        Text(
                          record.received ? '已结款' : '未结款',
                          style: TextStyle(
                            fontSize: AppType.label,
                            color: record.received
                                ? scheme.tertiary
                                : scheme.error,
                          ),
                        ),
                      ],
                    ),
                    onTap: () => _openIncome(record),
                  ),
              ],
            ),
          ],
        ],
      ],
    );
  }
}

class _SearchFilterSheet extends StatefulWidget {
  const _SearchFilterSheet({required this.initial, required this.spaces});

  final SearchFilters initial;
  final List<Space> spaces;

  @override
  State<_SearchFilterSheet> createState() => _SearchFilterSheetState();
}

class _SearchFilterSheetState extends State<_SearchFilterSheet> {
  DateTime? _from;
  DateTime? _to;
  int? _spaceId;
  ProjectStatus? _status;

  @override
  void initState() {
    super.initState();
    _from = widget.initial.from;
    _to = widget.initial.to;
    _spaceId = widget.initial.spaceId;
    _status = widget.initial.projectStatus;
  }

  Future<void> _pickStart() async {
    final picked = await showDatePickerSheet(
      context,
      title: '开始日期',
      initial: _from ?? _to ?? DateTime.now(),
      firstDate: DateTime(2020),
      lastDate: DateTime(2100, 12, 31),
    );
    if (picked != null && mounted) setState(() => _from = dayOf(picked));
  }

  Future<void> _pickEnd() async {
    final picked = await showDatePickerSheet(
      context,
      title: '结束日期',
      initial: _to ?? _from ?? DateTime.now(),
      firstDate: DateTime(2020),
      lastDate: DateTime(2100, 12, 31),
    );
    if (picked != null && mounted) setState(() => _to = dayOf(picked));
  }

  void _apply() {
    final from = _from;
    final to = _to;
    if (from != null && to != null && from.isAfter(to)) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('开始日期不能晚于结束日期')));
      return;
    }
    Navigator.of(
      context,
    ).pop(
      SearchFilters(
        from: from,
        to: to,
        spaceId: _spaceId,
        projectStatus: _status,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * 0.85,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Padding(
              padding: EdgeInsets.fromLTRB(20, 10, 20, 0),
              child: SheetHandle(),
            ),
            const Padding(
              padding: EdgeInsets.fromLTRB(20, 18, 20, 0),
              child: Text(
                '筛选',
                style: TextStyle(fontSize: 19, fontWeight: FontWeight.w500),
              ),
            ),
            Flexible(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(20, 14, 20, 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const AppSectionLabel('日期范围'),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Expanded(
                          child: _DateField(
                            key: const Key('search_filter_start'),
                            label: '开始日期',
                            value: _from == null ? '不限' : formatDate(_from!),
                            onTap: _pickStart,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: _DateField(
                            key: const Key('search_filter_end'),
                            label: '结束日期',
                            value: _to == null ? '不限' : formatDate(_to!),
                            onTap: _pickEnd,
                          ),
                        ),
                      ],
                    ),
                    if (_from != null || _to != null)
                      Align(
                        alignment: Alignment.centerRight,
                        child: TextButton(
                          key: const Key('search_filter_clear_date'),
                          onPressed: () => setState(() {
                            _from = null;
                            _to = null;
                          }),
                          child: const Text('清除日期'),
                        ),
                      ),
                    const SizedBox(height: 10),
                    const AppSectionLabel('空间'),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        ChoicePill(
                          key: const Key('search_filter_space_all'),
                          label: '不限',
                          selected: _spaceId == null,
                          onTap: () => setState(() => _spaceId = null),
                        ),
                        for (final space in widget.spaces)
                          ChoicePill(
                            key: ValueKey('search_filter_space_${space.id}'),
                            label: space.name,
                            selected: _spaceId == space.id,
                            onTap: () => setState(() => _spaceId = space.id),
                          ),
                      ],
                    ),
                    const SizedBox(height: 18),
                    const AppSectionLabel('项目状态'),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        ChoicePill(
                          key: const Key('search_filter_status_all'),
                          label: '不限',
                          selected: _status == null,
                          onTap: () => setState(() => _status = null),
                        ),
                        for (final status in ProjectStatus.values)
                          ChoicePill(
                            key: ValueKey(
                              'search_filter_status_${_statusKey(status)}',
                            ),
                            label: projectStatusLabel(status),
                            selected: _status == status,
                            onTap: () => setState(() => _status = status),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
              child: Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      key: const Key('search_filter_reset'),
                      onPressed: () => Navigator.of(
                        context,
                      ).pop(const SearchFilters()),
                      child: const Text('重置'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: FilledButton(
                      key: const Key('search_filter_apply'),
                      onPressed: _apply,
                      child: const Text('应用'),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  static String _statusKey(ProjectStatus status) => switch (status) {
    ProjectStatus.active => 'active',
    ProjectStatus.completed => 'completed',
    ProjectStatus.archived => 'archived',
  };
}

class _DateField extends StatelessWidget {
  const _DateField({
    super.key,
    required this.label,
    required this.value,
    required this.onTap,
  });

  final String label;
  final String value;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;

    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(AppRadius.field),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(
          color: scheme.surface,
          borderRadius: BorderRadius.circular(AppRadius.field),
          border: Border.all(color: scheme.outline),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              label,
              style: TextStyle(fontSize: 11, color: scheme.onSurfaceVariant),
            ),
            const SizedBox(height: 3),
            Text(
              value,
              style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w500),
            ),
          ],
        ),
      ),
    );
  }
}

class _HintCard extends StatelessWidget {
  const _HintCard({
    required this.icon,
    required this.title,
    required this.detail,
  });

  final IconData icon;
  final String title;
  final String detail;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
      decoration: BoxDecoration(
        color: scheme.surface,
        borderRadius: BorderRadius.circular(AppRadius.field),
        border: Border.all(color: scheme.outline),
      ),
      child: Row(
        children: [
          Container(
            width: 28,
            height: 28,
            decoration: BoxDecoration(
              color: scheme.secondaryContainer,
              borderRadius: BorderRadius.circular(9),
            ),
            child: Icon(icon, size: 15, color: scheme.secondary),
          ),
          const SizedBox(width: 10),
          Text(title, style: TextStyle(fontSize: 13, color: scheme.onSurface)),
          Text(
            ' · $detail',
            style: TextStyle(fontSize: 12, color: scheme.onSurfaceVariant),
          ),
        ],
      ),
    );
  }
}

class _ResultCard extends StatelessWidget {
  const _ResultCard({required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return AppCard(
      padding: EdgeInsets.zero,
      child: Column(
        children: [
          for (var i = 0; i < children.length; i++) ...[
            if (i > 0) const Divider(height: 1),
            children[i],
          ],
        ],
      ),
    );
  }
}

class _ResultRow extends StatelessWidget {
  const _ResultRow({
    super.key,
    required this.title,
    required this.subtitle,
    required this.onTap,
    this.trailing,
  });

  final String title;
  final String subtitle;
  final VoidCallback onTap;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;

    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: AppType.body,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    subtitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: AppType.caption,
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 10),
            trailing ??
                Icon(
                  Icons.chevron_right,
                  size: 16,
                  color: scheme.onSurfaceVariant,
                ),
          ],
        ),
      ),
    );
  }
}
