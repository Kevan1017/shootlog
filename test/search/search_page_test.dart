import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shootlog/app.dart';
import 'package:shootlog/core/database/database.dart';
import 'package:shootlog/core/database/database_provider.dart';
import 'package:shootlog/core/database/enums.dart';
import 'package:shootlog/core/theme.dart';
import 'package:shootlog/data/repositories/daily_report_repository.dart';
import 'package:shootlog/data/repositories/income_record_repository.dart';
import 'package:shootlog/data/repositories/project_repository.dart';
import 'package:shootlog/features/auth/auth_controller.dart';
import 'package:shootlog/features/auth/auth_session.dart';
import 'package:shootlog/features/daily_reports/day_detail_page.dart';
import 'package:shootlog/features/search/search_page.dart';

import '../helpers/auth_fakes.dart';

const _session = AuthSession(
  token: 'token-1',
  userId: 'user-1',
  identity: 'k@example.com',
);

Future<AppDatabase> seedDatabase() async {
  final db = AppDatabase(NativeDatabase.memory());
  addTearDown(db.close);

  final spaces = await db.select(db.spaces).get();
  final workSpace = spaces.firstWhere((space) => space.kind == SpaceKind.work);

  final reportRepo = DailyReportRepository(db);
  await reportRepo.save(
    date: DateTime(2026, 12, 12),
    title: '补拍产品特写与空镜',
    content: '下午补拍三个产品特写镜头，收音临时换了',
  );
  await reportRepo.save(
    date: DateTime(2026, 12, 10),
    title: '外景转场补拍',
    content: '补拍转场两条，光线比上周稳定',
  );
  await reportRepo.save(
    date: DateTime(2026, 12, 8),
    title: '整理素材',
    content: null,
  );

  final projectRepo = ProjectRepository(db);
  final projectId = await projectRepo.create(
    name: '补拍 · 华茂新品短片',
    spaceId: workSpace.id,
    clientName: '华茂家居',
  );
  await projectRepo.create(
    name: 'Nomad Shoot',
    spaceId: workSpace.id,
    clientName: 'ABC Studio',
  );
  await projectRepo.create(name: '年会记录', spaceId: workSpace.id);

  final incomeRepo = IncomeRecordRepository(db);
  await incomeRepo.create(
    projectId: projectId,
    date: DateTime(2026, 12, 12),
    amount: 350000,
    event: '补拍加场',
    note: '加拍两小时',
  );
  await incomeRepo.create(
    projectId: projectId,
    date: DateTime(2026, 12, 1),
    amount: 100000,
    event: '预付款',
    note: '合同首款',
  );

  return db;
}

Future<void> pumpSearch(WidgetTester tester, AppDatabase db) async {
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        databaseProvider.overrideWithValue(db),
        sessionStoreProvider.overrideWithValue(FakeSessionStore(_session)),
        authApiProvider.overrideWithValue(FakeAuthApi()),
      ],
      child: MaterialApp(
        theme: buildLightTheme(),
        home: const SearchPage(),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> disposeApp(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox.shrink());
  await tester.pump(const Duration(milliseconds: 1));
}

void main() {
  testWidgets('空输入时提示可搜索的内容类型', (tester) async {
    final db = await seedDatabase();
    await pumpSearch(tester, db);

    expect(find.text('搜索全部记录'), findsOneWidget);
    expect(find.textContaining('同时搜索日报、项目和收入'), findsOneWidget);
    expect(find.text('日报'), findsOneWidget);
    expect(find.text('项目'), findsOneWidget);
    expect(find.text('收入'), findsOneWidget);

    await disposeApp(tester);
  });

  testWidgets('输入关键词后按日志、项目、收入分组', (tester) async {
    final db = await seedDatabase();
    await pumpSearch(tester, db);

    await tester.enterText(find.byKey(const Key('search_field')), '补拍');
    await tester.pumpAndSettle();

    expect(find.text('找到 4 条结果'), findsOneWidget);
    expect(find.text('日志 · 2'), findsOneWidget);
    expect(find.text('项目 · 1'), findsOneWidget);
    expect(find.text('收入 · 1'), findsOneWidget);
    expect(find.text('补拍产品特写与空镜'), findsOneWidget);
    expect(find.text('外景转场补拍'), findsOneWidget);
    expect(find.text('补拍 · 华茂新品短片'), findsNWidgets(2));
    expect(find.text('3500.00 元'), findsOneWidget);
    expect(find.text('未结款'), findsOneWidget);

    await disposeApp(tester);
  });

  testWidgets('忽略首尾空格与英文大小写', (tester) async {
    final db = await seedDatabase();
    await pumpSearch(tester, db);

    await tester.enterText(find.byKey(const Key('search_field')), ' NOMAD ');
    await tester.pumpAndSettle();

    expect(find.text('找到 1 条结果'), findsOneWidget);
    expect(find.text('项目 · 1'), findsOneWidget);
    expect(find.text('Nomad Shoot'), findsOneWidget);
    expect(find.textContaining('日志 · '), findsNothing);

    await disposeApp(tester);
  });

  testWidgets('无结果时显示空态', (tester) async {
    final db = await seedDatabase();
    await pumpSearch(tester, db);

    await tester.enterText(find.byKey(const Key('search_field')), '不存在的词');
    await tester.pumpAndSettle();

    expect(find.text('没有找到相关内容'), findsOneWidget);

    await disposeApp(tester);
  });

  testWidgets('点击日志结果进入当天日志页', (tester) async {
    final db = await seedDatabase();
    await pumpSearch(tester, db);

    await tester.enterText(find.byKey(const Key('search_field')), '补拍');
    await tester.pumpAndSettle();

    await tester.tap(find.text('补拍产品特写与空镜'));
    await tester.pumpAndSettle();

    expect(find.byType(DayDetailPage), findsOneWidget);
    expect(find.text('补拍产品特写与空镜'), findsOneWidget);

    await disposeApp(tester);
  });

  testWidgets('首页右上角搜索入口进入搜索页', (tester) async {
    final db = await seedDatabase();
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

    await tester.tap(find.byKey(const Key('open_search')));
    await tester.pumpAndSettle();

    expect(find.byType(SearchPage), findsOneWidget);
    expect(find.byKey(const Key('search_field')), findsOneWidget);

    await disposeApp(tester);
  });
}
