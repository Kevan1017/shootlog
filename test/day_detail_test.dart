import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shootlog/app.dart';
import 'package:shootlog/core/database/database.dart';
import 'package:shootlog/core/database/database_provider.dart';
import 'package:shootlog/core/format.dart';
import 'package:shootlog/data/repositories/daily_report_repository.dart';
import 'package:shootlog/features/auth/auth_controller.dart';
import 'package:shootlog/features/auth/auth_session.dart';

import 'helpers/auth_fakes.dart';

const _session = AuthSession(
  token: 'token-1',
  userId: 'user-1',
  identity: 'k@example.com',
);

AppDatabase makeDb() => AppDatabase(NativeDatabase.memory());

Future<void> pumpApp(WidgetTester tester, AppDatabase db) async {
  tester.view.physicalSize = const Size(1800, 3000);
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);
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
  for (var i = 0; i < 20; i++) {
    await tester.pump(const Duration(milliseconds: 10));
  }
}

Future<void> openToday(WidgetTester tester) async {
  final dayKey = ValueKey('day_${formatDate(DateTime.now())}');
  await tester.scrollUntilVisible(
    find.byKey(dayKey),
    160,
    scrollable: find.byType(Scrollable).first,
  );
  await tester.pumpAndSettle();
  await tester.tap(find.byKey(dayKey));
  await tester.pumpAndSettle();
  await tester.tap(find.byKey(const Key('selected_day')));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('当天页标题必填，保存后回显标题与内容', (tester) async {
    final db = makeDb();
    await pumpApp(tester, db);
    await openToday(tester);

    expect(find.byKey(const Key('delete_daily')), findsNothing);

    await tester.enterText(
      find.byKey(const Key('daily_content')),
      '上午外景，下午婚礼',
    );
    await tester.pumpAndSettle();
    expect(find.text('共 9 字'), findsOneWidget);
    await tester.tap(find.byKey(const Key('daily_save')));
    await tester.pumpAndSettle();
    expect(find.text('请输入标题'), findsOneWidget);

    await tester.enterText(find.byKey(const Key('daily_title')), '外景补拍');
    await tester.tap(find.byKey(const Key('daily_save')));
    await tester.pumpAndSettle();

    final report = await DailyReportRepository(db).findByDate(DateTime.now());
    expect(report!.title, '外景补拍');
    expect(report.content, '上午外景，下午婚礼');

    await disposeApp(tester);
    await db.close();
  });

  testWidgets('有日志时右上角可删除当天标题与内容', (tester) async {
    final db = makeDb();
    await DailyReportRepository(db).save(
      date: DateTime.now(),
      title: '要删掉的日志',
      content: '内容',
    );

    await pumpApp(tester, db);
    await openToday(tester);

    expect(find.byKey(const Key('delete_daily')), findsOneWidget);
    await tester.tap(find.byKey(const Key('delete_daily')));
    await tester.pumpAndSettle();
    expect(find.text('删除当天日志'), findsOneWidget);

    await tester.tap(find.text('删除'));
    await tester.pumpAndSettle();

    expect(
      await DailyReportRepository(db).findByDate(DateTime.now()),
      isNull,
    );
    expect(find.byKey(const Key('daily_calendar')), findsOneWidget);

    await disposeApp(tester);
    await db.close();
  });

  testWidgets('重新进入当天页回显标题与内容，可切换到编辑', (tester) async {
    final db = makeDb();
    await DailyReportRepository(db).save(
      date: DateTime.now(),
      title: '外景补拍',
      content: '上午外景，下午婚礼',
    );

    await pumpApp(tester, db);
    await openToday(tester);

    // 已有日志：先进入查看模式，且不再有加班区块。
    expect(find.byKey(const Key('daily_title')), findsNothing);
    expect(find.text('外景补拍'), findsOneWidget);
    expect(find.text('上午外景，下午婚礼'), findsOneWidget);
    expect(find.text('加班'), findsNothing);
    expect(find.text('共 9 字'), findsOneWidget);
    expect(find.byKey(const Key('edit_daily_action')), findsNothing);

    await tester.tap(find.byKey(const Key('edit_daily')));
    await tester.pumpAndSettle();

    final titleField = tester.widget<TextField>(
      find.byKey(const Key('daily_title')),
    );
    expect(titleField.controller!.text, '外景补拍');
    final contentField = tester.widget<TextField>(
      find.byKey(const Key('daily_content')),
    );
    expect(contentField.controller!.text, '上午外景，下午婚礼');
    expect(find.text('共 9 字'), findsOneWidget);

    await tester.enterText(find.byKey(const Key('daily_content')), '只有一行');
    await tester.pumpAndSettle();
    expect(find.text('共 4 字'), findsOneWidget);
    expect(find.text('加班'), findsNothing);

    await disposeApp(tester);
    await db.close();
  });
}
