import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shootlog/app.dart';
import 'package:shootlog/core/database/database.dart';
import 'package:shootlog/core/database/database_provider.dart';
import 'package:shootlog/core/database/enums.dart';
import 'package:shootlog/features/auth/auth_controller.dart';
import 'package:shootlog/features/auth/auth_session.dart';

import '../helpers/auth_fakes.dart';

const _session = AuthSession(
  token: 'token-1',
  userId: 'user-1',
  identity: 'k@example.com',
);

Future<void> insertProject(
  AppDatabase db, {
  required String name,
  required int spaceId,
  DateTime? startDate,
  ProjectStatus status = ProjectStatus.active,
  DateTime? createdAt,
}) async {
  await db.into(db.projects).insert(
    ProjectsCompanion.insert(
      name: name,
      spaceId: spaceId,
      startDate: Value(startDate),
      status: Value(status),
      createdAt: Value(createdAt ?? DateTime(2026, 1, 1)),
    ),
  );
}

Future<void> pumpApp(WidgetTester tester, AppDatabase db) async {
  tester.view.physicalSize = const Size(1800, 3000);
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);

  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        sessionStoreProvider.overrideWithValue(FakeSessionStore(_session)),
        authApiProvider.overrideWithValue(FakeAuthApi()),
        databaseProvider.overrideWithValue(db),
      ],
      child: const ShootLogApp(),
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> disposeApp(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox.shrink());
  await tester.pump(const Duration(milliseconds: 1));
}

Future<void> openProjectsTab(WidgetTester tester) async {
  await tester.tap(find.byKey(const Key('tab_projects')));
  await tester.pumpAndSettle();
}

void main() {
  late AppDatabase db;

  setUp(() async {
    db = AppDatabase(NativeDatabase.memory());
    await db.select(db.spaces).get();
  });

  tearDown(() async {
    await db.close();
  });

  testWidgets('进行中按开始日期倒序，未填开始日期的排在最后', (tester) async {
    final spaces = await db.select(db.spaces).get();
    await insertProject(
      db,
      name: '早开项目',
      spaceId: spaces.first.id,
      startDate: DateTime(2026, 1, 5),
      createdAt: DateTime(2026, 1, 1),
    );
    await insertProject(
      db,
      name: '晚开项目',
      spaceId: spaces.first.id,
      startDate: DateTime(2026, 9, 5),
      createdAt: DateTime(2026, 2, 1),
    );
    await insertProject(
      db,
      name: '无日期项目',
      spaceId: spaces.first.id,
      createdAt: DateTime(2026, 3, 1),
    );

    await pumpApp(tester, db);
    await openProjectsTab(tester);

    final late = tester.getTopLeft(find.text('晚开项目')).dy;
    final early = tester.getTopLeft(find.text('早开项目')).dy;
    final noDate = tester.getTopLeft(find.text('无日期项目')).dy;
    expect(late, lessThan(early));
    expect(early, lessThan(noDate));
    await disposeApp(tester);
  });

  testWidgets('已完成默认折叠，点组头展开', (tester) async {
    final spaces = await db.select(db.spaces).get();
    await insertProject(
      db,
      name: '在跑项目',
      spaceId: spaces.first.id,
      startDate: DateTime(2026, 3, 1),
    );
    await insertProject(
      db,
      name: '收工项目',
      spaceId: spaces.first.id,
      startDate: DateTime(2026, 1, 1),
      status: ProjectStatus.completed,
    );

    await pumpApp(tester, db);
    await openProjectsTab(tester);

    final header = find.byKey(const Key('project_group_completed'));
    expect(header, findsOneWidget);
    expect(
      find.descendant(of: header, matching: find.text('1')),
      findsOneWidget,
    );
    expect(find.text('收工项目'), findsNothing);

    await tester.tap(header);
    await tester.pumpAndSettle();
    expect(find.text('收工项目'), findsOneWidget);
    await disposeApp(tester);
  });

  testWidgets('已归档默认折叠，点组头展开', (tester) async {
    final spaces = await db.select(db.spaces).get();
    await insertProject(
      db,
      name: '归档项目',
      spaceId: spaces.first.id,
      status: ProjectStatus.archived,
    );

    await pumpApp(tester, db);
    await openProjectsTab(tester);

    expect(find.text('归档项目'), findsNothing);
    await tester.tap(find.byKey(const Key('project_group_archived')));
    await tester.pumpAndSettle();
    expect(find.text('归档项目'), findsOneWidget);
    await disposeApp(tester);
  });

  testWidgets('全部为已完成时显示组头而不是空状态', (tester) async {
    final spaces = await db.select(db.spaces).get();
    await insertProject(
      db,
      name: '唯一完成项目',
      spaceId: spaces.first.id,
      status: ProjectStatus.completed,
    );

    await pumpApp(tester, db);
    await openProjectsTab(tester);

    expect(find.text('还没有项目'), findsNothing);
    expect(find.byKey(const Key('project_group_active')), findsNothing);
    expect(find.byKey(const Key('project_group_completed')), findsOneWidget);
    await disposeApp(tester);
  });

  testWidgets('进行中组排在已完成组前面', (tester) async {
    final spaces = await db.select(db.spaces).get();
    await insertProject(
      db,
      name: '在跑项目',
      spaceId: spaces.first.id,
      startDate: DateTime(2026, 3, 1),
    );
    await insertProject(
      db,
      name: '收工项目',
      spaceId: spaces.first.id,
      status: ProjectStatus.completed,
    );

    await pumpApp(tester, db);
    await openProjectsTab(tester);

    final activeTop = tester
        .getTopLeft(find.byKey(const Key('project_group_active')))
        .dy;
    final completedTop = tester
        .getTopLeft(find.byKey(const Key('project_group_completed')))
        .dy;
    expect(activeTop, lessThan(completedTop));
    await disposeApp(tester);
  });
}
