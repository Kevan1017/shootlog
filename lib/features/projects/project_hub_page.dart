import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme.dart';
import '../../core/widgets/choice_pill.dart';
import '../home/home_shortcuts.dart';
import '../income_records/income_record_list_view.dart';
import '../spaces/space_management_page.dart';
import 'project_form_page.dart';
import 'project_list_view.dart';

class ProjectHubPage extends ConsumerStatefulWidget {
  const ProjectHubPage({super.key});

  @override
  ConsumerState<ProjectHubPage> createState() => _ProjectHubPageState();
}

class _ProjectHubPageState extends ConsumerState<ProjectHubPage> {
  int? _spaceFilter;

  int get _section => ref.watch(projectHubSectionProvider);

  void _openCreate() => Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (_) => ProjectFormPage(initialSpaceId: _spaceFilter),
    ),
  );

  void _openSpaces() => Navigator.of(context).push(
    MaterialPageRoute<void>(builder: (_) => const SpaceManagementPage()),
  );

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('项目'),
        actions: [
          IconButton(
            key: const Key('project_space_management'),
            tooltip: '空间管理',
            icon: const Icon(Icons.layers_outlined),
            onPressed: _openSpaces,
          ),
          const SizedBox(width: 8),
        ],
      ),
      floatingActionButton: _section == 0
          ? FloatingActionButton.extended(
              key: const Key('create_project'),
              heroTag: 'fab_projects',
              onPressed: _openCreate,
              icon: const Icon(Icons.add),
              label: const Text('新建项目'),
            )
          : null,
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.lg,
              AppSpacing.xs,
              AppSpacing.lg,
              AppSpacing.md,
            ),
            child: Row(
              children: [
                ChoicePill(
                  key: const Key('project_tab_projects'),
                  label: '项目',
                  selected: _section == 0,
                  onTap: () =>
                      ref.read(projectHubSectionProvider.notifier).select(0),
                ),
                const SizedBox(width: AppSpacing.sm),
                ChoicePill(
                  key: const Key('project_tab_income'),
                  label: '收入',
                  selected: _section == 1,
                  onTap: () =>
                      ref.read(projectHubSectionProvider.notifier).select(1),
                ),
              ],
            ),
          ),
          Expanded(
            child: IndexedStack(
              index: _section,
              children: [
                ProjectListView(
                  spaceFilter: _spaceFilter,
                  onSpaceFilterChanged: (spaceId) =>
                      setState(() => _spaceFilter = spaceId),
                ),
                const IncomeRecordListView(),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
