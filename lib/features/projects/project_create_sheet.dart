import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/database/database.dart';
import '../../core/space_kind_icon.dart';
import '../../core/widgets/app_form_sheet.dart';
import '../../core/widgets/choice_pill.dart';
import '../../data/repositories/repository_providers.dart';
import '../spaces/space_providers.dart';

/// 在选择项目的地方直接新建项目：只收名字和空间，两项都要自己填。
class ProjectCreateSheet extends ConsumerStatefulWidget {
  const ProjectCreateSheet({super.key});

  @override
  ConsumerState<ProjectCreateSheet> createState() =>
      _ProjectCreateSheetState();
}

class _ProjectCreateSheetState extends ConsumerState<ProjectCreateSheet> {
  final _name = TextEditingController();
  int? _spaceId;
  bool _saving = false;
  String? _error;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final name = _name.text.trim();
    if (name.isEmpty) {
      setState(() => _error = '请输入项目名称');
      return;
    }
    if (_spaceId == null) {
      setState(() => _error = '请选择空间');
      return;
    }

    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final id = await ref
          .read(projectRepositoryProvider)
          .create(name: name, spaceId: _spaceId!);
      if (mounted) Navigator.of(context).pop(id);
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _error = '保存失败，请稍后重试';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final spaces = ref.watch(spaceListProvider).value ?? const <Space>[];

    return AppFormSheet(
      title: '新建项目',
      onSave: _save,
      saving: _saving,
      error: _error,
      saveKey: const Key('create_project_save'),
      children: [
        TextField(
          key: const Key('create_project_name'),
          controller: _name,
          autofocus: true,
          enabled: !_saving,
          decoration: const InputDecoration(labelText: '项目名称'),
          onSubmitted: (_) => _save(),
        ),
        const SizedBox(height: 14),
        Text(
          '空间',
          style: TextStyle(fontSize: 12, color: scheme.onSurfaceVariant),
        ),
        const SizedBox(height: 10),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: spaces.map(_spaceChip).toList(),
        ),
      ],
    );
  }

  Widget _spaceChip(Space space) {
    final scheme = Theme.of(context).colorScheme;
    final selected = _spaceId == space.id;

    return ChoicePill(
      key: ValueKey('create_project_space_${space.id}'),
      label: space.name,
      selected: selected,
      leading: Icon(
        spaceKindIcon(space.kind),
        size: 13,
        color: selected ? scheme.onPrimary : scheme.onSurfaceVariant,
      ),
      onTap: _saving ? null : () => setState(() => _spaceId = space.id),
    );
  }
}
