import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/database/database.dart';
import '../../core/database/enums.dart';
import '../../core/format.dart';
import '../../core/space_color.dart';
import '../../core/space_kind_icon.dart';
import '../../core/theme.dart';
import '../../core/widgets/app_card.dart';
import '../../core/widgets/app_empty_state.dart';
import '../../core/widgets/app_loading.dart';
import '../../core/widgets/space_tag.dart';
import '../../core/widgets/tap_card.dart';
import '../spaces/space_providers.dart';
import '../work_logs/work_log_providers.dart';
import '../work_logs/work_log_summary.dart';
import 'project_detail_page.dart';
import 'project_providers.dart';

class ProjectListView extends ConsumerStatefulWidget {
  const ProjectListView({
    super.key,
    required this.spaceFilter,
    required this.onSpaceFilterChanged,
  });

  final int? spaceFilter;
  final ValueChanged<int?> onSpaceFilterChanged;

  @override
  ConsumerState<ProjectListView> createState() => _ProjectListViewState();
}

class _ProjectListViewState extends ConsumerState<ProjectListView> {
  bool _showCompleted = false;
  bool _showArchived = false;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final projectsAsync = ref.watch(projectListProvider);
    final spaces = ref.watch(spaceListProvider).value ?? const <Space>[];
    final logs = ref.watch(allWorkLogsProvider).value ?? const <WorkLog>[];
    final projects = projectsAsync.value ?? const <Project>[];
    final spaceById = {for (final space in spaces) space.id: space};
    final visible = widget.spaceFilter == null
        ? projects
        : projects.where((p) => p.spaceId == widget.spaceFilter).toList();
    final active = <Project>[];
    final completed = <Project>[];
    final archived = <Project>[];
    for (final project in visible) {
      switch (project.status) {
        case ProjectStatus.active:
          active.add(project);
        case ProjectStatus.completed:
          completed.add(project);
        case ProjectStatus.archived:
          archived.add(project);
      }
    }
    for (final group in [active, completed, archived]) {
      group.sort(_byStartThenCreated);
    }

    if (projectsAsync.isLoading && projectsAsync.value == null) {
      return const Center(child: AppSpinner(size: 22));
    }

    return ListView(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.lg,
        AppSpacing.xs,
        AppSpacing.lg,
        96,
      ),
      children: [
        _OverviewCard(
          minutes: minutesInMonth(logs, DateTime.now()),
          projectCount: projects.length,
        ),
        const SizedBox(height: 16),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            _pill(label: '全部', spaceId: null),
            ...spaces.map(
              (space) =>
                  _pill(label: space.name, spaceId: space.id, space: space),
            ),
          ],
        ),
        const SizedBox(height: 12),
        if (projectsAsync.hasError && projects.isEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 24),
            child: Center(
              child: Text(
                '项目加载失败',
                style: TextStyle(color: scheme.onSurfaceVariant),
              ),
            ),
          )
        else if (visible.isEmpty)
          AppEmptyState(
            topPadding: 56,
            icon: Icons.movie_filter_outlined,
            title: projects.isNotEmpty ? '当前空间下没有项目' : '还没有项目',
            hint: projects.isEmpty ? '点右下角「新建项目」开始记录' : null,
          )
        else ...[
          if (active.isNotEmpty) ...[
            _groupHeader(
              '进行中',
              active.length,
              key: const Key('project_group_active'),
            ),
            ..._cards(active, spaceById),
          ],
          if (completed.isNotEmpty) ...[
            _groupHeader(
              '已完成',
              completed.length,
              key: const Key('project_group_completed'),
              onTap: () => setState(() => _showCompleted = !_showCompleted),
              trailing: _chevron(_showCompleted),
            ),
            if (_showCompleted) ...[
              const SizedBox(height: AppSpacing.sm),
              ..._cards(completed, spaceById),
            ],
          ],
          if (archived.isNotEmpty) ...[
            _groupHeader(
              '已归档',
              archived.length,
              key: const Key('project_group_archived'),
              onTap: () => setState(() => _showArchived = !_showArchived),
              trailing: _chevron(_showArchived),
            ),
            if (_showArchived) ...[
              const SizedBox(height: AppSpacing.sm),
              ..._cards(archived, spaceById),
            ],
          ],
        ],
      ],
    );
  }

  int _byStartThenCreated(Project a, Project b) {
    final aStart = a.startDate;
    final bStart = b.startDate;
    if (aStart != null && bStart != null) {
      final byStart = bStart.compareTo(aStart);
      if (byStart != 0) return byStart;
    } else if (aStart != null) {
      return -1;
    } else if (bStart != null) {
      return 1;
    }
    return b.createdAt.compareTo(a.createdAt);
  }

  List<Widget> _cards(List<Project> projects, Map<int, Space> spaceById) =>
      projects
          .map(
            (project) => Padding(
              padding: const EdgeInsets.only(bottom: AppSpacing.md),
              child: _ProjectCard(
                project: project,
                space: spaceById[project.spaceId],
                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => ProjectDetailPage(projectId: project.id),
                  ),
                ),
              ),
            ),
          )
          .toList();

  Widget _groupHeader(
    String label,
    int count, {
    Key? key,
    VoidCallback? onTap,
    Widget? trailing,
  }) {
    final scheme = Theme.of(context).colorScheme;
    final collapsible = onTap != null;
    return InkWell(
      key: key,
      onTap: onTap,
      borderRadius: BorderRadius.circular(8),
      child: ConstrainedBox(
        constraints: BoxConstraints(minHeight: collapsible ? 36 : 0),
        child: Padding(
          padding: collapsible
              ? const EdgeInsets.symmetric(vertical: 8)
              : const EdgeInsets.only(top: 6, bottom: 2),
          child: Row(
            children: [
              Text(
                label,
                style: TextStyle(
                  fontSize: 11,
                  letterSpacing: 0.4,
                  fontWeight: FontWeight.w500,
                  color: scheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(width: 6),
              Text(
                '$count',
                style: TextStyle(fontSize: 11, color: scheme.onSurfaceVariant),
              ),
              const Spacer(),
              ?trailing,
            ],
          ),
        ),
      ),
    );
  }

  Widget _chevron(bool expanded) => Icon(
    expanded ? Icons.expand_less : Icons.expand_more,
    size: 16,
    color: Theme.of(context).colorScheme.onSurfaceVariant,
  );

  Widget _pill({required String label, required int? spaceId, Space? space}) {
    final scheme = Theme.of(context).colorScheme;
    final selected = widget.spaceFilter == spaceId;
    final accent = space == null
        ? scheme.primary
        : spaceColor(space.color, Theme.of(context).brightness);

    return Material(
      key: ValueKey('space_filter_${spaceId ?? 'all'}'),
      color: selected ? accent : scheme.surface,
      shape: StadiumBorder(
        side: BorderSide(color: selected ? accent : scheme.outline),
      ),
      child: InkWell(
        customBorder: const StadiumBorder(),
        onTap: () => widget.onSpaceFilterChanged(spaceId),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (space != null) ...[
                Icon(
                  spaceKindIcon(space.kind),
                  size: 12,
                  color: selected ? onSpaceColor(accent) : accent,
                ),
                const SizedBox(width: 6),
              ],
              Text(
                label,
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w500,
                  color: selected
                      ? onSpaceColor(accent)
                      : scheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _OverviewCard extends StatelessWidget {
  const _OverviewCard({required this.minutes, required this.projectCount});

  final int minutes;
  final int projectCount;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;

    return AppCard(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.lg,
        AppSpacing.md,
        AppSpacing.lg,
        AppSpacing.md,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '本月',
            style: TextStyle(
              fontSize: AppType.label,
              letterSpacing: 1.2,
              color: scheme.onSurfaceVariant,
            ),
          ),
          Row(
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              Text(
                formatHoursValue(minutes),
                style: const TextStyle(
                  fontSize: AppType.display,
                  fontWeight: FontWeight.w600,
                  letterSpacing: -1,
                ),
              ),
              const SizedBox(width: 5),
              Text(
                '小时',
                style: TextStyle(
                  fontSize: AppType.caption,
                  color: scheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
          Text(
            '$projectCount 个项目',
            style: TextStyle(
              fontSize: AppType.caption,
              color: scheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }
}

class _ProjectCard extends StatelessWidget {
  const _ProjectCard({
    required this.project,
    required this.space,
    required this.onTap,
  });

  final Project project;
  final Space? space;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final meta = [
      if (project.startDate != null)
        formatDateRange(project.startDate!, project.endDate),
      if (project.location != null && project.location!.isNotEmpty)
        '地点：${project.location}',
      if (project.clientName != null) '客户：${project.clientName}',
      if (project.contractAmount != null)
        '合同 ${formatYuan(project.contractAmount!)}',
    ].join(' · ');

    return TapCard(
      key: ValueKey('project_${project.id}'),
      onTap: onTap,
      padding: const EdgeInsets.fromLTRB(14, 12, 10, 12),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  project.name,
                  style: const TextStyle(
                    fontSize: AppType.body,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                if (meta.isNotEmpty) ...[
                  const SizedBox(height: 3),
                  Text(
                    meta,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 12,
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ],
            ),
          ),
          if (space != null) SpaceTag(space: space!),
          const SizedBox(width: 4),
          Icon(Icons.chevron_right, size: 18, color: scheme.onSurfaceVariant),
        ],
      ),
    );
  }
}
