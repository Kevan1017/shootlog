import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shootlog/app.dart';
import 'package:shootlog/core/database/database.dart';
import 'package:shootlog/core/database/database_provider.dart';
import 'package:shootlog/data/repositories/income_record_repository.dart';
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

Future<int> createPersonalProject(AppDatabase db, String name) async {
  final spaces = await SpaceRepository(db).getAll();
  return ProjectRepository(db).create(name: name, spaceId: spaces.last.id);
}

Future<void> openProject(WidgetTester tester, String name) async {
  await tester.tap(find.byKey(const Key('tab_projects')));
  await tester.pumpAndSettle();
  await tester.tap(find.text(name));
  await tester.pumpAndSettle();
}

Future<void> openIncomeOverview(WidgetTester tester) async {
  await tester.tap(find.byKey(const Key('tab_projects')));
  await tester.pumpAndSettle();
  await tester.tap(find.byKey(const Key('project_tab_income')));
  await tester.pumpAndSettle();
}

Finder _summaryValue(String key, String value) => find.descendant(
      of: find.byKey(Key(key)),
      matching: find.text(value),
    );

void main() {
  testWidgets('个人空间项目可记收入、更新汇总并一键结款', (tester) async {
    final db = makeDb();
    final projectId = await createPersonalProject(db, '婚礼跟拍');
    await pumpApp(tester, db);
    await openProject(tester, '婚礼跟拍');

    expect(find.text('累计收入'), findsOneWidget);
    expect(find.text('未结清'), findsOneWidget);
    expect(find.text('0.00 元'), findsNWidgets(2));
    expect(find.text('还没有记录'), findsOneWidget);
    expect(find.text('记一笔收入'), findsOneWidget);

    await tester.tap(find.byKey(const Key('add_income')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('income_save')));
    await tester.pumpAndSettle();
    expect(find.text('请输入正确的金额'), findsOneWidget);

    await tester.enterText(find.byKey(const Key('income_amount')), '800');
    await tester.enterText(find.byKey(const Key('income_event')), '午宴');
    await tester.tap(find.byKey(const Key('income_save')));
    await tester.pumpAndSettle();

    expect(find.text('800.00 元'), findsNWidgets(2));
    expect(find.text('午宴'), findsOneWidget);

    final records = await (db.select(db.incomeRecords)
          ..where((t) => t.projectId.equals(projectId)))
        .get();
    final record = records.single;
    expect(record.amount, 80000);
    expect(record.received, isFalse);

    await tester.tap(find.byKey(ValueKey('receive_income_${record.id}')));
    await tester.pumpAndSettle();

    expect(find.text('已结款'), findsOneWidget);
    expect(find.text('0.00 元'), findsOneWidget);
    expect(find.text('800.00 元'), findsOneWidget);
    final received = await IncomeRecordRepository(db).findById(record.id);
    expect(received!.received, isTrue);
    expect(received.receivedDate, isNotNull);

    await disposeApp(tester);
  });

  testWidgets('编辑收入记录可改金额与结款状态', (tester) async {
    final db = makeDb();
    final projectId = await createPersonalProject(db, '婚礼跟拍');
    final id = await IncomeRecordRepository(db).create(
      projectId: projectId,
      date: DateTime(2026, 1, 3),
      amount: 80000,
      event: '午宴',
    );

    await pumpApp(tester, db);
    await openProject(tester, '婚礼跟拍');

    await tester.tap(find.byKey(ValueKey('income_$id')));
    await tester.pumpAndSettle();
    expect(find.text('编辑收入'), findsOneWidget);

    await tester.enterText(find.byKey(const Key('income_amount')), '900');
    await tester.tap(find.byKey(const Key('income_received')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('income_received_date')), findsOneWidget);
    await tester.tap(find.byKey(const Key('income_save')));
    await tester.pumpAndSettle();

    expect(find.text('900.00 元'), findsOneWidget);
    expect(find.text('已结款'), findsOneWidget);
    expect(find.text('0.00 元'), findsOneWidget);
    final record = await IncomeRecordRepository(db).findById(id);
    expect(record!.amount, 90000);
    expect(record.received, isTrue);

    await disposeApp(tester);
  });

  testWidgets('删除收入记录后列表与汇总归零', (tester) async {
    final db = makeDb();
    final projectId = await createPersonalProject(db, '婚礼跟拍');
    final id = await IncomeRecordRepository(db).create(
      projectId: projectId,
      date: DateTime(2026, 1, 3),
      amount: 80000,
    );

    await pumpApp(tester, db);
    await openProject(tester, '婚礼跟拍');

    await tester.tap(find.byKey(ValueKey('income_$id')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('income_delete')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('删除'));
    await tester.pumpAndSettle();

    expect(find.text('还没有记录'), findsOneWidget);
    expect(find.text('0.00 元'), findsNWidgets(2));
    expect(
      await (db.select(db.incomeRecords)
            ..where((t) => t.projectId.equals(projectId)))
          .get(),
      isEmpty,
    );

    await disposeApp(tester);
  });

  testWidgets('没有收入记录时总览显示空状态', (tester) async {
    final db = makeDb();
    await pumpApp(tester, db);
    await openIncomeOverview(tester);

    expect(find.text('还没有收入记录'), findsOneWidget);
    expect(find.text('在个人项目的详情页记一笔收入'), findsOneWidget);
    expect(_summaryValue('income_summary_total', '0.00 元'), findsOneWidget);

    await disposeApp(tester);
  });

  testWidgets('收入总览汇总全部记录并可按未结清筛选', (tester) async {
    final db = makeDb();
    final weddingId = await createPersonalProject(db, '婚礼跟拍');
    final portraitId = await createPersonalProject(db, '写真拍摄');
    final repo = IncomeRecordRepository(db);
    final lunch = await repo.create(
      projectId: weddingId,
      date: DateTime(2026, 1, 3),
      amount: 80000,
      event: '午宴',
    );
    final paid = await repo.create(
      projectId: portraitId,
      date: DateTime(2026, 1, 4),
      amount: 120000,
      note: '尾款',
    );
    await repo.markReceived(paid, DateTime(2026, 1, 8));
    final retouch = await repo.create(
      projectId: portraitId,
      date: DateTime(2026, 1, 5),
      amount: 50000,
    );

    await pumpApp(tester, db);
    await openIncomeOverview(tester);

    expect(_summaryValue('income_summary_total', '2500.00 元'), findsOneWidget);
    expect(
      _summaryValue('income_summary_unreceived', '1300.00 元'),
      findsOneWidget,
    );
    expect(find.byKey(ValueKey('income_overview_$lunch')), findsOneWidget);
    expect(find.byKey(ValueKey('income_overview_$paid')), findsOneWidget);
    expect(find.byKey(ValueKey('income_overview_$retouch')), findsOneWidget);
    expect(find.text('已结款'), findsOneWidget);
    expect(find.text('未结款'), findsNWidgets(2));

    await tester.tap(find.byKey(const Key('income_filter_unreceived')));
    await tester.pumpAndSettle();

    expect(find.byKey(ValueKey('income_overview_$lunch')), findsOneWidget);
    expect(find.byKey(ValueKey('income_overview_$paid')), findsNothing);
    expect(find.byKey(ValueKey('income_overview_$retouch')), findsOneWidget);
    expect(find.text('已结款'), findsNothing);
    expect(_summaryValue('income_summary_total', '2500.00 元'), findsOneWidget);
    expect(
      _summaryValue('income_summary_unreceived', '1300.00 元'),
      findsOneWidget,
    );

    await tester.tap(find.byKey(const Key('income_filter_all')));
    await tester.pumpAndSettle();
    expect(find.byKey(ValueKey('income_overview_$paid')), findsOneWidget);

    await disposeApp(tester);
  });

  testWidgets('从收入总览编辑后可立即刷新汇总与状态', (tester) async {
    final db = makeDb();
    final projectId = await createPersonalProject(db, '婚礼跟拍');
    final id = await IncomeRecordRepository(db).create(
      projectId: projectId,
      date: DateTime(2026, 1, 3),
      amount: 80000,
      event: '午宴',
    );

    await pumpApp(tester, db);
    await openIncomeOverview(tester);

    await tester.tap(find.byKey(ValueKey('income_overview_$id')));
    await tester.pumpAndSettle();
    expect(find.text('编辑收入'), findsOneWidget);

    await tester.enterText(find.byKey(const Key('income_amount')), '900');
    await tester.tap(find.byKey(const Key('income_received')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('income_save')));
    await tester.pumpAndSettle();

    expect(_summaryValue('income_summary_total', '900.00 元'), findsOneWidget);
    expect(
      _summaryValue('income_summary_unreceived', '0.00 元'),
      findsOneWidget,
    );
    expect(find.text('已结款'), findsOneWidget);
    final record = await IncomeRecordRepository(db).findById(id);
    expect(record!.amount, 90000);
    expect(record.received, isTrue);

    await disposeApp(tester);
  });
}
