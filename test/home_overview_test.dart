import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shootlog/app.dart';
import 'package:shootlog/core/database/database.dart';
import 'package:shootlog/core/database/database_provider.dart';
import 'package:shootlog/core/database/enums.dart';
import 'package:shootlog/core/format.dart';
import 'package:shootlog/core/widgets/choice_pill.dart';
import 'package:shootlog/data/repositories/income_record_repository.dart';
import 'package:shootlog/data/repositories/project_repository.dart';
import 'package:shootlog/data/repositories/todo_repository.dart';
import 'package:shootlog/data/repositories/work_log_repository.dart';
import 'package:shootlog/features/auth/auth_controller.dart';
import 'package:shootlog/features/auth/auth_session.dart';

import 'helpers/auth_fakes.dart';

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

Future<void> scrollHomeTo(WidgetTester tester, Finder target) async {
  await tester.scrollUntilVisible(
    target,
    220,
    scrollable: find
        .byWidgetPredicate(
          (widget) =>
              widget is Scrollable &&
              widget.axisDirection == AxisDirection.down,
        )
        .first,
  );
  await tester.pumpAndSettle();
}

Future<void> disposeApp(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox.shrink());
  await tester.pump(const Duration(milliseconds: 1));
}

Future<({int receivedId, int unreceivedId})> seedOverview(
  AppDatabase db,
) async {
  final now = DateTime.now();
  final today = dayOf(now);
  final spaces = await db.select(db.spaces).get();
  final workSpace = spaces.firstWhere((s) => s.kind == SpaceKind.work);
  final personalSpace = spaces.firstWhere((s) => s.kind == SpaceKind.personal);

  final workProjectId = await ProjectRepository(db).create(
    name: '品牌广告片',
    spaceId: workSpace.id,
  );
  await WorkLogRepository(db).create(
    projectId: workProjectId,
    date: now,
    minutes: 150,
  );

  final incomeProjectId = await ProjectRepository(db).create(
    name: '婚礼跟拍',
    spaceId: personalSpace.id,
  );
  final incomes = IncomeRecordRepository(db);
  final receivedId = await incomes.create(
    projectId: incomeProjectId,
    date: today,
    amount: 350000,
    event: '尾款',
  );
  await incomes.markReceived(receivedId, today);
  final unreceivedId = await incomes.create(
    projectId: incomeProjectId,
    date: today,
    amount: 100000,
    event: '定金',
  );

  final todos = TodoRepository(db);
  final dueToday = DateTime(now.year, now.month, now.day, 18);
  await todos.create(title: '交初稿', dueDate: dueToday);
  await todos.create(
    title: '发精修链接',
    dueDate: dueToday.add(const Duration(hours: 1)),
  );
  final doneId = await todos.create(
    title: '确认流程',
    dueDate: dueToday.add(const Duration(hours: 2)),
  );
  await todos.setDone(doneId, true);
  await todos.create(
    title: '明天的事',
    dueDate: dueToday.add(const Duration(days: 1, hours: 9)),
  );

  return (receivedId: receivedId, unreceivedId: unreceivedId);
}

void main() {
  testWidgets('概览条显示本月加班、本月收入、未结款与今日待办', (tester) async {
    final db = makeDb();
    await seedOverview(db);

    await pumpApp(tester, db);
    await scrollHomeTo(tester, find.byKey(const Key('home_stat_work')));

    expect(find.text('本月加班'), findsOneWidget);
    expect(find.text('2.5 小时'), findsOneWidget);
    expect(find.text('本月收入'), findsOneWidget);
    expect(find.text('4,500 元'), findsOneWidget);
    expect(find.text('未结款'), findsOneWidget);
    expect(find.text('1,000 元'), findsOneWidget);
    expect(find.text('今日待办'), findsOneWidget);
    expect(find.text('2 条'), findsOneWidget);

    await disposeApp(tester);
  });

  testWidgets('点今日待办跳到待办 Tab', (tester) async {
    final db = makeDb();
    await seedOverview(db);

    await pumpApp(tester, db);
    await scrollHomeTo(tester, find.byKey(const Key('home_stat_todos')));

    await tester.tap(find.byKey(const Key('home_stat_todos')));
    await tester.pumpAndSettle();

    expect(find.byIcon(Icons.checklist), findsOneWidget);

    await disposeApp(tester);
  });

  testWidgets('点未结款进入收入视图并只看未结清', (tester) async {
    final db = makeDb();
    final ids = await seedOverview(db);

    await pumpApp(tester, db);
    await scrollHomeTo(tester, find.byKey(const Key('home_stat_unreceived')));

    await tester.tap(find.byKey(const Key('home_stat_unreceived')));
    await tester.pumpAndSettle();

    expect(find.byIcon(Icons.folder), findsOneWidget);
    expect(
      tester
          .widget<ChoicePill>(find.byKey(const Key('project_tab_income')))
          .selected,
      isTrue,
    );
    expect(
      find.byKey(ValueKey('income_overview_${ids.unreceivedId}')),
      findsOneWidget,
    );
    expect(
      find.byKey(ValueKey('income_overview_${ids.receivedId}')),
      findsNothing,
    );

    await disposeApp(tester);
  });

  testWidgets('点本月加班进入项目视图', (tester) async {
    final db = makeDb();
    await seedOverview(db);

    await pumpApp(tester, db);
    await scrollHomeTo(tester, find.byKey(const Key('home_stat_work')));

    await tester.tap(find.byKey(const Key('home_stat_work')));
    await tester.pumpAndSettle();

    expect(find.byIcon(Icons.folder), findsOneWidget);
    expect(
      tester
          .widget<ChoicePill>(find.byKey(const Key('project_tab_projects')))
          .selected,
      isTrue,
    );

    await disposeApp(tester);
  });
}
