import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/widgets/app_bottom_nav.dart';
import '../../data/repositories/repository_providers.dart';
import '../account/account_page.dart';
import '../projects/project_hub_page.dart';
import '../todos/todo_form_sheet.dart';
import '../todos/todo_page.dart';
import '../todos/todo_providers.dart';
import '../todos/todo_reminder.dart';
import 'home_page.dart';
import 'home_shortcuts.dart';

class HomeShell extends ConsumerStatefulWidget {
  const HomeShell({super.key});

  @override
  ConsumerState<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends ConsumerState<HomeShell> {
  final PageController _pages = PageController();
  int _index = 0;

  @override
  void initState() {
    super.initState();
    todoOpenRequest.addListener(_handleOpenRequest);
    shellTabRequest.addListener(_handleTabRequest);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      ref.read(todoActionsProvider).resync().ignore();
    });
  }

  @override
  void dispose() {
    todoOpenRequest.removeListener(_handleOpenRequest);
    shellTabRequest.removeListener(_handleTabRequest);
    _pages.dispose();
    super.dispose();
  }

  void _handleOpenRequest() {
    final id = todoOpenRequest.value;
    if (id == null) return;
    todoOpenRequest.value = null;
    _openTodo(id);
  }

  Future<void> _openTodo(int id) async {
    if (!mounted) return;
    final todo = await ref.read(todoRepositoryProvider).findById(id);
    if (!mounted || todo == null) return;
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (_) => TodoFormSheet(todo: todo),
    );
  }

  void _handleTabRequest() {
    final index = shellTabRequest.value;
    if (index < 0) return;
    shellTabRequest.value = -1;
    _select(index);
  }

  void _dismissKeyboard() {
    FocusManager.instance.primaryFocus?.unfocus();
  }

  void _select(int index) {
    if (index == _index || index < 0 || index >= 4) return;
    _dismissKeyboard();
    final distance = (index - _index).abs();
    setState(() => _index = index);
    // 只有相邻页滑动过渡；跨页直接切换，避免一路滑过中间页面。
    if (distance == 1) {
      _pages.animateToPage(
        index,
        duration: const Duration(milliseconds: 240),
        curve: Curves.easeOutCubic,
      );
    } else {
      _pages.jumpToPage(index);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: PageView(
        controller: _pages,
        onPageChanged: (index) {
          if (!mounted) return;
          _dismissKeyboard();
          setState(() => _index = index);
        },
        children: const [
          _KeepAlivePage(child: HomePage()),
          _KeepAlivePage(child: ProjectHubPage()),
          _KeepAlivePage(child: TodoPage()),
          _KeepAlivePage(child: AccountPage()),
        ],
      ),
      bottomNavigationBar: AppBottomNav(
        index: _index,
        onSelected: _select,
        items: const [
          AppNavItem(
            itemKey: Key('tab_home'),
            icon: Icons.dashboard_outlined,
            selectedIcon: Icons.dashboard,
            label: '首页',
          ),
          AppNavItem(
            itemKey: Key('tab_projects'),
            icon: Icons.folder_outlined,
            selectedIcon: Icons.folder,
            label: '项目',
          ),
          AppNavItem(
            itemKey: Key('tab_todo'),
            icon: Icons.checklist_outlined,
            selectedIcon: Icons.checklist,
            label: '待办',
          ),
          AppNavItem(
            itemKey: Key('tab_me'),
            icon: Icons.person_outline,
            selectedIcon: Icons.person,
            label: '我的',
          ),
        ],
      ),
    );
  }
}

/// 让 PageView 里的页面在滑走后保留状态（滚动位置、选中日期等）。
class _KeepAlivePage extends StatefulWidget {
  const _KeepAlivePage({required this.child});

  final Widget child;

  @override
  State<_KeepAlivePage> createState() => _KeepAlivePageState();
}

class _KeepAlivePageState extends State<_KeepAlivePage>
    with AutomaticKeepAliveClientMixin {
  @override
  bool get wantKeepAlive => true;

  @override
  Widget build(BuildContext context) {
    super.build(context);
    return widget.child;
  }
}
