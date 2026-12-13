import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/database/database.dart';
import '../../core/format.dart';
import '../../core/theme.dart';
import '../../core/widgets/app_card.dart';
import '../../core/widgets/app_empty_state.dart';
import '../../core/widgets/app_section_label.dart';
import '../daily_reports/daily_report_providers.dart';
import '../daily_reports/day_detail_page.dart';
import '../income_records/income_record_form_sheet.dart';
import '../income_records/income_record_providers.dart';
import '../projects/project_detail_page.dart';
import '../projects/project_providers.dart';
import '../spaces/space_providers.dart';

class SearchPage extends ConsumerStatefulWidget {
  const SearchPage({super.key});

  @override
  ConsumerState<SearchPage> createState() => _SearchPageState();
}

class _SearchPageState extends ConsumerState<SearchPage> {
  final _controller = TextEditingController();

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

  static bool _hit(String? value, String query) =>
      value != null && value.toLowerCase().contains(query);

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

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final query = _controller.text.trim();
    final q = query.toLowerCase();

    final reports =
        ref.watch(dailyReportsProvider).value ?? const <DailyReport>[];
    final projects = ref.watch(projectListProvider).value ?? const <Project>[];
    final incomes =
        ref.watch(allIncomeRecordsProvider).value ?? const <IncomeRecord>[];
    final spaces = ref.watch(spaceListProvider).value ?? const <Space>[];

    final spaceById = {for (final space in spaces) space.id: space};
    final projectById = {for (final project in projects) project.id: project};

    final matchedReports = q.isEmpty
        ? const <DailyReport>[]
        : reports
              .where(
                (report) => _hit(report.title, q) || _hit(report.content, q),
              )
              .toList();
    final matchedProjects = q.isEmpty
        ? const <Project>[]
        : projects
              .where(
                (project) =>
                    _hit(project.name, q) || _hit(project.clientName, q),
              )
              .toList();
    final matchedIncomes = q.isEmpty
        ? const <IncomeRecord>[]
        : incomes
              .where(
                (record) => _hit(record.note, q) || _hit(record.event, q),
              )
              .toList();

    return Scaffold(
      appBar: AppBar(
        titleSpacing: 0,
        title: Padding(
          padding: const EdgeInsets.only(right: 16),
          child: TextField(
            key: const Key('search_field'),
            controller: _controller,
            autofocus: true,
            textInputAction: TextInputAction.search,
            onChanged: (_) => setState(() {}),
            style: const TextStyle(fontSize: AppType.body),
            decoration: InputDecoration(
              hintText: '搜索日志、项目、收入',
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
        ),
      ),
      body: q.isEmpty
          ? _buildHints(scheme)
          : _buildResults(
              scheme: scheme,
              total:
                  matchedReports.length +
                  matchedProjects.length +
                  matchedIncomes.length,
              reports: matchedReports,
              projects: matchedProjects,
              incomes: matchedIncomes,
              spaceById: spaceById,
              projectById: projectById,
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
            '输入关键词，同时搜索日报、项目和收入',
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
          icon: Icons.folder_outlined,
          title: '项目',
          detail: '名称与客户',
        ),
        const SizedBox(height: 10),
        _HintCard(
          icon: Icons.account_balance_wallet_outlined,
          title: '收入',
          detail: '事件与备注',
        ),
      ],
    );
  }

  Widget _buildResults({
    required ColorScheme scheme,
    required int total,
    required List<DailyReport> reports,
    required List<Project> projects,
    required List<IncomeRecord> incomes,
    required Map<int, Space> spaceById,
    required Map<int, Project> projectById,
  }) {
    if (total == 0) {
      return const AppEmptyState(
        topPadding: 80,
        icon: Icons.search_off,
        title: '没有找到相关内容',
        hint: '换个关键词试试',
      );
    }

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
      children: [
        Text(
          '找到 $total 条结果',
          key: const Key('search_result_count'),
          style: TextStyle(fontSize: 12, color: scheme.onSurfaceVariant),
        ),
        if (reports.isNotEmpty) ...[
          const SizedBox(height: 14),
          AppSectionLabel('日志 · ${reports.length}'),
          const SizedBox(height: 8),
          _ResultCard(
            children: [
              for (final report in reports)
                _ResultRow(
                  key: ValueKey('search_report_${report.id}'),
                  title: report.title,
                  subtitle: _reportMeta(report),
                  onTap: () => _openReport(report),
                ),
            ],
          ),
        ],
        if (projects.isNotEmpty) ...[
          const SizedBox(height: 18),
          AppSectionLabel('项目 · ${projects.length}'),
          const SizedBox(height: 8),
          _ResultCard(
            children: [
              for (final project in projects)
                _ResultRow(
                  key: ValueKey('search_project_${project.id}'),
                  title: project.name,
                  subtitle: _projectMeta(project, spaceById[project.spaceId]),
                  onTap: () => _openProject(project),
                ),
            ],
          ),
        ],
        if (incomes.isNotEmpty) ...[
          const SizedBox(height: 18),
          AppSectionLabel('收入 · ${incomes.length}'),
          const SizedBox(height: 8),
          _ResultCard(
            children: [
              for (final record in incomes)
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
          Text(
            title,
            style: TextStyle(fontSize: 13, color: scheme.onSurface),
          ),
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
