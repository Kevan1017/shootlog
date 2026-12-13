import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shootlog/app.dart';
import 'package:shootlog/core/database/database.dart';
import 'package:shootlog/core/database/database_provider.dart';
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
  await tester.tap(find.byKey(const Key('tab_projects')));
  await tester.pumpAndSettle();
}

Future<void> disposeApp(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox.shrink());
  await tester.pump(const Duration(milliseconds: 1));
}

void main() {
  testWidgets('选中空间后新建项目自动归入该空间', (tester) async {
    final db = makeDb();
    final personalSpace = (await SpaceRepository(db).getAll()).last;

    await pumpApp(tester, db);
    await tester.tap(
      find.byKey(ValueKey('space_filter_${personalSpace.id}')),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('create_project')));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const Key('project_name')),
      '自动归属项目',
    );
    await tester.tap(find.byKey(const Key('project_save')));
    await tester.pumpAndSettle();

    expect(find.text('自动归属项目'), findsOneWidget);
    final projects = await ProjectRepository(db).getAll();
    expect(projects.single.spaceId, personalSpace.id);

    await disposeApp(tester);
  });

  testWidgets('切回全部后新建项目仍需选择空间', (tester) async {
    final db = makeDb();
    final personalSpace = (await SpaceRepository(db).getAll()).last;

    await pumpApp(tester, db);
    await tester.tap(
      find.byKey(ValueKey('space_filter_${personalSpace.id}')),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('space_filter_all')));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('create_project')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('project_name')), '未选空间项目');
    await tester.tap(find.byKey(const Key('project_save')));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.text('请选择空间'),
      200,
      scrollable: find.byType(Scrollable).first,
    );

    expect(find.text('请选择空间'), findsOneWidget);
    expect(await ProjectRepository(db).getAll(), isEmpty);

    await disposeApp(tester);
  });
}
