import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shootlog/app.dart';
import 'package:shootlog/core/database/database.dart';
import 'package:shootlog/core/database/database_provider.dart';
import 'package:shootlog/core/format.dart';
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

Future<void> openProject(WidgetTester tester, String name) async {
  await tester.tap(find.byKey(const Key('tab_projects')));
  await tester.pumpAndSettle();
  await tester.tap(find.text(name));
  await tester.pumpAndSettle();
}

Future<void> disposeApp(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox.shrink());
  await tester.pump(const Duration(milliseconds: 1));
}

void main() {
  testWidgets('编辑项目可更新详情和列表', (tester) async {
    final db = makeDb();
    final spaceId = (await SpaceRepository(db).getAll()).first.id;
    final id = await ProjectRepository(db).create(
      name: '旧项目',
      spaceId: spaceId,
      clientName: '旧客户',
      contractAmount: 100000,
      startDate: DateTime(2026, 1, 1),
      endDate: DateTime(2026, 1, 3),
      location: '上海',
    );

    await pumpApp(tester, db);
    await openProject(tester, '旧项目');
    expect(find.textContaining('客户：旧客户'), findsOneWidget);
    expect(find.text('项目时间：2026-01-01 至 2026-01-03'), findsOneWidget);
    expect(find.text('项目地点：上海'), findsOneWidget);

    await tester.tap(find.byKey(const Key('edit_project')));
    await tester.pumpAndSettle();
    expect(find.text('编辑项目'), findsOneWidget);
    expect(
      tester
          .widget<TextFormField>(find.byKey(const Key('project_name')))
          .controller!
          .text,
      '旧项目',
    );
    await tester.enterText(find.byKey(const Key('project_name')), '新项目');
    await tester.enterText(find.byKey(const Key('project_client')), '新客户');

    await tester.scrollUntilVisible(
      find.byKey(const Key('project_start_date')),
      150,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('2026-01-01'), findsOneWidget);

    await tester.scrollUntilVisible(
      find.byKey(const Key('project_end_date')),
      150,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('2026-01-03'), findsOneWidget);

    await tester.scrollUntilVisible(
      find.byKey(const Key('project_location')),
      150,
      scrollable: find.byType(Scrollable).first,
    );
    expect(
      tester
          .widget<TextFormField>(find.byKey(const Key('project_location')))
          .controller!
          .text,
      '上海',
    );
    await tester.enterText(find.byKey(const Key('project_location')), '杭州');

    await tester.scrollUntilVisible(
      find.byKey(const Key('project_amount')),
      150,
      scrollable: find.byType(Scrollable).first,
    );
    expect(
      tester
          .widget<TextFormField>(find.byKey(const Key('project_amount')))
          .controller!
          .text,
      '1000.00',
    );
    await tester.enterText(find.byKey(const Key('project_amount')), '12800');
    await tester.tap(find.byKey(const Key('project_save')));
    await tester.pumpAndSettle();

    expect(find.text('项目详情'), findsOneWidget);
    expect(find.text('新项目'), findsOneWidget);
    expect(find.textContaining('客户：新客户'), findsOneWidget);
    expect(find.text('项目时间：2026-01-01 至 2026-01-03'), findsOneWidget);
    expect(find.text('项目地点：杭州'), findsOneWidget);
    expect(find.text('合同金额：12800.00 元'), findsOneWidget);

    final project = await ProjectRepository(db).findById(id);
    expect(project!.name, '新项目');
    expect(project.clientName, '新客户');
    expect(project.contractAmount, 1280000);
    expect(project.startDate, DateTime(2026, 1, 1));
    expect(project.endDate, DateTime(2026, 1, 3));
    expect(project.location, '杭州');

    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();
    expect(find.text('新项目'), findsOneWidget);

    await disposeApp(tester);
  });

  testWidgets('新建项目可填写项目时间与地点', (tester) async {
    final db = makeDb();
    final spaceId = (await SpaceRepository(db).getAll()).first.id;

    await pumpApp(tester, db);
    await tester.tap(find.byKey(const Key('tab_projects')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('create_project')));
    await tester.pumpAndSettle();

    await tester.enterText(find.byKey(const Key('project_name')), '新疆拍摄');
    await tester.tap(find.byKey(ValueKey('space_$spaceId')));
    await tester.pumpAndSettle();

    await tester.scrollUntilVisible(
      find.byKey(const Key('project_start_date')),
      150,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(find.byKey(const Key('project_start_date')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('date_picker_sheet')), findsOneWidget);
    await tester.tap(find.byKey(const Key('date_picker_confirm')));
    await tester.pumpAndSettle();

    await tester.scrollUntilVisible(
      find.byKey(const Key('project_end_date')),
      150,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(find.byKey(const Key('project_end_date')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('date_picker_sheet')), findsOneWidget);
    await tester.tap(find.byKey(const Key('date_picker_confirm')));
    await tester.pumpAndSettle();

    await tester.scrollUntilVisible(
      find.byKey(const Key('project_location')),
      150,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.enterText(find.byKey(const Key('project_location')), '上海');
    await tester.tap(find.byKey(const Key('project_save')));
    await tester.pumpAndSettle();

    expect(find.text('新疆拍摄'), findsOneWidget);
    await tester.tap(find.text('新疆拍摄'));
    await tester.pumpAndSettle();

    final today = dayOf(DateTime.now());
    expect(find.text('项目详情'), findsOneWidget);
    expect(find.text('项目时间：${formatDate(today)}'), findsOneWidget);
    expect(find.text('项目地点：上海'), findsOneWidget);
    final project = (await ProjectRepository(db).getAll()).single;
    expect(project.startDate, today);
    expect(project.endDate, today);
    expect(project.location, '上海');

    await disposeApp(tester);
  });

  testWidgets('跨工作与个人归属改空间需要确认', (tester) async {
    final db = makeDb();
    final spaces = await SpaceRepository(db).getAll();
    final workSpace = spaces.first;
    final personalSpace = spaces.last;
    final id = await ProjectRepository(db).create(
      name: '跨空间项目',
      spaceId: workSpace.id,
    );

    await pumpApp(tester, db);
    await openProject(tester, '跨空间项目');
    expect(find.text('本月加班'), findsOneWidget);

    await tester.tap(find.byKey(const Key('edit_project')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(ValueKey('space_${personalSpace.id}')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('project_save')));
    await tester.pumpAndSettle();

    expect(find.text('切换空间归属'), findsOneWidget);
    expect(
      find.textContaining('已有加班和收入记录不会删除'),
      findsOneWidget,
    );

    await tester.tap(find.text('取消'));
    await tester.pumpAndSettle();
    expect(find.text('编辑项目'), findsOneWidget);
    expect(
      (await ProjectRepository(db).findById(id))!.spaceId,
      workSpace.id,
    );

    await tester.tap(find.byKey(const Key('project_save')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('space_kind_confirm')));
    await tester.pumpAndSettle();

    expect(find.text('累计收入'), findsOneWidget);
    expect(find.text('记一笔收入'), findsOneWidget);
    expect(
      (await ProjectRepository(db).findById(id))!.spaceId,
      personalSpace.id,
    );

    await disposeApp(tester);
  });
}
