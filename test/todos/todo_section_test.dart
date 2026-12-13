import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shootlog/app.dart';
import 'package:shootlog/core/database/database.dart';
import 'package:shootlog/core/database/database_provider.dart';
import 'package:shootlog/core/format.dart';
import 'package:shootlog/core/theme.dart';
import 'package:shootlog/data/repositories/project_repository.dart';
import 'package:shootlog/data/repositories/space_repository.dart';
import 'package:shootlog/data/repositories/todo_repository.dart';
import 'package:shootlog/features/auth/auth_controller.dart';
import 'package:shootlog/features/auth/auth_session.dart';
import 'package:shootlog/features/todos/todo_providers.dart';
import 'package:shootlog/features/todos/todo_reminder.dart';
import 'package:shootlog/features/todos/todo_section.dart';

import '../helpers/auth_fakes.dart';
import '../helpers/todo_fakes.dart';

const _session = AuthSession(
  token: 'token-1',
  userId: 'user-1',
  identity: 'k@example.com',
);

AppDatabase makeDb() => AppDatabase(NativeDatabase.memory());

Future<void> pumpApp(
  WidgetTester tester,
  AppDatabase db,
  FakeTodoReminder reminder,
) async {
  tester.view.physicalSize = const Size(1800, 3000);
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        sessionStoreProvider.overrideWithValue(FakeSessionStore(_session)),
        authApiProvider.overrideWithValue(FakeAuthApi()),
        databaseProvider.overrideWithValue(db),
        todoReminderProvider.overrideWithValue(reminder),
      ],
      child: const ShootLogApp(),
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> disposeApp(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox.shrink());
  for (var i = 0; i < 20; i++) {
    await tester.pump(const Duration(milliseconds: 10));
  }
}

Future<void> openTodoSection(WidgetTester tester) async {
  await tester.tap(find.byKey(const Key('tab_todo')));
  await tester.pumpAndSettle();
}

Future<void> confirmDefaultDateTime(WidgetTester tester) async {
  await tester.tap(find.byKey(const Key('todo_date')));
  await tester.pumpAndSettle();
  await tester.tap(find.byKey(const Key('picker_confirm')));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('新建待办必须选时间，勾选后取消提醒，恢复后重排', (tester) async {
    final db = makeDb();
    final reminder = FakeTodoReminder();
    await pumpApp(tester, db, reminder);
    await openTodoSection(tester);

    await tester.tap(find.byKey(const Key('add_todo')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('todo_title')), '催星野尾款');

    await tester.tap(find.byKey(const Key('todo_save')));
    await tester.pumpAndSettle();
    expect(find.text('请选择提醒时间'), findsOneWidget);

    await confirmDefaultDateTime(tester);
    await tester.tap(find.byKey(const Key('todo_save')));
    await tester.pumpAndSettle();

    expect(find.text('催星野尾款'), findsOneWidget);
    expect(reminder.scheduled, hasLength(1));
    expect(reminder.scheduled.single.title, '催星野尾款');
    expect(
      DateTime.now().difference(reminder.scheduled.single.dueDate).inMinutes.abs(),
      lessThanOrEqualTo(2),
    );

    final todo = (await TodoRepository(db).getAll()).single;
    await tester.tap(find.byKey(ValueKey('toggle_todo_${todo.id}')));
    await tester.pumpAndSettle();

    expect(find.text('催星野尾款'), findsNothing);
    final doneHeader = find.byKey(const Key('toggle_done_todos'));
    expect(doneHeader, findsOneWidget);
    expect(
      find.descendant(of: doneHeader, matching: find.text('已完成')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: doneHeader, matching: find.text('1')),
      findsOneWidget,
    );
    expect(reminder.cancelled, contains(todo.id));

    await tester.tap(find.byKey(const Key('toggle_done_todos')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(ValueKey('toggle_todo_${todo.id}')));
    await tester.pumpAndSettle();

    expect(find.text('催星野尾款'), findsOneWidget);
    expect(reminder.scheduled, hasLength(2));

    await disposeApp(tester);
    await db.close();
  });

  testWidgets('待办显示日期时间与项目，编辑和删除同步提醒', (tester) async {
    final db = makeDb();
    final reminder = FakeTodoReminder();
    final now = DateTime.now();
    final space = (await SpaceRepository(db).getAll()).first;
    final projectId = await ProjectRepository(db).create(
      name: '婚礼跟拍',
      spaceId: space.id,
    );

    final dueDate = DateTime(now.year, now.month, now.day + 3, 18, 0);
    final todoId = await TodoRepository(db).create(
      title: '补拍合同附件',
      dueDate: dueDate,
      projectId: projectId,
    );

    await pumpApp(tester, db, reminder);
    await openTodoSection(tester);

    final todo = (await TodoRepository(db).getAll()).single;
    expect(todo.projectId, projectId);
    expect(find.textContaining('婚礼跟拍'), findsWidgets);
    expect(
      find.textContaining(formatMonthDay(todo.dueDate)),
      findsWidgets,
    );

    await tester.tap(find.text('补拍合同附件'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const Key('todo_title')),
      '补拍合同附件（已改）',
    );
    await tester.tap(find.byKey(const Key('todo_save')));
    await tester.pumpAndSettle();
    expect(find.text('补拍合同附件（已改）'), findsOneWidget);
    expect(reminder.scheduled, hasLength(1));

    await tester.tap(find.text('补拍合同附件（已改）'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('todo_delete')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('删除'));
    await tester.pumpAndSettle();

    expect(await TodoRepository(db).getAll(), isEmpty);
    expect(reminder.cancelled, contains(todoId));

    await disposeApp(tester);
    await db.close();
  });

  testWidgets('逾期待办排在最前且时间标红', (tester) async {
    final db = makeDb();
    final reminder = FakeTodoReminder();
    final now = DateTime.now();
    final todos = TodoRepository(db);
    final overdueId = await todos.create(
      title: '逾期的事',
      dueDate: now.subtract(const Duration(days: 1)),
    );
    final futureId = await todos.create(
      title: '以后的事',
      dueDate: now.add(const Duration(days: 1)),
    );

    await pumpApp(tester, db, reminder);
    await openTodoSection(tester);

    final overdueMeta = find.byKey(ValueKey('todo_meta_$overdueId'));
    final futureMeta = find.byKey(ValueKey('todo_meta_$futureId'));
    expect(overdueMeta, findsOneWidget);
    expect(futureMeta, findsOneWidget);

    final errorColor = Theme.of(tester.element(overdueMeta)).colorScheme.error;
    expect(tester.widget<Text>(overdueMeta).style?.color, errorColor);
    expect(tester.widget<Text>(futureMeta).style?.color, isNot(errorColor));
    expect(
      tester.getTopLeft(overdueMeta).dy < tester.getTopLeft(futureMeta).dy,
      isTrue,
    );

    await disposeApp(tester);
    await db.close();
  });

  testWidgets('逾期待办可一键顺延到明天', (tester) async {
    final db = makeDb();
    final reminder = FakeTodoReminder();
    final now = DateTime.now();
    final overdue = now.subtract(const Duration(days: 1));
    await TodoRepository(db).create(title: '催尾款', dueDate: overdue);

    await pumpApp(tester, db, reminder);
    await openTodoSection(tester);
    await tester.tap(find.text('催尾款'));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('postpone_tomorrow')), findsOneWidget);
    await tester.tap(find.byKey(const Key('postpone_tomorrow')));
    await tester.pumpAndSettle();

    final tomorrow = DateTime(
      now.year,
      now.month,
      now.day + 1,
      overdue.hour,
      overdue.minute,
    );
    expect(find.text(formatDateTimeMinute(tomorrow)), findsOneWidget);

    await disposeApp(tester);
    await db.close();
  });

  testWidgets('点通知会打开对应待办', (tester) async {
    final db = makeDb();
    final reminder = FakeTodoReminder();
    final now = DateTime.now();
    final id = await TodoRepository(db).create(
      title: '通知直达',
      dueDate: now.add(const Duration(hours: 2)),
    );
    addTearDown(() => todoOpenRequest.value = null);

    await pumpApp(tester, db, reminder);
    todoOpenRequest.value = id;
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    await tester.pumpAndSettle();

    final field = tester.widget<TextField>(
      find.byKey(const Key('todo_title')),
    );
    expect(field.controller!.text, '通知直达');

    await disposeApp(tester);
    await db.close();
  });

  testWidgets('待办按已逾期 / 今天 / 之后分组', (tester) async {
    final db = makeDb();
    final reminder = FakeTodoReminder();
    final now = DateTime.now();
    final endOfToday = DateTime(now.year, now.month, now.day + 1);
    final canHaveToday = now.add(const Duration(minutes: 5)).isBefore(endOfToday);
    final repo = TodoRepository(db);
    await repo.create(
      title: '逾期的事',
      dueDate: now.subtract(const Duration(days: 1)),
    );
    if (canHaveToday) {
      await repo.create(
        title: '今天的事',
        dueDate: now.add(const Duration(minutes: 5)),
      );
    }
    await repo.create(
      title: '以后的事',
      dueDate: now.add(const Duration(days: 3)),
    );

    await pumpApp(tester, db, reminder);
    await openTodoSection(tester);

    expect(find.byKey(const Key('todo_group_overdue')), findsOneWidget);
    expect(find.byKey(const Key('todo_group_later')), findsOneWidget);
    expect(find.text('逾期的事'), findsOneWidget);
    expect(find.text('以后的事'), findsOneWidget);
    if (canHaveToday) {
      expect(find.byKey(const Key('todo_group_today')), findsOneWidget);
      expect(find.text('今天的事'), findsOneWidget);
    }

    await disposeApp(tester);
    await db.close();
  });

  testWidgets('之后超过 8 条默认折叠，点组头展开', (tester) async {
    final db = makeDb();
    final reminder = FakeTodoReminder();
    final now = DateTime.now();
    final repo = TodoRepository(db);
    final ids = <int>[];
    for (var i = 0; i < 9; i++) {
      ids.add(
        await repo.create(
          title: '以后$i',
          dueDate: now.add(Duration(days: i + 2)),
        ),
      );
    }

    await pumpApp(tester, db, reminder);
    await openTodoSection(tester);

    final laterHeader = find.byKey(const Key('todo_group_later'));
    expect(laterHeader, findsOneWidget);
    expect(
      find.descendant(of: laterHeader, matching: find.text('9')),
      findsOneWidget,
    );
    expect(find.byKey(ValueKey('todo_${ids.first}')), findsNothing);

    await tester.tap(laterHeader);
    await tester.pumpAndSettle();
    expect(find.byKey(ValueKey('todo_${ids.first}')), findsOneWidget);

    await disposeApp(tester);
    await db.close();
  });

  testWidgets('时间流逝后待办会从今天移到已逾期', (tester) async {
    final db = makeDb();
    final base = DateTime(2026, 11, 2, 10);
    await TodoRepository(db).create(
      title: '交片',
      dueDate: base.add(const Duration(minutes: 5)),
    );

    Future<void> pumpSection(DateTime now) async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: [databaseProvider.overrideWithValue(db)],
          child: MaterialApp(
            home: Scaffold(
              body: SingleChildScrollView(child: TodoSection(now: now)),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    await pumpSection(base);
    expect(find.byKey(const Key('todo_group_today')), findsOneWidget);
    expect(find.byKey(const Key('todo_group_overdue')), findsNothing);

    await pumpSection(base.add(const Duration(minutes: 10)));
    expect(find.byKey(const Key('todo_group_overdue')), findsOneWidget);
    expect(find.byKey(const Key('todo_group_today')), findsNothing);

    await disposeApp(tester);
    await db.close();
  });

  testWidgets('已完成的逾期待办顺延后会回到待办', (tester) async {
    final db = makeDb();
    final reminder = FakeTodoReminder();
    final now = DateTime.now();
    final overdue = now.subtract(const Duration(days: 1));
    final repo = TodoRepository(db);
    final id = await repo.create(title: '催尾款', dueDate: overdue);
    await repo.setDone(id, true);

    await pumpApp(tester, db, reminder);
    await openTodoSection(tester);

    await tester.tap(find.byKey(const Key('toggle_done_todos')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('催尾款'));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('postpone_tomorrow')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('todo_save')));
    await tester.pumpAndSettle();

    final todo = await repo.findById(id);
    expect(todo!.done, isFalse);
    expect(
      todo.dueDate,
      DateTime(now.year, now.month, now.day + 1, overdue.hour, overdue.minute),
    );
    expect(find.byKey(const Key('todo_group_later')), findsOneWidget);
    expect(find.text('催尾款'), findsOneWidget);
    expect(reminder.scheduled.any((entry) => entry.id == id), isTrue);

    await disposeApp(tester);
    await db.close();
  });

  testWidgets('分组标题按状态着色：逾期红、今天黄、已完成绿', (tester) async {
    final db = makeDb();
    final now = DateTime.now();
    final repo = TodoRepository(db);
    await repo.create(
      title: '逾期',
      dueDate: now.subtract(const Duration(days: 1)),
    );
    final endOfToday = DateTime(now.year, now.month, now.day + 1);
    final canHaveToday = now
        .add(const Duration(minutes: 5))
        .isBefore(endOfToday);
    if (canHaveToday) {
      await repo.create(
        title: '今天',
        dueDate: now.add(const Duration(minutes: 5)),
      );
    }
    final doneId = await repo.create(
      title: '完成',
      dueDate: now.add(const Duration(days: 1)),
    );
    await repo.setDone(doneId, true);

    await pumpApp(tester, db, FakeTodoReminder());
    await openTodoSection(tester);

    final context = tester.element(
      find.byKey(const Key('todo_group_overdue')),
    );
    final scheme = Theme.of(context).colorScheme;
    final brightness = Theme.of(context).brightness;
    Color headerColor(Key key, String label) => tester
        .widget<Text>(
          find.descendant(of: find.byKey(key), matching: find.text(label)),
        )
        .style!
        .color!;

    expect(
      headerColor(const Key('todo_group_overdue'), '已逾期'),
      scheme.error,
    );
    if (canHaveToday) {
      expect(
        headerColor(const Key('todo_group_today'), '今天'),
        todoTodayColor(brightness),
      );
    }
    expect(
      headerColor(const Key('toggle_done_todos'), '已完成'),
      todoDoneColor(brightness),
    );

    await disposeApp(tester);
    await db.close();
  });
}
