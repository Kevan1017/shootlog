import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shootlog/app.dart';
import 'package:shootlog/core/database/database.dart';
import 'package:shootlog/core/database/database_provider.dart';
import 'package:shootlog/core/format.dart';
import 'package:shootlog/data/repositories/daily_report_repository.dart';
import 'package:shootlog/data/repositories/project_repository.dart';
import 'package:shootlog/data/repositories/space_repository.dart';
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

Future<void> disposeApp(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox.shrink());
  await tester.pump(const Duration(milliseconds: 1));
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

void main() {
  testWidgets('首页显示日期时间与日历', (tester) async {
    final db = makeDb();
    final spaceId = (await SpaceRepository(db).getAll()).first.id;
    final projectId = await ProjectRepository(db).create(
      name: '品牌广告片',
      spaceId: spaceId,
      clientName: '星野',
    );
    await DailyReportRepository(db).save(
      date: DateTime.now(),
      title: '外景补拍',
      content: '两个镜头',
    );
    await WorkLogRepository(db).create(
      projectId: projectId,
      date: DateTime.now(),
      minutes: 120,
    );

    await pumpApp(tester, db);

    expect(find.byKey(const Key('home_datetime')), findsOneWidget);
    expect(find.byKey(const Key('daily_calendar')), findsOneWidget);
    expect(find.text('本月 1 天有日志 · 加班 2 小时'), findsOneWidget);

    await scrollHomeTo(tester, find.byKey(const Key('selected_day')));
    expect(find.text('外景补拍'), findsOneWidget);
    expect(find.text('加班 2 小时'), findsOneWidget);

    await disposeApp(tester);
  });

  testWidgets('日历支持左右滑动切换月份', (tester) async {
    final db = makeDb();
    await pumpApp(tester, db);

    final now = DateTime.now();
    final next = DateTime(now.year, now.month + 1, 1);

    await tester.fling(
      find.byKey(const Key('daily_calendar')),
      const Offset(-260, 0),
      1000,
    );
    await tester.pumpAndSettle();
    expect(find.text('${next.year}年${next.month}月'), findsOneWidget);

    await tester.fling(
      find.byKey(const Key('daily_calendar')),
      const Offset(260, 0),
      1000,
    );
    await tester.pumpAndSettle();
    expect(find.text('${now.year}年${now.month}月'), findsOneWidget);

    await disposeApp(tester);
  });

  testWidgets('首页可进入全部日志，项目列表从项目 Tab 进入', (tester) async {
    final db = makeDb();
    final spaceId = (await SpaceRepository(db).getAll()).first.id;
    await ProjectRepository(db).create(
      name: '品牌广告片',
      spaceId: spaceId,
    );

    await pumpApp(tester, db);

    await tester.tap(find.byKey(const Key('open_log_list')));
    await tester.pumpAndSettle();
    expect(find.text('日志'), findsOneWidget);

    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('tab_projects')));
    await tester.pumpAndSettle();
    expect(find.text('品牌广告片'), findsOneWidget);

    await tester.tap(find.text('品牌广告片'));
    await tester.pumpAndSettle();
    expect(find.text('项目详情'), findsOneWidget);

    await disposeApp(tester);
  });

  testWidgets('有待办的日子在日历上打点并显示图例', (tester) async {
    final db = makeDb();
    final now = DateTime.now();
    await TodoRepository(db).create(
      title: '催尾款',
      dueDate: DateTime(now.year, now.month, now.day, 18),
    );

    await pumpApp(tester, db);

    final calendar = find.byKey(const Key('daily_calendar'));
    expect(
      find.descendant(of: calendar, matching: find.text('待办')),
      findsOneWidget,
    );
    expect(
      find.byKey(ValueKey('mark_todo_${formatDate(now)}')),
      findsOneWidget,
    );

    await disposeApp(tester);
  });

  testWidgets('项目排期在日历显示，选中日可进入项目详情', (tester) async {
    final db = makeDb();
    final spaceId = (await SpaceRepository(db).getAll()).first.id;
    final today = dayOf(DateTime.now());
    final projectId = await ProjectRepository(db).create(
      name: '婚礼跟拍',
      spaceId: spaceId,
      startDate: today,
      endDate: today,
    );

    await pumpApp(tester, db);

    expect(
      find.byKey(ValueKey('mark_project_${formatDate(today)}')),
      findsOneWidget,
    );

    await scrollHomeTo(tester, find.byKey(const Key('selected_day')));
    final projectRow = find.byKey(
      ValueKey('selected_project_$projectId'),
    );
    await tester.ensureVisible(projectRow);
    await tester.pumpAndSettle();

    expect(projectRow, findsOneWidget);
    expect(find.text('婚礼跟拍'), findsOneWidget);
    expect(find.text('这天还没有记录'), findsNothing);

    await tester.tap(projectRow);
    await tester.pumpAndSettle();
    expect(find.text('项目详情'), findsOneWidget);
    expect(find.text('婚礼跟拍'), findsOneWidget);

    await disposeApp(tester);
  });

  testWidgets('同日多个项目只显示一个日历标记，全部列出并按开始日期排序', (tester) async {
    final db = makeDb();
    final spaceId = (await SpaceRepository(db).getAll()).first.id;
    final today = dayOf(DateTime.now());
    final earlierId = await ProjectRepository(db).create(
      name: '早排期项目',
      spaceId: spaceId,
      startDate: today.subtract(const Duration(days: 1)),
      endDate: today,
    );
    final laterId = await ProjectRepository(db).create(
      name: '晚排期项目',
      spaceId: spaceId,
      startDate: today,
      endDate: today,
    );
    await ProjectRepository(db).create(
      name: '无排期项目',
      spaceId: spaceId,
    );

    await pumpApp(tester, db);

    expect(
      find.byKey(ValueKey('mark_project_${formatDate(today)}')),
      findsOneWidget,
    );

    await scrollHomeTo(tester, find.byKey(const Key('selected_day')));
    final earlierRow = find.byKey(ValueKey('selected_project_$earlierId'));
    final laterRow = find.byKey(ValueKey('selected_project_$laterId'));
    await tester.ensureVisible(laterRow);
    await tester.pumpAndSettle();

    expect(earlierRow, findsOneWidget);
    expect(laterRow, findsOneWidget);
    expect(find.text('早排期项目'), findsOneWidget);
    expect(find.text('晚排期项目'), findsOneWidget);
    expect(find.text('无排期项目'), findsNothing);
    expect(
      tester.getTopLeft(earlierRow).dy,
      lessThan(tester.getTopLeft(laterRow).dy),
    );

    await disposeApp(tester);
  });

  testWidgets('待办 Tab 显示待办列表并可新建', (tester) async {
    final db = makeDb();
    final now = DateTime.now();
    await TodoRepository(db).create(
      title: '测试待办',
      dueDate: DateTime(now.year, now.month, now.day, 18),
    );

    await pumpApp(tester, db);

    await tester.tap(find.byKey(const Key('tab_todo')));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('todo_section')), findsOneWidget);
    expect(find.text('测试待办'), findsOneWidget);
    expect(find.byKey(const Key('add_todo_fab')), findsOneWidget);

    await disposeApp(tester);
  });
}
