import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/database/database.dart';
import '../../core/format.dart';
import '../../core/widgets/app_confirm_sheet.dart';
import '../../core/widgets/app_form_sheet.dart';
import '../../core/widgets/app_toast.dart';
import '../../core/widgets/choice_pill.dart';
import '../../core/widgets/date_time_picker_sheet.dart';
import '../../core/widgets/option_row.dart';
import '../projects/project_picker_sheet.dart';
import '../projects/project_providers.dart';
import 'todo_providers.dart';

class TodoFormSheet extends ConsumerStatefulWidget {
  const TodoFormSheet({super.key, this.todo});

  final Todo? todo;

  @override
  ConsumerState<TodoFormSheet> createState() => _TodoFormSheetState();
}

class _TodoFormSheetState extends ConsumerState<TodoFormSheet> {
  late final _title = TextEditingController(text: widget.todo?.title ?? '');
  late DateTime? _dueDate = widget.todo?.dueDate;
  late int? _projectId = widget.todo?.projectId;
  bool _saving = false;
  bool _reopenOnSave = false;
  String? _error;

  bool get _editing => widget.todo != null;

  @override
  void dispose() {
    _title.dispose();
    super.dispose();
  }

  Future<void> _pickDateTime() async {
    final picked = await showDateTimePickerSheet(
      context,
      initial: _dueDate ?? DateTime.now(),
    );
    if (picked == null) return;
    setState(() => _dueDate = picked);
  }

  void _postponeToTomorrow() {
    final due = _dueDate;
    if (due == null) return;
    final now = DateTime.now();
    setState(() {
      _dueDate = DateTime(
        now.year,
        now.month,
        now.day + 1,
        due.hour,
        due.minute,
      );
      // 顺延意味着“还没做完、改天再做”，保存时一并取消完成状态。
      _reopenOnSave = true;
    });
  }

  Future<void> _pickProject() async {
    final picked = await showModalBottomSheet<Set<int>>(
      context: context,
      isScrollControlled: true,
      builder: (_) => ProjectPickerSheet(
        selected: _projectId == null ? const {} : {_projectId!},
        multiSelect: false,
        title: '选择项目',
      ),
    );
    if (picked != null && picked.isNotEmpty) {
      setState(() => _projectId = picked.first);
    }
  }

  Future<void> _save() async {
    final title = _title.text.trim();
    if (title.isEmpty) {
      setState(() => _error = '请输入待办事项');
      return;
    }
    final dueDate = _dueDate;
    if (dueDate == null) {
      setState(() => _error = '请选择提醒时间');
      return;
    }

    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final actions = ref.read(todoActionsProvider);
      if (_editing) {
        await actions.update(
          widget.todo!.id,
          title: title,
          dueDate: dueDate,
          projectId: _projectId,
          reopen: _reopenOnSave,
        );
      } else {
        await actions.create(
          title: title,
          dueDate: dueDate,
          projectId: _projectId,
        );
      }
      if (mounted) Navigator.of(context).pop();
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _error = '保存失败，请稍后重试';
      });
    }
  }

  Future<void> _delete() async {
    final confirmed = await showAppConfirmSheet(
      context,
      title: '删除待办',
      message: '删除这条待办？5 秒内可在底部点击撤销恢复。',
      confirmLabel: '删除',
      destructive: true,
      icon: Icons.delete_outline,
      confirmKey: const Key('confirm_delete_todo'),
    );
    if (!confirmed || !mounted) return;
    final todo = widget.todo!;
    final actions = ref.read(todoActionsProvider);
    await actions.delete(todo);
    if (!mounted) return;
    showAppToast(
      context,
      '已删除这条待办',
      actionLabel: '撤销',
      onAction: () => actions.restore(todo),
    );
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final projects = ref.watch(projectListProvider).value ?? const <Project>[];
    Project? project;
    for (final item in projects) {
      if (item.id == _projectId) {
        project = item;
        break;
      }
    }

    return AppFormSheet(
      title: _editing ? '编辑待办' : '新建待办',
      onSave: _save,
      saving: _saving,
      error: _error,
      saveKey: const Key('todo_save'),
      footer: _editing
          ? Padding(
              padding: const EdgeInsets.only(top: 4),
              child: TextButton(
                key: const Key('todo_delete'),
                onPressed: _saving ? null : _delete,
                child: Text(
                  '删除待办',
                  style: TextStyle(color: scheme.error),
                ),
              ),
            )
          : null,
      children: [
        TextField(
          key: const Key('todo_title'),
          controller: _title,
          enabled: !_saving,
          decoration: const InputDecoration(labelText: '待办事项'),
        ),
        const SizedBox(height: 14),
        OptionRow(
          key: const Key('todo_date'),
          label: '提醒时间',
          value: _dueDate == null
              ? '选择日期与时间'
              : formatDateTimeMinute(_dueDate!),
          placeholder: _dueDate == null,
          onTap: _saving ? null : _pickDateTime,
        ),
        if (_dueDate != null && _dueDate!.isBefore(DateTime.now())) ...[
          const SizedBox(height: 8),
          Align(
            alignment: Alignment.centerLeft,
            child: ChoicePill(
              key: const Key('postpone_tomorrow'),
              label: '顺延到明天',
              selected: false,
              onTap: _saving ? null : _postponeToTomorrow,
            ),
          ),
        ],
        const SizedBox(height: 14),
        OptionRow(
          key: const Key('todo_project'),
          clearKey: const Key('clear_todo_project'),
          label: '项目',
          value: project?.name ?? '不选择',
          placeholder: project == null,
          onTap: _saving ? null : _pickProject,
          onClear: project == null
              ? null
              : () => setState(() => _projectId = null),
        ),
      ],
    );
  }
}
