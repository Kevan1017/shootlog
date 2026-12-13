import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shootlog/app.dart';
import 'package:shootlog/core/database/database.dart';
import 'package:shootlog/core/database/database_provider.dart';
import 'package:shootlog/data/repositories/project_repository.dart';
import 'package:shootlog/data/repositories/space_repository.dart';
import 'package:shootlog/data/repositories/work_log_repository.dart';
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

Future<void> openProjectsTab(WidgetTester tester) async {
  await tester.tap(find.byKey(const Key('tab_projects')));
  await tester.pumpAndSettle();
}

Future<void> disposeApp(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox.shrink());
  await tester.pump(const Duration(milliseconds: 1));
}

Future<void> tapSpaceOption(WidgetTester tester, String name) async {
  await tester.tap(
    find.descendant(
      of: find.byKey(const Key('project_space')),
      matching: find.text(name),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('新建项目后列表立即出现', (tester) async {
    final db = makeDb();
    await pumpApp(tester, db);
    await openProjectsTab(tester);
    expect(find.text('还没有项目'), findsOneWidget);

    await tester.tap(find.byKey(const Key('create_project')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('project_name')), '品牌广告片');
    await tapSpaceOption(tester, '公司项目');
    await tester.tap(find.byKey(const Key('project_save')));
    await tester.pumpAndSettle();

    expect(find.text('品牌广告片'), findsOneWidget);
    expect(await ProjectRepository(db).getAll(), hasLength(1));

    await disposeApp(tester);
  });

  testWidgets('未选择空间时保存给出提示', (tester) async {
    final db = makeDb();
    await pumpApp(tester, db);
    await openProjectsTab(tester);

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

  testWidgets('合同金额对任意项目可保存并在详情显示', (tester) async {
    final db = makeDb();
    await pumpApp(tester, db);
    await openProjectsTab(tester);

    await tester.tap(find.byKey(const Key('create_project')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('project_name')), '婚礼跟拍');
    await tapSpaceOption(tester, '个人项目');
    await tester.scrollUntilVisible(
      find.byKey(const Key('project_amount')),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.enterText(find.byKey(const Key('project_amount')), '12800');
    await tester.tap(find.byKey(const Key('project_save')));
    await tester.pumpAndSettle();

    await tester.tap(find.text('婚礼跟拍'));
    await tester.pumpAndSettle();

    expect(find.text('合同金额：12800.00 元'), findsOneWidget);

    await disposeApp(tester);
  });

  testWidgets('按空间筛选项目', (tester) async {
    final db = makeDb();
    final spaces = await SpaceRepository(db).getAll();
    final projects = ProjectRepository(db);
    await projects.create(name: '公司侧项目', spaceId: spaces[0].id);
    await projects.create(name: '个人侧项目', spaceId: spaces[1].id);

    await pumpApp(tester, db);
    await openProjectsTab(tester);
    expect(find.text('公司侧项目'), findsOneWidget);
    expect(find.text('个人侧项目'), findsOneWidget);

    await tester.tap(find.byKey(ValueKey('space_filter_${spaces[1].id}')));
    await tester.pumpAndSettle();

    expect(find.text('个人侧项目'), findsOneWidget);
    expect(find.text('公司侧项目'), findsNothing);

    await disposeApp(tester);
  });

  testWidgets('删除项目需确认，取消保留，确认后返回列表', (tester) async {
    final db = makeDb();
    final spaceId = (await SpaceRepository(db).getAll()).first.id;
    final id = await ProjectRepository(db).create(
      name: '待删除项目',
      spaceId: spaceId,
    );
    await pumpApp(tester, db);
    await openProjectsTab(tester);
    await tester.tap(find.text('待删除项目'));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('delete_project')));
    await tester.pumpAndSettle();
    expect(find.text('删除项目'), findsOneWidget);
    expect(find.textContaining('加班和收入记录会一并删除'), findsOneWidget);

    await tester.tap(find.text('取消'));
    await tester.pumpAndSettle();
    expect(find.text('项目详情'), findsOneWidget);
    expect(await ProjectRepository(db).findById(id), isNotNull);

    await tester.tap(find.byKey(const Key('delete_project')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('confirm_delete_project')));
    await tester.pumpAndSettle();

    expect(find.text('项目详情'), findsNothing);
    expect(find.text('还没有项目'), findsOneWidget);
    expect(await ProjectRepository(db).findById(id), isNull);

    await disposeApp(tester);
  });

  testWidgets('项目详情记录行显示时间段摘要', (tester) async {
    final db = makeDb();
    final spaceId = (await SpaceRepository(db).getAll()).first.id;
    final projectId = await ProjectRepository(db).create(
      name: '剧组加班',
      spaceId: spaceId,
    );
    final logId = await WorkLogRepository(db).createWithSegments(
      projectId: projectId,
      date: DateTime(2026, 12, 12),
      segments: const [
        WorkLogSegmentInput(
          startMinute: 420,
          endMinute: 540,
          autoMinutes: 120,
          minutes: 60,
        ),
        WorkLogSegmentInput(autoMinutes: 0, minutes: 60),
      ],
    );

    await pumpApp(tester, db);
    await openProjectsTab(tester);
    await tester.tap(find.text('剧组加班'));
    await tester.pumpAndSettle();

    expect(find.text('07:00–09:00、固定 1 小时'), findsOneWidget);

    await tester.tap(find.byKey(ValueKey('edit_log_$logId')));
    await tester.pumpAndSettle();
    expect(find.text('编辑加班'), findsOneWidget);

    await disposeApp(tester);
  });

  testWidgets('左滑加班记录露出删除并可删除', (tester) async {
    final db = makeDb();
    final spaceId = (await SpaceRepository(db).getAll()).first.id;
    final projectId = await ProjectRepository(db).create(
      name: '待删加班项目',
      spaceId: spaceId,
    );
    final logId = await WorkLogRepository(db).createWithSegments(
      projectId: projectId,
      date: DateTime(2026, 12, 12),
      segments: const [WorkLogSegmentInput(autoMinutes: 0, minutes: 60)],
    );

    await pumpApp(tester, db);
    await openProjectsTab(tester);
    await tester.tap(find.text('待删加班项目'));
    await tester.pumpAndSettle();

    await tester.drag(
      find.byKey(ValueKey('edit_log_$logId')),
      const Offset(-120, 0),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(ValueKey('delete_log_$logId')));
    await tester.pumpAndSettle();

    expect(find.text('还没有记录'), findsOneWidget);
    expect(await WorkLogRepository(db).findById(logId), isNull);

    await tester.pump(const Duration(seconds: 5));
    await disposeApp(tester);
  });

  testWidgets('同一时间只展开一行删除', (tester) async {
    final db = makeDb();
    final spaceId = (await SpaceRepository(db).getAll()).first.id;
    final projectId = await ProjectRepository(db).create(
      name: '双记录项目',
      spaceId: spaceId,
    );
    final logs = WorkLogRepository(db);
    final firstId = await logs.createWithSegments(
      projectId: projectId,
      date: DateTime(2026, 12, 11),
      segments: const [WorkLogSegmentInput(autoMinutes: 0, minutes: 60)],
    );
    final secondId = await logs.createWithSegments(
      projectId: projectId,
      date: DateTime(2026, 12, 12),
      segments: const [WorkLogSegmentInput(autoMinutes: 0, minutes: 120)],
    );

    await pumpApp(tester, db);
    await openProjectsTab(tester);
    await tester.tap(find.text('双记录项目'));
    await tester.pumpAndSettle();

    final firstRow = find.byKey(ValueKey('edit_log_$firstId'));
    final firstAction = find.byKey(ValueKey('delete_log_$firstId'));
    final secondRow = find.byKey(ValueKey('edit_log_$secondId'));
    final secondAction = find.byKey(ValueKey('delete_log_$secondId'));

    await tester.drag(firstRow, const Offset(-100, 0));
    await tester.pumpAndSettle();
    expect(tester.getSize(firstAction).width, 76);

    await tester.drag(secondRow, const Offset(-100, 0));
    await tester.pumpAndSettle();
    expect(tester.getSize(secondAction).width, 76);
    expect(tester.getSize(firstAction).width, 0);

    await disposeApp(tester);
  });

  testWidgets('滑开删除区后点其他位置自动收起', (tester) async {
    final db = makeDb();
    final spaceId = (await SpaceRepository(db).getAll()).first.id;
    final projectId = await ProjectRepository(db).create(
      name: '收起测试项目',
      spaceId: spaceId,
    );
    final logId = await WorkLogRepository(db).createWithSegments(
      projectId: projectId,
      date: DateTime(2026, 12, 12),
      segments: const [WorkLogSegmentInput(autoMinutes: 0, minutes: 60)],
    );

    await pumpApp(tester, db);
    await openProjectsTab(tester);
    await tester.tap(find.text('收起测试项目'));
    await tester.pumpAndSettle();

    final action = find.byKey(ValueKey('delete_log_$logId'));
    await tester.drag(
      find.byKey(ValueKey('edit_log_$logId')),
      const Offset(-120, 0),
    );
    await tester.pumpAndSettle();
    expect(tester.getSize(action).width, 76);

    await tester.tap(find.text('项目详情'));
    await tester.pumpAndSettle();
    expect(tester.getSize(action).width, 0);

    await disposeApp(tester);
  });

  testWidgets('删除加班后浮层提示可撤销', (tester) async {
    final db = makeDb();
    final spaceId = (await SpaceRepository(db).getAll()).first.id;
    final projectId = await ProjectRepository(db).create(
      name: '撤销测试项目',
      spaceId: spaceId,
    );
    final logId = await WorkLogRepository(db).createWithSegments(
      projectId: projectId,
      date: DateTime(2026, 12, 12),
      segments: const [WorkLogSegmentInput(autoMinutes: 0, minutes: 60)],
    );

    await pumpApp(tester, db);
    await openProjectsTab(tester);
    await tester.tap(find.text('撤销测试项目'));
    await tester.pumpAndSettle();

    await tester.drag(
      find.byKey(ValueKey('edit_log_$logId')),
      const Offset(-120, 0),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(ValueKey('delete_log_$logId')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 250));

    expect(find.text('已删除这条加班'), findsOneWidget);
    expect(find.text('5s'), findsOneWidget);

    await tester.tap(find.text('撤销'));
    await tester.pumpAndSettle();

    expect(find.text('已删除这条加班'), findsNothing);
    final logs = await WorkLogRepository(db).getByProject(projectId);
    expect(logs, hasLength(1));
    expect(logs.single.minutes, 60);

    await disposeApp(tester);
  });

  testWidgets('删除提示 5 秒倒计时结束后自动消失', (tester) async {
    final db = makeDb();
    final spaceId = (await SpaceRepository(db).getAll()).first.id;
    final projectId = await ProjectRepository(db).create(
      name: '倒计时测试项目',
      spaceId: spaceId,
    );
    final logId = await WorkLogRepository(db).createWithSegments(
      projectId: projectId,
      date: DateTime(2026, 12, 12),
      segments: const [WorkLogSegmentInput(autoMinutes: 0, minutes: 60)],
    );

    await pumpApp(tester, db);
    await openProjectsTab(tester);
    await tester.tap(find.text('倒计时测试项目'));
    await tester.pumpAndSettle();

    await tester.drag(
      find.byKey(ValueKey('edit_log_$logId')),
      const Offset(-120, 0),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(ValueKey('delete_log_$logId')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 250));
    expect(find.text('已删除这条加班'), findsOneWidget);

    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();

    expect(find.text('已删除这条加班'), findsNothing);
    expect(await WorkLogRepository(db).findById(logId), isNull);

    await disposeApp(tester);
  });

  testWidgets('删除并撤销后其他记录不会展开删除区', (tester) async {
    final db = makeDb();
    final spaceId = (await SpaceRepository(db).getAll()).first.id;
    final projectId = await ProjectRepository(db).create(
      name: '双记录撤销项目',
      spaceId: spaceId,
    );
    final logs = WorkLogRepository(db);
    final firstId = await logs.createWithSegments(
      projectId: projectId,
      date: DateTime(2026, 12, 12),
      segments: const [WorkLogSegmentInput(autoMinutes: 0, minutes: 60)],
    );
    final secondId = await logs.createWithSegments(
      projectId: projectId,
      date: DateTime(2026, 12, 11),
      segments: const [WorkLogSegmentInput(autoMinutes: 0, minutes: 120)],
    );

    await pumpApp(tester, db);
    await openProjectsTab(tester);
    await tester.tap(find.text('双记录撤销项目'));
    await tester.pumpAndSettle();

    await tester.drag(
      find.byKey(ValueKey('edit_log_$firstId')),
      const Offset(-120, 0),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(ValueKey('delete_log_$firstId')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 250));

    expect(
      tester.getSize(find.byKey(ValueKey('delete_log_$secondId'))).width,
      0,
    );

    await tester.tap(find.text('撤销'));
    await tester.pumpAndSettle();
    await tester.pump(const Duration(milliseconds: 250));

    expect(find.text('还没有记录'), findsNothing);
    expect(
      tester.getSize(find.byKey(ValueKey('delete_log_$secondId'))).width,
      0,
    );

    await disposeApp(tester);
  });

  testWidgets('项目详情可记加班并即时更新汇总', (tester) async {
    final db = makeDb();
    final spaceId = (await SpaceRepository(db).getAll()).first.id;
    await ProjectRepository(db).create(name: '剧组加班', spaceId: spaceId);
    await pumpApp(tester, db);
    await openProjectsTab(tester);

    await tester.tap(find.text('剧组加班'));
    await tester.pumpAndSettle();

    expect(find.text('还没有记录'), findsOneWidget);
    expect(find.text('0 小时'), findsNWidgets(2));

    await tester.tap(find.byKey(const Key('log_work')));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const Key('worklog_segment_minutes_0')),
      '2',
    );
    await tester.enterText(find.byKey(const Key('worklog_note')), '布光调整');
    await tester.ensureVisible(find.byKey(const Key('worklog_save')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('worklog_save')));
    await tester.pumpAndSettle();

    expect(find.text('2 小时'), findsNWidgets(3));
    expect(find.text('布光调整'), findsOneWidget);

    await disposeApp(tester);
  });
}
