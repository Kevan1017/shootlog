import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shootlog/core/database/database.dart';
import 'package:shootlog/core/database/database_provider.dart';
import 'package:shootlog/core/database/enums.dart';
import 'package:shootlog/core/theme.dart';
import 'package:shootlog/data/repositories/project_repository.dart';
import 'package:shootlog/data/repositories/space_repository.dart';
import 'package:shootlog/features/projects/project_detail_page.dart';

Future<AppDatabase> pumpDetail(WidgetTester tester) async {
  final db = AppDatabase(NativeDatabase.memory());
  addTearDown(db.close);

  final spaceId = (await SpaceRepository(db).getAll()).first.id;
  final id = await ProjectRepository(db).create(
    name: '华茂新品短片',
    spaceId: spaceId,
    clientName: '华茂家居',
  );

  await tester.pumpWidget(
    ProviderScope(
      overrides: [databaseProvider.overrideWithValue(db)],
      child: MaterialApp(
        theme: buildLightTheme(),
        home: ProjectDetailPage(projectId: id),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return db;
}

Future<void> disposeApp(WidgetTester tester) async {
  // 等轻提示自行消失，避免遗留定时器。
  await tester.pump(const Duration(seconds: 2));
  await tester.pump(const Duration(milliseconds: 300));
  await tester.pumpWidget(const SizedBox.shrink());
  await tester.pump(const Duration(milliseconds: 1));
}

void main() {
  testWidgets('详情页菜单可标记完成并恢复进行中', (tester) async {
    final db = await pumpDetail(tester);

    expect(find.text('客户：华茂家居 · 进行中'), findsOneWidget);

    await tester.tap(find.byKey(const Key('project_status_menu')));
    await tester.pumpAndSettle();
    expect(find.text('项目状态'), findsOneWidget);
    expect(find.byKey(const Key('status_completed')), findsOneWidget);
    expect(find.byKey(const Key('status_archived')), findsOneWidget);
    expect(find.byKey(const Key('status_active')), findsNothing);

    await tester.tap(find.byKey(const Key('status_completed')));
    await tester.pumpAndSettle();
    expect(find.text('客户：华茂家居 · 已完成'), findsOneWidget);

    final completed = (await ProjectRepository(db).getAll()).single;
    expect(completed.status, ProjectStatus.completed);

    await tester.tap(find.byKey(const Key('project_status_menu')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('status_active')), findsOneWidget);
    expect(find.byKey(const Key('status_completed')), findsNothing);

    await tester.tap(find.byKey(const Key('status_active')));
    await tester.pumpAndSettle();
    expect(find.text('客户：华茂家居 · 进行中'), findsOneWidget);

    final restored = (await ProjectRepository(db).getAll()).single;
    expect(restored.status, ProjectStatus.active);

    await disposeApp(tester);
  });

  testWidgets('归档后展示已归档状态', (tester) async {
    final db = await pumpDetail(tester);

    await tester.tap(find.byKey(const Key('project_status_menu')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('status_archived')));
    await tester.pumpAndSettle();

    expect(find.text('客户：华茂家居 · 已归档'), findsOneWidget);
    expect(
      (await ProjectRepository(db).getAll()).single.status,
      ProjectStatus.archived,
    );

    await disposeApp(tester);
  });
}
