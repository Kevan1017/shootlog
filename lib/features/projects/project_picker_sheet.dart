import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/database/database.dart';
import '../../core/space_kind_icon.dart';
import '../../core/widgets/sheet_handle.dart';
import '../projects/project_providers.dart';
import '../spaces/space_providers.dart';
import 'project_create_sheet.dart';

class ProjectPickerSheet extends ConsumerStatefulWidget {
  const ProjectPickerSheet({
    super.key,
    required this.selected,
    this.multiSelect = true,
    this.title = '选择项目',
  });

  final Set<int> selected;
  final bool multiSelect;
  final String title;

  @override
  ConsumerState<ProjectPickerSheet> createState() => _ProjectPickerSheetState();
}

class _ProjectPickerSheetState extends ConsumerState<ProjectPickerSheet> {
  late final Set<int> _selected = {...widget.selected};

  Future<void> _createProject() async {
    final created = await showModalBottomSheet<int>(
      context: context,
      isScrollControlled: true,
      builder: (_) => const ProjectCreateSheet(),
    );
    if (created == null || !mounted) return;
    if (!widget.multiSelect) {
      Navigator.of(context).pop({created});
      return;
    }
    setState(() => _selected.add(created));
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final projects = ref.watch(projectListProvider).value ?? const <Project>[];
    final spaces = ref.watch(spaceListProvider).value ?? const <Space>[];
    final grouped = <int, List<Project>>{};
    for (final project in projects) {
      grouped.putIfAbsent(project.spaceId, () => []).add(project);
    }

    return SafeArea(
      child: FractionallySizedBox(
        heightFactor: 0.7,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const SheetHandle(),
              const SizedBox(height: 14),
              Row(
                children: [
                  Text(
                    widget.title,
                    style: const TextStyle(
                      fontSize: 19,
                      fontWeight: FontWeight.w500,
                      letterSpacing: -0.2,
                    ),
                  ),
                  const Spacer(),
                  if (widget.multiSelect)
                    Text(
                      '可多选',
                      style: TextStyle(
                        fontSize: 12,
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 8),
              Expanded(
                child: projects.isEmpty
                    ? Center(
                        child: Text(
                          '还没有项目',
                          style: TextStyle(color: scheme.onSurfaceVariant),
                        ),
                      )
                    : ListView(
                        children: [
                          for (final space in spaces)
                            if ((grouped[space.id] ?? const []).isNotEmpty) ...[
                              Padding(
                                padding: const EdgeInsets.fromLTRB(4, 12, 4, 4),
                                child: Row(
                                  children: [
                                    Icon(
                                      spaceKindIcon(space.kind),
                                      size: 14,
                                      color: scheme.onSurfaceVariant,
                                    ),
                                    const SizedBox(width: 6),
                                    Text(
                                      space.name,
                                      style: TextStyle(
                                        fontSize: 11,
                                        letterSpacing: 0.6,
                                        color: scheme.onSurfaceVariant,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              for (final project in grouped[space.id]!)
                                _ProjectCheckRow(
                                  project: project,
                                  checked: _selected.contains(project.id),
                                  onTap: () => _toggle(project.id),
                                ),
                            ],
                        ],
                      ),
              ),
              const SizedBox(height: 8),
              OutlinedButton.icon(
                key: const Key('picker_create_project'),
                onPressed: _createProject,
                icon: const Icon(Icons.add, size: 18),
                label: const Text('新建项目'),
              ),
              if (widget.multiSelect) ...[
                const SizedBox(height: 8),
                FilledButton(
                  key: const Key('picker_done'),
                  onPressed: () => Navigator.of(context).pop(_selected),
                  child: Text('完成（${_selected.length}）'),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  void _toggle(int projectId) {
    if (!widget.multiSelect) {
      Navigator.of(context).pop({projectId});
      return;
    }
    setState(() {
      if (!_selected.add(projectId)) {
        _selected.remove(projectId);
      }
    });
  }
}

class _ProjectCheckRow extends StatelessWidget {
  const _ProjectCheckRow({
    required this.project,
    required this.checked,
    required this.onTap,
  });

  final Project project;
  final bool checked;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;

    return Material(
      color: Colors.transparent,
      child: InkWell(
        key: ValueKey('pick_project_${project.id}'),
        borderRadius: BorderRadius.circular(10),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 9),
          child: Row(
            children: [
              AnimatedContainer(
                duration: const Duration(milliseconds: 140),
                width: 20,
                height: 20,
                decoration: BoxDecoration(
                  color: checked ? scheme.secondary : Colors.transparent,
                  borderRadius: BorderRadius.circular(6),
                  border: Border.all(
                    color: checked ? scheme.secondary : scheme.outline,
                    width: 1.5,
                  ),
                ),
                child: checked
                    ? Icon(
                        Icons.check_rounded,
                        size: 14,
                        color: scheme.onSecondary,
                      )
                    : null,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  project.name,
                  style: const TextStyle(fontSize: 14),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
