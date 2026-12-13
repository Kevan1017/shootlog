import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shootlog/app.dart';
import 'package:shootlog/core/database/database.dart';
import 'package:shootlog/core/database/database_provider.dart';
import 'package:shootlog/core/database/enums.dart';
import 'package:shootlog/data/repositories/project_repository.dart';
import 'package:shootlog/data/repositories/space_repository.dart';
import 'package:shootlog/features/auth/auth_controller.dart';
import 'package:shootlog/features/auth/auth_session.dart';

import '../helpers/auth_fakes.dart';

const _session = AuthSession(
  token: 'token-1',
  userId: 'user-1',
  identity: 'k@example.com',
);

AppDatabase makeDb() {
  final db = AppDatabase(NativeDatabase.memory());
  addTearDown(db.close);
  return db;
}

Future<void> pumpApp(WidgetTester tester, AppDatabase db) async {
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

Future<void> openSpaceManagement(WidgetTester tester) async {
  await tester.tap(find.byKey(const Key('tab_projects')));
  await tester.pumpAndSettle();
  await tester.tap(find.byKey(const Key('project_space_management')));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('展示默认空间并可新建空间', (tester) async {
    final db = makeDb();
    await pumpApp(tester, db);
    await openSpaceManagement(tester);

    expect(find.text('公司项目'), findsOneWidget);
    expect(find.text('个人项目'), findsOneWidget);
    expect(find.text('工作 · 0 个项目'), findsOneWidget);
    expect(find.text('个人 · 0 个项目'), findsOneWidget);

    await tester.tap(find.byKey(const Key('add_space')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('space_name')), '短视频');
    await tester.tap(find.byKey(const ValueKey('space_kind_personal')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('space_save')));
    await tester.pumpAndSettle();

    expect(find.text('短视频'), findsOneWidget);
    final created = (await SpaceRepository(db).getAll()).firstWhere(
      (space) => space.name == '短视频',
    );
    expect(created.kind, SpaceKind.personal);

    await disposeApp(tester);
  });

  testWidgets('未选择归属时保存给出提示', (tester) async {
    final db = makeDb();
    await pumpApp(tester, db);
    await openSpaceManagement(tester);

    await tester.tap(find.byKey(const Key('add_space')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('space_name')), '未选归属');
    await tester.tap(find.byKey(const Key('space_save')));
    await tester.pumpAndSettle();

    expect(find.text('请选择归属'), findsOneWidget);
    expect(
      (await SpaceRepository(db).getAll()).map((space) => space.name),
      isNot(contains('未选归属')),
    );

    await disposeApp(tester);
  });

  testWidgets('有项目的空间删除被拒绝', (tester) async {
    final db = makeDb();
    final space = (await SpaceRepository(db).getAll()).first;
    await ProjectRepository(db).create(name: '占用项目', spaceId: space.id);

    await pumpApp(tester, db);
    await openSpaceManagement(tester);
    await tester.tap(find.byKey(ValueKey('delete_space_${space.id}')));
    await tester.pumpAndSettle();

    expect(find.textContaining('不能删除'), findsOneWidget);
    expect(
      (await SpaceRepository(db).getAll()).where((s) => s.id == space.id),
      hasLength(1),
    );

    await disposeApp(tester);
  });

  testWidgets('空空间可以删除', (tester) async {
    final db = makeDb();
    final spaces = SpaceRepository(db);
    final id = await spaces.create(
      name: '临时空间',
      color: '#475569',
      kind: SpaceKind.work,
    );

    await pumpApp(tester, db);
    await openSpaceManagement(tester);
    await tester.tap(find.byKey(ValueKey('delete_space_$id')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('删除'));
    await tester.pumpAndSettle();

    expect(
      (await spaces.getAll()).where((s) => s.id == id),
      isEmpty,
    );

    await disposeApp(tester);
  });
}
