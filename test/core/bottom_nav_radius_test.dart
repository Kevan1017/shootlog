import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shootlog/core/theme.dart';
import 'package:shootlog/core/widgets/app_bottom_nav.dart';

const _items = [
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
];

BorderRadius radiusOf(WidgetTester tester, Key key) =>
    tester.widget<InkWell>(find.byKey(key)).borderRadius!;

void main() {
  testWidgets('首尾导航项的点击圆角与外框一致', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: buildLightTheme(),
        home: Scaffold(
          bottomNavigationBar: AppBottomNav(
            index: 0,
            items: _items,
            onSelected: (_) {},
          ),
        ),
      ),
    );

    final first = radiusOf(tester, const Key('tab_home'));
    expect(first.topLeft.x, 24);
    expect(first.bottomLeft.x, 24);
    expect(first.topRight.x, 20);

    final last = radiusOf(tester, const Key('tab_me'));
    expect(last.topRight.x, 24);
    expect(last.bottomRight.x, 24);
    expect(last.topLeft.x, 20);

    final middle = radiusOf(tester, const Key('tab_projects'));
    expect(middle.topLeft.x, 20);
    expect(middle.topRight.x, 20);
  });
}
