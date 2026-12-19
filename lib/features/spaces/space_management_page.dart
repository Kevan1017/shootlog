import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/database/database.dart';
import '../../core/database/enums.dart';
import '../../core/labels.dart';
import '../../core/space_color.dart';
import '../../core/space_kind_icon.dart';
import '../../core/theme.dart';
import '../../core/widgets/app_card.dart';
import '../../core/widgets/app_confirm_sheet.dart';
import '../../core/widgets/app_empty_state.dart';
import '../../core/widgets/app_form_sheet.dart';
import '../../core/widgets/app_section_label.dart';
import '../../core/widgets/app_toast.dart';
import '../../data/repositories/repository_providers.dart';
import '../projects/project_providers.dart';
import 'space_providers.dart';

const _palette = [
  '#3B5BDB',
  '#B45309',
  '#0F766E',
  '#BE123C',
  '#475569',
  '#6D28D9',
];

class SpaceManagementPage extends ConsumerWidget {
  const SpaceManagementPage({super.key});

  Future<void> _edit(
    BuildContext context,
    WidgetRef ref,
    List<Space> spaces, {
    Space? space,
  }) async {
    final draft = await showModalBottomSheet<_SpaceDraft>(
      context: context,
      isScrollControlled: true,
      builder: (_) => _SpaceFormSheet(space: space),
    );
    if (draft == null || !context.mounted) return;

    final repository = ref.read(spaceRepositoryProvider);
    try {
      if (space == null) {
        var nextOrder = 0;
        for (final item in spaces) {
          if (item.sortOrder >= nextOrder) nextOrder = item.sortOrder + 1;
        }
        await repository.create(
          name: draft.name,
          color: draft.color,
          kind: draft.kind,
          sortOrder: nextOrder,
        );
      } else {
        await repository.rename(space.id, draft.name);
        if (draft.color != space.color) {
          await repository.updateColor(space.id, draft.color);
        }
        if (draft.kind != space.kind) {
          await repository.updateKind(space.id, draft.kind);
        }
      }
    } catch (_) {
      if (!context.mounted) return;
      showAppToast(context, '空间名称已存在', tone: AppToastTone.error);
    }
  }

  Future<void> _delete(
    BuildContext context,
    WidgetRef ref,
    Space space,
    int projectCount,
  ) async {
    if (projectCount > 0) {
      showAppToast(
        context,
        '「${space.name}」下还有 $projectCount 个项目，不能删除',
        tone: AppToastTone.error,
      );
      return;
    }

    final confirmed = await showAppConfirmSheet(
      context,
      title: '删除空间',
      message: '「${space.name}」下没有项目，确认删除？',
      confirmLabel: '删除',
      destructive: true,
      icon: Icons.delete_outline,
      confirmKey: const Key('confirm_delete_space'),
    );
    if (!confirmed) return;

    final deleted = await ref.read(spaceRepositoryProvider).delete(space.id);
    if (!deleted && context.mounted) {
      showAppToast(context, '删除失败，请稍后重试', tone: AppToastTone.error);
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final spaces = ref.watch(spaceListProvider).value ?? const <Space>[];
    final projects = ref.watch(projectListProvider).value ?? const <Project>[];
    final counts = <int, int>{};
    for (final project in projects) {
      counts.update(project.spaceId, (value) => value + 1, ifAbsent: () => 1);
    }

    return Scaffold(
      appBar: AppBar(
        title: const Text('空间管理'),
        actions: [
          IconButton(
            key: const Key('add_space'),
            tooltip: '新建空间',
            icon: const Icon(Icons.add),
            onPressed: () => _edit(context, ref, spaces),
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: spaces.isEmpty
          ? AppEmptyState(
              icon: Icons.layers_outlined,
              title: '还没有空间',
              action: FilledButton(
                onPressed: () => _edit(context, ref, spaces),
                child: const Text('新建空间'),
              ),
            )
          : ListView.separated(
              padding: const EdgeInsets.all(16),
              itemCount: spaces.length,
              separatorBuilder: (_, _) => const SizedBox(height: 8),
              itemBuilder: (context, index) {
                final space = spaces[index];
                final count = counts[space.id] ?? 0;
                final color = spaceColor(
                  space.color,
                  Theme.of(context).brightness,
                );

                return AppCard(
                  padding: EdgeInsets.zero,
                  child: InkWell(
                    onTap: () => _edit(context, ref, spaces, space: space),
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(16, 10, 6, 10),
                      child: Row(
                        children: [
                          Icon(
                            spaceKindIcon(space.kind),
                            size: 20,
                            color: color,
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  space.name,
                                  style: const TextStyle(
                                    fontSize: 14.5,
                                    fontWeight: FontWeight.w500,
                                  ),
                                ),
                                const SizedBox(height: 3),
                                Text(
                                  '${spaceKindLabel(space.kind)} · $count 个项目',
                                  style: TextStyle(
                                    fontSize: 12,
                                    color: Theme.of(
                                      context,
                                    ).colorScheme.onSurfaceVariant,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          IconButton(
                            key: ValueKey('edit_space_${space.id}'),
                            tooltip: '编辑',
                            visualDensity: VisualDensity.compact,
                            icon: const Icon(Icons.edit_outlined, size: 20),
                            onPressed: () =>
                                _edit(context, ref, spaces, space: space),
                          ),
                          IconButton(
                            key: ValueKey('delete_space_${space.id}'),
                            tooltip: '删除',
                            visualDensity: VisualDensity.compact,
                            icon: const Icon(Icons.delete_outline, size: 20),
                            onPressed: () =>
                                _delete(context, ref, space, count),
                          ),
                        ],
                      ),
                    ),
                  ),
                );
              },
            ),
    );
  }
}

class _SpaceDraft {
  const _SpaceDraft(this.name, this.color, this.kind);

  final String name;
  final String color;
  final SpaceKind kind;
}

class _SpaceFormSheet extends StatefulWidget {
  const _SpaceFormSheet({this.space});

  final Space? space;

  @override
  State<_SpaceFormSheet> createState() => _SpaceFormSheetState();
}

class _SpaceFormSheetState extends State<_SpaceFormSheet> {
  late final TextEditingController _name = TextEditingController(
    text: widget.space?.name ?? '',
  );
  late String _color = widget.space?.color ?? _palette.first;
  late SpaceKind? _kind = widget.space?.kind;
  String? _error;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  void _submit() {
    final name = _name.text.trim();
    if (name.isEmpty) {
      setState(() => _error = '请输入空间名称');
      return;
    }
    if (_kind == null) {
      setState(() => _error = '请选择归属');
      return;
    }
    Navigator.of(context).pop(_SpaceDraft(name, _color, _kind!));
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;

    return AppFormSheet(
      title: widget.space == null ? '新建空间' : '编辑空间',
      onSave: _submit,
      saving: false,
      error: _error,
      saveKey: const Key('space_save'),
      children: [
        TextField(
          key: const Key('space_name'),
          controller: _name,
          autofocus: true,
          textInputAction: TextInputAction.done,
          decoration: const InputDecoration(labelText: '空间名称'),
          onSubmitted: (_) => _submit(),
        ),
        const SizedBox(height: 20),
        const AppSectionLabel('归属'),
        const SizedBox(height: 10),
        Row(
          children: [
            Expanded(
              child: _SpaceKindCard(
                key: const Key('space_kind_work'),
                kind: SpaceKind.work,
                selected: _kind == SpaceKind.work,
                onTap: () => setState(() => _kind = SpaceKind.work),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: _SpaceKindCard(
                key: const Key('space_kind_personal'),
                kind: SpaceKind.personal,
                selected: _kind == SpaceKind.personal,
                onTap: () => setState(() => _kind = SpaceKind.personal),
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Text(
          '归属决定项目详情里记录加班还是收入。',
          style: TextStyle(fontSize: 11.5, color: scheme.onSurfaceVariant),
        ),
        const SizedBox(height: 20),
        const AppSectionLabel('颜色'),
        const SizedBox(height: 12),
        Wrap(
          spacing: 12,
          runSpacing: 12,
          children: _palette.map((hex) {
            final selected = _color == hex;
            final color = spaceColor(hex, Theme.of(context).brightness);
            return InkWell(
              key: ValueKey('color_$hex'),
              customBorder: const CircleBorder(),
              onTap: () => setState(() => _color = hex),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 180),
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  color: color,
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: selected ? scheme.onSurface : Colors.transparent,
                    width: 2,
                  ),
                ),
                child: selected
                    ? Icon(
                        Icons.check_rounded,
                        size: 18,
                        color: onSpaceColor(color),
                      )
                    : null,
              ),
            );
          }).toList(),
        ),
      ],
    );
  }
}

class _SpaceKindCard extends StatelessWidget {
  const _SpaceKindCard({
    super.key,
    required this.kind,
    required this.selected,
    required this.onTap,
  });

  final SpaceKind kind;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final radius = BorderRadius.circular(AppRadius.field);

    return Material(
      color: selected ? scheme.secondaryContainer : scheme.surface,
      shape: RoundedRectangleBorder(
        borderRadius: radius,
        side: BorderSide(
          color: selected ? scheme.secondary : scheme.outline,
          width: selected ? 1.5 : 1,
        ),
      ),
      child: InkWell(
        borderRadius: radius,
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    width: 34,
                    height: 34,
                    decoration: BoxDecoration(
                      color: scheme.secondary.withValues(alpha: 0.12),
                      shape: BoxShape.circle,
                    ),
                    child: Icon(
                      spaceKindIcon(kind),
                      size: 18,
                      color: scheme.secondary,
                    ),
                  ),
                  const Spacer(),
                  if (selected)
                    Icon(
                      Icons.check_circle_rounded,
                      size: 18,
                      color: scheme.secondary,
                    ),
                ],
              ),
              const SizedBox(height: 10),
              Text(
                spaceKindLabel(kind),
                style: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w500,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                kind == SpaceKind.work ? '项目记加班' : '项目记收入',
                style: TextStyle(
                  fontSize: 11,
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
