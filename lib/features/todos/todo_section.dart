import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/database/database.dart';
import '../../core/format.dart';
import '../../core/theme.dart';
import '../../core/widgets/app_card.dart';
import '../projects/project_providers.dart';
import 'todo_form_sheet.dart';
import 'todo_labels.dart';
import 'todo_providers.dart';

class TodoSection extends ConsumerStatefulWidget {
  const TodoSection({super.key, required this.now});

  /// 由首页每次重建时传入，用来判断逾期；不要在这里读系统时间，
  /// 否则组件被父级复用时会拿到旧时间。
  final DateTime now;

  @override
  ConsumerState<TodoSection> createState() => _TodoSectionState();
}

class _TodoSectionState extends ConsumerState<TodoSection> {
  bool _showDone = false;
  bool? _showLater;

  Future<void> _openForm([Todo? todo]) => showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    builder: (_) => TodoFormSheet(todo: todo),
  );

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final brightness = Theme.of(context).brightness;
    final todos = ref.watch(todoListProvider).value ?? const <Todo>[];
    final projects = ref.watch(projectListProvider).value ?? const <Project>[];
    final projectById = {for (final project in projects) project.id: project};
    final now = widget.now;
    final today = dayOf(now);
    final open = todos.where((todo) => !todo.done).toList();
    final done = todos.where((todo) => todo.done).toList()
      ..sort(
        (a, b) => (b.doneAt ?? b.createdAt).compareTo(a.doneAt ?? a.createdAt),
      );

    final overdue = <Todo>[];
    final dueToday = <Todo>[];
    final later = <Todo>[];
    for (final todo in open) {
      if (_isOverdue(todo, now)) {
        overdue.add(todo);
      } else if (dayOf(todo.dueDate) == today) {
        dueToday.add(todo);
      } else {
        later.add(todo);
      }
    }
    final showLater = _showLater ?? open.length <= 8;

    return AppCard(
      key: const Key('todo_section'),
      padding: const EdgeInsets.fromLTRB(16, 6, 8, 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Text(
                '待办',
                style: TextStyle(fontSize: 15, fontWeight: FontWeight.w500),
              ),
              const Spacer(),
              IconButton(
                key: const Key('add_todo'),
                tooltip: '新建待办',
                visualDensity: VisualDensity.compact,
                icon: const Icon(Icons.add, size: 20),
                onPressed: () => _openForm(),
              ),
            ],
          ),
          if (open.isEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(0, 2, 0, 6),
              child: Text(
                '没有待办',
                style: TextStyle(
                  fontSize: 13,
                  color: scheme.onSurfaceVariant,
                ),
              ),
            )
          else ...[
            if (overdue.isNotEmpty) ...[
              _groupHeader(
                scheme,
                '已逾期',
                overdue.length,
                key: const Key('todo_group_overdue'),
                color: scheme.error,
              ),
              ..._rows(overdue, projectById, now),
            ],
            if (dueToday.isNotEmpty) ...[
              _groupHeader(
                scheme,
                '今天',
                dueToday.length,
                key: const Key('todo_group_today'),
                color: todoTodayColor(brightness),
              ),
              ..._rows(dueToday, projectById, now),
            ],
            if (later.isNotEmpty) ...[
              _groupHeader(
                scheme,
                '之后',
                later.length,
                key: const Key('todo_group_later'),
                onTap: () => setState(() => _showLater = !showLater),
                trailing: Icon(
                  showLater ? Icons.expand_less : Icons.expand_more,
                  size: 16,
                  color: scheme.onSurfaceVariant,
                ),
              ),
              if (showLater) ..._rows(later, projectById, now),
            ],
          ],
          if (done.isNotEmpty) ...[
            const SizedBox(height: 2),
            _groupHeader(
              scheme,
              '已完成',
              done.length,
              key: const Key('toggle_done_todos'),
              color: todoDoneColor(brightness),
              onTap: () => setState(() => _showDone = !_showDone),
              trailing: Icon(
                _showDone ? Icons.expand_less : Icons.expand_more,
                size: 16,
                color: scheme.onSurfaceVariant,
              ),
            ),
            if (_showDone)
              ...done.map(
                (todo) => _TodoRow(
                  todo: todo,
                  meta: _metaOf(todo, projectById, now),
                  overdue: false,
                  onToggle: () =>
                      ref.read(todoActionsProvider).setDone(todo, false),
                  onTap: () => _openForm(todo),
                ),
              ),
          ],
        ],
      ),
    );
  }

  /// 留一分钟宽限，避免刚建好的「现在」立刻显示成逾期。
  bool _isOverdue(Todo todo, DateTime now) =>
      todo.dueDate.isBefore(now.subtract(const Duration(minutes: 1)));

  List<Widget> _rows(
    List<Todo> todos,
    Map<int, Project> projectById,
    DateTime now,
  ) => todos
      .map(
        (todo) => _TodoRow(
          todo: todo,
          meta: _metaOf(todo, projectById, now),
          overdue: _isOverdue(todo, now),
          onToggle: () => ref.read(todoActionsProvider).setDone(todo, true),
          onTap: () => _openForm(todo),
        ),
      )
      .toList();

  Widget _groupHeader(
    ColorScheme scheme,
    String label,
    int count, {
    Key? key,
    Color? color,
    VoidCallback? onTap,
    Widget? trailing,
  }) {
    return InkWell(
      key: key,
      onTap: onTap,
      borderRadius: BorderRadius.circular(8),
      child: Padding(
        padding: const EdgeInsets.only(top: 6, bottom: 2),
        child: Row(
          children: [
            Text(
              label,
              style: TextStyle(
                fontSize: AppType.label,
                letterSpacing: 0.4,
                fontWeight: FontWeight.w500,
                color: color ?? scheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(width: 6),
            Text(
              '$count',
              style: TextStyle(
                fontSize: AppType.label,
                color: color ?? scheme.onSurfaceVariant,
              ),
            ),
            const Spacer(),
            ?trailing,
          ],
        ),
      ),
    );
  }

  String _metaOf(Todo todo, Map<int, Project> projectById, DateTime now) {
    final parts = [
      todoTimeLabel(todo.dueDate, now),
      if (todo.projectId != null)
        projectById[todo.projectId]?.name ?? '已删除项目',
    ];
    return parts.join(' · ');
  }
}

class _TodoRow extends StatelessWidget {
  const _TodoRow({
    required this.todo,
    required this.meta,
    this.overdue = false,
    required this.onToggle,
    required this.onTap,
  });

  final Todo todo;
  final String meta;
  final bool overdue;
  final VoidCallback onToggle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;

    return InkWell(
      key: ValueKey('todo_${todo.id}'),
      borderRadius: BorderRadius.circular(10),
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Row(
          children: [
            IconButton(
              key: ValueKey('toggle_todo_${todo.id}'),
              tooltip: todo.done ? '标记为未完成' : '标记为完成',
              visualDensity: VisualDensity.compact,
              icon: Icon(
                todo.done
                    ? Icons.check_circle_outline
                    : Icons.radio_button_unchecked,
                size: 20,
                color: todo.done ? scheme.tertiary : scheme.onSurfaceVariant,
              ),
              onPressed: onToggle,
            ),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    todo.title,
                    style: TextStyle(
                      fontSize: AppType.body,
                      color: todo.done
                          ? scheme.onSurfaceVariant
                          : scheme.onSurface,
                      decoration: todo.done
                          ? TextDecoration.lineThrough
                          : TextDecoration.none,
                    ),
                  ),
                  if (meta.isNotEmpty) ...[
                    const SizedBox(height: 2),
                    Text(
                      meta,
                      key: ValueKey('todo_meta_${todo.id}'),
                      style: TextStyle(
                        fontSize: AppType.caption,
                        color: overdue
                            ? scheme.error
                            : scheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(width: 4),
          ],
        ),
      ),
    );
  }
}
