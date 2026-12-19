import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/database/database.dart';
import '../../core/database/enums.dart';
import '../../core/format.dart';
import '../../core/labels.dart';
import '../../core/theme.dart';
import '../../core/widgets/app_card.dart';
import '../../core/widgets/app_confirm_sheet.dart';
import '../../core/widgets/app_loading.dart';
import '../../core/widgets/app_menu_sheet.dart';
import '../../core/widgets/app_section_label.dart';
import '../../core/widgets/app_toast.dart';
import '../../core/widgets/space_tag.dart';
import '../../core/widgets/undo_toast.dart';
import '../../data/repositories/repository_providers.dart';
import '../../data/repositories/work_log_repository.dart';
import '../income_records/income_record_form_sheet.dart';
import '../income_records/income_record_providers.dart';
import '../spaces/space_providers.dart';
import '../work_logs/cross_night.dart';
import '../work_logs/work_log_form_sheet.dart';
import '../work_logs/work_log_providers.dart';
import '../work_logs/work_log_summary.dart';
import '../work_logs/work_segment_rows.dart';
import 'project_form_page.dart';
import 'project_providers.dart';

class ProjectDetailPage extends ConsumerStatefulWidget {
  const ProjectDetailPage({super.key, required this.projectId});

  final int projectId;

  @override
  ConsumerState<ProjectDetailPage> createState() => _ProjectDetailPageState();
}

class _ProjectDetailPageState extends ConsumerState<ProjectDetailPage> {
  final ValueNotifier<int?> _openLogId = ValueNotifier<int?>(null);
  ({int id, String message, VoidCallback onUndo})? _undoToast;
  int _toastSeq = 0;

  @override
  void dispose() {
    _openLogId.dispose();
    super.dispose();
  }

  void _showUndoToast(String message, VoidCallback onUndo) {
    setState(() {
      _toastSeq += 1;
      _undoToast = (id: _toastSeq, message: message, onUndo: onUndo);
    });
  }

  void _dismissUndoToast(int id) {
    if (!mounted || _undoToast?.id != id) return;
    setState(() => _undoToast = null);
  }

  void _openLogSheet(BuildContext context) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (_) => WorkLogFormSheet(projectId: widget.projectId),
    );
  }

  void _openIncomeSheet(BuildContext context, [IncomeRecord? record]) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (_) =>
          IncomeRecordFormSheet(projectId: widget.projectId, record: record),
    );
  }

  Future<void> _openStatusMenu(BuildContext context, Project project) async {
    final next = await showAppMenuSheet<ProjectStatus>(
      context,
      title: '项目状态',
      items: [
        if (project.status != ProjectStatus.active)
          const AppMenuItem<ProjectStatus>(
            value: ProjectStatus.active,
            label: '恢复为进行中',
            icon: Icons.play_circle_outline,
            key: Key('status_active'),
          ),
        if (project.status != ProjectStatus.completed)
          const AppMenuItem<ProjectStatus>(
            value: ProjectStatus.completed,
            label: '标记为已完成',
            icon: Icons.check_circle_outline,
            key: Key('status_completed'),
          ),
        if (project.status != ProjectStatus.archived)
          const AppMenuItem<ProjectStatus>(
            value: ProjectStatus.archived,
            label: '归档',
            icon: Icons.archive_outlined,
            key: Key('status_archived'),
          ),
      ],
    );
    if (next == null || !context.mounted) return;

    final updated = await ref
        .read(projectRepositoryProvider)
        .update(project.copyWith(status: next));
    if (!context.mounted) return;
    showAppToast(
      context,
      updated
          ? switch (next) {
              ProjectStatus.active => '已恢复为进行中',
              ProjectStatus.completed => '已标记为已完成',
              ProjectStatus.archived => '已归档',
            }
          : '状态更新失败，请稍后重试',
    );
  }

  Future<void> _deleteProject(BuildContext context, Project project) async {
    final confirmed = await showAppConfirmSheet(
      context,
      title: '删除项目',
      message:
          '删除「${project.name}」后不可恢复。项目下的加班和收入记录会一并删除，'
          '相关待办会保留但不再关联项目。',
      confirmLabel: '删除',
      destructive: true,
      icon: Icons.delete_outline,
      confirmKey: const Key('confirm_delete_project'),
    );
    if (!confirmed || !context.mounted) return;

    final deleted = await ref
        .read(projectRepositoryProvider)
        .delete(project.id);
    if (!context.mounted) return;
    if (deleted > 0) {
      Navigator.of(context).pop();
    } else {
      showAppToast(context, '删除失败，请稍后重试');
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final projectAsync = ref.watch(projectProvider(widget.projectId));
    final logsAsync = ref.watch(workLogsProvider(widget.projectId));
    final incomesAsync = ref.watch(incomeRecordsProvider(widget.projectId));
    final project = projectAsync.value;
    final space = project == null
        ? null
        : ref.watch(spaceProvider(project.spaceId)).value;

    if (projectAsync.isLoading && project == null) {
      return Scaffold(
        appBar: AppBar(title: const Text('项目详情')),
        body: const Center(child: AppSpinner(size: 22)),
      );
    }
    if (project == null) {
      return Scaffold(
        appBar: AppBar(title: const Text('项目详情')),
        body: const Center(child: Text('项目不存在')),
      );
    }

    final logs = logsAsync.value ?? const <WorkLog>[];
    final incomes = incomesAsync.value ?? const <IncomeRecord>[];
    final isPersonal = space?.kind == SpaceKind.personal;
    final undoToast = _undoToast;
    final unreceived = incomes
        .where((r) => !r.received)
        .fold(0, (sum, r) => sum + r.amount);
    final emptyRecords = Padding(
      padding: const EdgeInsets.symmetric(vertical: 28),
      child: Center(
        child: Text('还没有记录', style: TextStyle(color: scheme.onSurfaceVariant)),
      ),
    );

    return Scaffold(
      appBar: AppBar(
        title: const Text('项目详情'),
        actions: [
          IconButton(
            key: const Key('edit_project'),
            tooltip: '编辑项目',
            icon: const Icon(Icons.edit_outlined),
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => ProjectFormPage(project: project),
              ),
            ),
          ),
          IconButton(
            key: const Key('project_status_menu'),
            tooltip: '项目状态',
            icon: const Icon(Icons.more_horiz),
            onPressed: () => _openStatusMenu(context, project),
          ),
          IconButton(
            key: const Key('delete_project'),
            tooltip: '删除项目',
            icon: Icon(Icons.delete_outline, color: scheme.error),
            onPressed: () => _deleteProject(context, project),
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: Stack(
        children: [
          ListView(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
            children: [
              _ProjectHeader(project: project, space: space),
              const SizedBox(height: 16),
              Row(
                children: isPersonal
                    ? [
                        _StatCard(
                          value: formatYuan(
                            incomes.fold(0, (sum, r) => sum + r.amount),
                          ),
                          label: '累计收入',
                        ),
                        const SizedBox(width: 8),
                        _StatCard(value: formatYuan(unreceived), label: '未结清'),
                      ]
                    : [
                        _StatCard(
                          value: formatHours(totalMinutes(logs)),
                          label: '总计加班',
                        ),
                      ],
              ),
              const SizedBox(height: 20),
              const AppSectionLabel('记录'),
              const SizedBox(height: 8),
              if (isPersonal)
                ...incomes.isEmpty
                    ? [emptyRecords]
                    : incomes.map((record) => _IncomeRow(record: record))
              else
                ...logs.isEmpty
                    ? [emptyRecords]
                    : logs.map(
                        (log) => _LogRow(
                          key: ValueKey(log.id),
                          log: log,
                          openLogId: _openLogId,
                          showUndoToast: _showUndoToast,
                        ),
                      ),
            ],
          ),
          if (undoToast != null)
            Positioned(
              left: 16,
              right: 16,
              bottom: 12,
              child: UndoToast(
                key: ValueKey('undo_toast_${undoToast.id}'),
                message: undoToast.message,
                onUndo: undoToast.onUndo,
                onDismissed: () => _dismissUndoToast(undoToast.id),
              ),
            ),
        ],
      ),
      bottomNavigationBar: SafeArea(
        minimum: const EdgeInsets.fromLTRB(16, 8, 16, 16),
        child: FilledButton(
          key: Key(isPersonal ? 'add_income' : 'log_work'),
          onPressed: () =>
              isPersonal ? _openIncomeSheet(context) : _openLogSheet(context),
          child: Text(isPersonal ? '记一笔收入' : '记加班'),
        ),
      ),
    );
  }
}

class _ProjectHeader extends StatelessWidget {
  const _ProjectHeader({required this.project, required this.space});

  final Project project;
  final Space? space;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final meta = [
      if (project.clientName != null) '客户：${project.clientName}',
      projectStatusLabel(project.status),
    ].join(' · ');

    return AppCard(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            project.name,
            style: const TextStyle(
              fontSize: 22,
              fontWeight: FontWeight.w500,
              letterSpacing: -0.4,
            ),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              if (space != null) SpaceTag(space: space!),
              if (space != null) const SizedBox(width: 8),
              Expanded(
                child: Text(
                  meta,
                  style: TextStyle(
                    fontSize: 12,
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ),
            ],
          ),
          if (project.startDate != null) ...[
            const SizedBox(height: 8),
            Text(
              '项目时间：${formatDateRange(project.startDate!, project.endDate)}',
              style: const TextStyle(fontSize: 13),
            ),
          ],
          if (project.location != null && project.location!.isNotEmpty) ...[
            const SizedBox(height: 6),
            Text(
              '项目地点：${project.location}',
              style: const TextStyle(fontSize: 13),
            ),
          ],
          if (project.contractAmount != null) ...[
            const SizedBox(height: 8),
            Text(
              '合同金额：${formatYuan(project.contractAmount!)}',
              style: const TextStyle(fontSize: 13),
            ),
          ],
        ],
      ),
    );
  }
}

class _StatCard extends StatelessWidget {
  const _StatCard({required this.value, required this.label});

  final String value;
  final String label;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;

    return Expanded(
      child: AppCard(
        padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 6),
        child: Column(
          children: [
            Text(
              value,
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w500),
            ),
            const SizedBox(height: 3),
            Text(
              label,
              style: TextStyle(fontSize: 11, color: scheme.onSurfaceVariant),
            ),
          ],
        ),
      ),
    );
  }
}

class _LogRow extends ConsumerWidget {
  const _LogRow({
    super.key,
    required this.log,
    required this.openLogId,
    required this.showUndoToast,
  });

  final WorkLog log;
  final ValueNotifier<int?> openLogId;
  final void Function(String message, VoidCallback onUndo) showUndoToast;

  Future<void> _delete(WidgetRef ref) async {
    final repository = ref.read(workLogRepositoryProvider);
    final segments = await repository.getSegments(log.id);
    final inputs = segments
        .map(
          (segment) => WorkLogSegmentInput(
            startMinute: segment.startMinute,
            endMinute: segment.endMinute,
            autoMinutes: segment.autoMinutes,
            minutes: segment.minutes,
          ),
        )
        .toList();

    await repository.delete(log.id);
    if (openLogId.value == log.id) {
      openLogId.value = null;
    }
    showUndoToast(
      '已删除这条加班',
      () => repository.createWithSegments(
        projectId: log.projectId,
        date: log.date,
        segments: inputs,
        note: log.note,
        attachmentPath: log.attachmentPath,
      ),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scheme = Theme.of(context).colorScheme;
    final note = log.note ?? '';
    final segments =
        ref.watch(workLogSegmentsProvider(log.id)).value ??
        const <WorkLogSegment>[];
    final breakdown = dayWorkBreakdown([log], {log.id: segments});

    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(16),
        child: _SwipeDeleteRow(
          logId: log.id,
          openLogId: openLogId,
          actionKey: ValueKey('delete_log_${log.id}'),
          onDelete: () => _delete(ref),
          child: Material(
            color: scheme.surface,
            child: InkWell(
              key: ValueKey('edit_log_${log.id}'),
              onTap: () => showModalBottomSheet<void>(
                context: context,
                isScrollControlled: true,
                builder: (_) =>
                    WorkLogFormSheet(projectId: log.projectId, log: log),
              ),
              child: Container(
                padding: const EdgeInsets.fromLTRB(12, 11, 12, 11),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: scheme.outlineVariant),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Text(
                          '${log.date.month}/${log.date.day}',
                          style: const TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w500,
                            fontFeatures: [FontFeature.tabularFigures()],
                          ),
                        ),
                        const SizedBox(width: 3),
                        Text(
                          weekdayLabel(log.date),
                          style: TextStyle(
                            fontSize: 11,
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            '加班：共 ${formatHours(breakdown.totalMinutes)}',
                            textAlign: TextAlign.right,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w500,
                              color: scheme.onSurfaceVariant,
                              fontFeatures: const [
                                FontFeature.tabularFigures(),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                    if (breakdown.rows.isNotEmpty) ...[
                      const SizedBox(height: 6),
                      WorkSegmentRows(breakdown: breakdown),
                    ],
                    if (note.isNotEmpty) ...[
                      const SizedBox(height: 7),
                      Text(
                        note,
                        style: TextStyle(
                          fontSize: 11,
                          height: 1.5,
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// 左滑露出右侧删除按钮的列表行。
class _SwipeDeleteRow extends StatefulWidget {
  const _SwipeDeleteRow({
    required this.child,
    required this.actionKey,
    required this.onDelete,
    required this.logId,
    required this.openLogId,
  });

  final Widget child;
  final Key actionKey;
  final VoidCallback onDelete;
  final int logId;
  final ValueNotifier<int?> openLogId;

  @override
  State<_SwipeDeleteRow> createState() => _SwipeDeleteRowState();
}

class _SwipeDeleteRowState extends State<_SwipeDeleteRow>
    with SingleTickerProviderStateMixin {
  static const _actionWidth = 76.0;

  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 180),
  );

  @override
  void initState() {
    super.initState();
    widget.openLogId.addListener(_handleOpenChange);
  }

  @override
  void didUpdateWidget(covariant _SwipeDeleteRow oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.openLogId != widget.openLogId) {
      oldWidget.openLogId.removeListener(_handleOpenChange);
      widget.openLogId.addListener(_handleOpenChange);
    }
    if (oldWidget.logId != widget.logId) {
      _controller.value = 0;
    }
  }

  @override
  void dispose() {
    widget.openLogId.removeListener(_handleOpenChange);
    _controller.dispose();
    super.dispose();
  }

  void _handleOpenChange() {
    if (widget.openLogId.value != widget.logId && _controller.value > 0) {
      _controller.animateTo(
        0,
        duration: const Duration(milliseconds: 160),
        curve: Curves.easeOutCubic,
      );
    }
  }

  void _onDragUpdate(DragUpdateDetails details) {
    final next = (_controller.value - details.delta.dx / _actionWidth).clamp(
      0.0,
      1.0,
    );
    _controller.value = next;
    if (next > 0 && widget.openLogId.value != widget.logId) {
      widget.openLogId.value = widget.logId;
    }
  }

  void _onDragEnd(DragEndDetails details) {
    final velocity = details.primaryVelocity ?? 0;
    final shouldOpen = velocity < -300
        ? true
        : velocity > 300
        ? false
        : _controller.value > 0.4;
    _controller.animateTo(
      shouldOpen ? 1 : 0,
      duration: const Duration(milliseconds: 180),
      curve: Curves.easeOutCubic,
    );
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;

    return AnimatedBuilder(
      animation: _controller,
      builder: (context, _) {
        final progress = _controller.value;
        final open = progress > 0.01;

        return TapRegion(
          onTapOutside: (_) {
            if (_controller.value > 0) {
              _controller.animateTo(
                0,
                duration: const Duration(milliseconds: 160),
                curve: Curves.easeOutCubic,
              );
            }
          },
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: open
                ? () => _controller.animateTo(
                    0,
                    duration: const Duration(milliseconds: 160),
                    curve: Curves.easeOutCubic,
                  )
                : null,
            onHorizontalDragUpdate: _onDragUpdate,
            onHorizontalDragEnd: _onDragEnd,
            child: Stack(
              children: [
                AbsorbPointer(absorbing: open, child: widget.child),
                Positioned(
                  top: 0,
                  bottom: 0,
                  right: 0,
                  child: SizedBox(
                    width: _actionWidth * progress,
                    child: Material(
                      color: scheme.error,
                      child: InkWell(
                        key: widget.actionKey,
                        onTap: widget.onDelete,
                        child: Center(
                          child: Opacity(
                            opacity: ((progress - 0.5) / 0.5).clamp(0.0, 1.0),
                            child: Icon(
                              Icons.delete_outline,
                              size: 20,
                              color: scheme.onError,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _IncomeRow extends ConsumerWidget {
  const _IncomeRow({required this.record});

  final IncomeRecord record;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scheme = Theme.of(context).colorScheme;
    final meta = [
      if (record.event != null && record.event!.isNotEmpty) record.event!,
      if (record.note != null && record.note!.isNotEmpty) record.note!,
    ].join(' · ');

    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      decoration: BoxDecoration(
        color: scheme.surface,
        borderRadius: BorderRadius.circular(AppRadius.field),
        border: Border.all(color: scheme.outline),
      ),
      child: InkWell(
        key: ValueKey('income_${record.id}'),
        borderRadius: BorderRadius.circular(AppRadius.field),
        onTap: () => showModalBottomSheet<void>(
          context: context,
          isScrollControlled: true,
          builder: (_) => IncomeRecordFormSheet(
            projectId: record.projectId,
            record: record,
          ),
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          child: Row(
            children: [
              Container(
                width: 6,
                height: 6,
                decoration: BoxDecoration(
                  color: scheme.secondary,
                  shape: BoxShape.circle,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${formatDate(record.date)} · ${formatYuan(record.amount)}',
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                    if (meta.isNotEmpty) ...[
                      const SizedBox(height: 2),
                      Text(
                        meta,
                        style: TextStyle(
                          fontSize: 11.5,
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              if (record.received)
                Text(
                  '已结款',
                  style: TextStyle(fontSize: 12, color: scheme.tertiary),
                )
              else
                TextButton(
                  key: ValueKey('receive_income_${record.id}'),
                  onPressed: () => ref
                      .read(incomeRecordRepositoryProvider)
                      .markReceived(record.id, DateTime.now()),
                  style: TextButton.styleFrom(
                    minimumSize: Size.zero,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 6,
                      vertical: 2,
                    ),
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                  child: const Text('标记结款', style: TextStyle(fontSize: 12)),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
