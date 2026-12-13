import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shootlog/app.dart';
import 'package:shootlog/core/database/database.dart';
import 'package:shootlog/core/database/database_provider.dart';
import 'package:shootlog/core/format.dart';
import 'package:shootlog/data/repositories/daily_report_repository.dart';
import 'package:shootlog/data/repositories/project_repository.dart';
import 'package:shootlog/data/repositories/space_repository.dart';
import 'package:shootlog/data/repositories/work_log_repository.dart';
import 'package:shootlog/features/ai/ai_providers.dart';
import 'package:shootlog/features/ai/ai_report_service.dart';
import 'package:shootlog/features/auth/auth_controller.dart';
import 'package:shootlog/features/auth/auth_session.dart';
import 'package:shootlog/features/daily_reports/daily_report_providers.dart';
import 'package:shootlog/features/daily_reports/log_export.dart';

import '../helpers/ai_fakes.dart';
import '../helpers/auth_fakes.dart';

const _session = AuthSession(
  token: 'token-1',
  userId: 'user-1',
  identity: 'k@example.com',
);

class _FakeLogExporter implements LogExporter {
  final calls = <({String name, List<DailyReport> reports})>[];

  @override
  Future<void> export({
    required String name,
    required List<DailyReport> reports,
  }) async {
    calls.add((name: name, reports: reports));
  }
}

class _FailingLogExporter implements LogExporter {
  _FailingLogExporter(this.error);

  final Object error;

  @override
  Future<void> export({
    required String name,
    required List<DailyReport> reports,
  }) async {
    throw error;
  }
}

AppDatabase makeDb() {
  final db = AppDatabase(NativeDatabase.memory());
  addTearDown(db.close);
  return db;
}

Future<void> pumpApp(
  WidgetTester tester,
  AppDatabase db, {
  AiReportService? aiService,
  LogExporter? exporter,
}) async {
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        sessionStoreProvider.overrideWithValue(FakeSessionStore(_session)),
        authApiProvider.overrideWithValue(FakeAuthApi()),
        databaseProvider.overrideWithValue(db),
        if (aiService != null)
          aiReportServiceProvider.overrideWithValue(aiService),
        if (exporter != null) logExporterProvider.overrideWithValue(exporter),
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

Future<void> scrollToSelectedDay(WidgetTester tester) async {
  await tester.scrollUntilVisible(
    find.byKey(const Key('selected_day')),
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
  testWidgets('首页日历：写日志后当天出现标记并可编辑', (tester) async {
    final db = makeDb();
    await pumpApp(tester, db);
    expect(find.byKey(const Key('daily_calendar')), findsOneWidget);
    expect(find.text('本月还没有记录'), findsOneWidget);

    final today = DateTime.now();
    final day = DateTime(today.year, today.month, today.day);

    await tester.tap(find.byKey(const Key('create_daily')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('daily_title')), '外景补拍');
    await tester.enterText(
      find.byKey(const Key('daily_content')),
      '外景补拍两个镜头',
    );
    await tester.tap(find.byKey(const Key('daily_save')));
    await tester.pumpAndSettle();

    expect(
      find.byKey(ValueKey('mark_report_${formatDate(day)}')),
      findsOneWidget,
    );

    await scrollToSelectedDay(tester);
    expect(find.text('外景补拍'), findsOneWidget);

    await tester.ensureVisible(find.byKey(const Key('selected_day')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('selected_day')));
    await tester.pumpAndSettle();

    // 有日志时先进入查看模式，不直接给编辑框。
    expect(find.byKey(const Key('daily_content')), findsNothing);
    expect(find.text('外景补拍'), findsOneWidget);

    await tester.tap(find.byKey(const Key('edit_daily')));
    await tester.pumpAndSettle();

    final field = tester.widget<TextField>(
      find.byKey(const Key('daily_content')),
    );
    expect(field.controller!.text, '外景补拍两个镜头');

    await tester.enterText(find.byKey(const Key('daily_title')), '改过的标题');
    await tester.tap(find.byKey(const Key('daily_save')));
    await tester.pumpAndSettle();
    expect(find.text('改过的标题'), findsOneWidget);

    await disposeApp(tester);
  });

  testWidgets('从首页进入全部日志列表', (tester) async {
    final db = makeDb();
    await pumpApp(tester, db);

    await tester.tap(find.byKey(const Key('create_daily')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('daily_title')), '列表日志');
    await tester.enterText(find.byKey(const Key('daily_content')), '列表里的日志');
    await tester.tap(find.byKey(const Key('daily_save')));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('open_log_list')));
    await tester.pumpAndSettle();

    expect(
      find.byKey(ValueKey('daily_${formatDate(DateTime.now())}')),
      findsOneWidget,
    );
    expect(find.text('列表日志'), findsOneWidget);
    expect(find.text('列表里的日志'), findsOneWidget);

    await disposeApp(tester);
  });

  testWidgets('首页日历显示当天工时摘要与标记', (tester) async {
    final db = makeDb();
    final spaceId = (await SpaceRepository(db).getAll()).first.id;
    final projectId = await ProjectRepository(db).create(
      name: '工时项目',
      spaceId: spaceId,
    );
    await WorkLogRepository(db).create(
      projectId: projectId,
      date: DateTime.now(),
      minutes: 120,
    );

    await pumpApp(tester, db);

    expect(
      find.byKey(
        ValueKey('mark_hours_${formatDate(DateTime.now())}'),
      ),
      findsOneWidget,
    );
    expect(find.text('本月 0 天有日志 · 加班 2 小时'), findsOneWidget);

    await scrollToSelectedDay(tester);
    expect(find.text('加班 2 小时'), findsOneWidget);

    await disposeApp(tester);
  });

  testWidgets('点日期只选中，点当天卡片才进入编辑页', (tester) async {
    tester.view.physicalSize = const Size(1800, 3000);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);

    final db = makeDb();
    await pumpApp(tester, db);

    final now = DateTime.now();
    final target = DateTime(now.year, now.month, 2);

    await tester.tap(find.byKey(ValueKey('day_${formatDate(target)}')));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('daily_calendar')), findsOneWidget);
    expect(find.byKey(const Key('daily_content')), findsNothing);
    expect(find.byKey(const Key('edit_selected_day')), findsOneWidget);

    await tester.tap(find.byKey(const Key('edit_selected_day')));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('daily_content')), findsOneWidget);

    await disposeApp(tester);
  });

  testWidgets('日历可以滑动切换月份，非本月时可回到今天', (tester) async {
    tester.view.physicalSize = const Size(1800, 3000);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);

    final db = makeDb();
    await pumpApp(tester, db);

    final now = DateTime.now();
    final previous = DateTime(now.year, now.month - 1, 1);
    final calendar = find.byKey(const Key('daily_calendar'));

    expect(find.byKey(const Key('calendar_today')), findsNothing);

    await tester.fling(calendar, const Offset(260, 0), 1000);
    await tester.pumpAndSettle();
    expect(
      find.text('${previous.year}年${previous.month}月'),
      findsOneWidget,
    );
    expect(find.byKey(const Key('calendar_today')), findsOneWidget);

    await tester.tap(find.byKey(const Key('calendar_today')));
    await tester.pumpAndSettle();
    expect(find.text('${now.year}年${now.month}月'), findsOneWidget);
    expect(find.byKey(const Key('calendar_today')), findsNothing);

    await disposeApp(tester);
  });

  testWidgets('关键词生成日志并填入内容框', (tester) async {
    tester.view.physicalSize = const Size(1800, 3000);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);

    final db = makeDb();
    final service = FakeAiReportService();
    await pumpApp(tester, db, aiService: service);

    await tester.tap(find.byKey(const Key('create_daily')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('daily_title')), 'AI 生成的日志');

    expect(find.byKey(const Key('daily_ai_toggle')), findsOneWidget);
    expect(find.byKey(const Key('daily_keywords')), findsNothing);
    await tester.tap(find.byKey(const Key('daily_ai_toggle')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('daily_keywords')), findsOneWidget);

    await tester.enterText(
      find.byKey(const Key('daily_keywords')),
      '外景、补拍两个镜头',
    );
    await tester.tap(find.byKey(const Key('daily_generate')));
    await tester.pumpAndSettle();

    final field = tester.widget<TextField>(
      find.byKey(const Key('daily_content')),
    );
    expect(field.controller!.text, '生成的日志内容');
    expect(service.lastKeywords, '外景、补拍两个镜头');

    await tester.tap(find.byKey(const Key('daily_save')));
    await tester.pumpAndSettle();
    await scrollToSelectedDay(tester);

    expect(find.text('AI 生成的日志'), findsOneWidget);

    await disposeApp(tester);
  });

  testWidgets('日志可按月分组并导出 Word', (tester) async {
    final db = makeDb();
    final exporter = _FakeLogExporter();
    final now = DateTime.now();
    final first = DateTime(now.year, now.month, 1);
    final second = DateTime(now.year, now.month, 2);
    final repository = DailyReportRepository(db);
    await repository.save(date: first, title: '一号日志', content: '内容一');
    await repository.save(date: second, title: '二号日志', content: '内容二');

    await pumpApp(tester, db, exporter: exporter);
    await tester.tap(find.byKey(const Key('open_log_list')));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('log_mode_month')));
    await tester.pumpAndSettle();

    final label = '${now.year}年${now.month}月';
    expect(find.text(label), findsOneWidget);
    expect(find.text('2 篇'), findsOneWidget);

    await tester.tap(
      find.byKey(ValueKey('export_group_month_${formatDate(first)}')),
    );
    await tester.pumpAndSettle();

    expect(find.text('导出 Word'), findsOneWidget);
    await tester.enterText(find.byKey(const Key('export_name')), '十一月拍摄');
    await tester.tap(find.byKey(const Key('export_confirm')));
    await tester.pumpAndSettle();

    expect(exporter.calls, hasLength(1));
    expect(exporter.calls.single.name, '十一月拍摄');
    expect(exporter.calls.single.reports, hasLength(2));

    await disposeApp(tester);
  });

  testWidgets('原生插件未注册时提示重启 App', (tester) async {
    final db = makeDb();
    final exporter = _FailingLogExporter(
      MissingPluginException('未找到原生实现'),
    );
    final now = DateTime.now();
    final first = DateTime(now.year, now.month, 1);
    await DailyReportRepository(db).save(date: first, title: '一号日志');

    await pumpApp(tester, db, exporter: exporter);
    await tester.tap(find.byKey(const Key('open_log_list')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('log_mode_month')));
    await tester.pumpAndSettle();
    await tester.tap(
      find.byKey(ValueKey('export_group_month_${formatDate(first)}')),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('export_confirm')));
    await tester.pumpAndSettle();

    expect(find.textContaining('重启 App'), findsOneWidget);

    await disposeApp(tester);
  });

  testWidgets('分组头可复制该组全部日志', (tester) async {
    final db = makeDb();
    final now = DateTime.now();
    final first = DateTime(now.year, now.month, 1);
    final second = DateTime(now.year, now.month, 2);
    final repository = DailyReportRepository(db);
    await repository.save(date: first, title: '一号日志', content: '内容一');
    await repository.save(date: second, title: '二号日志', content: '内容二');

    final clipboardCalls = <MethodCall>[];
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.setData') clipboardCalls.add(call);
      return null;
    });
    addTearDown(
      () => messenger.setMockMethodCallHandler(SystemChannels.platform, null),
    );

    await pumpApp(tester, db);
    await tester.tap(find.byKey(const Key('open_log_list')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('log_mode_month')));
    await tester.pumpAndSettle();
    await tester.tap(
      find.byKey(ValueKey('copy_group_month_${formatDate(first)}')),
    );
    await tester.pumpAndSettle();

    expect(clipboardCalls, isNotEmpty);
    final text =
        (clipboardCalls.last.arguments as Map)['text'] as String;
    expect(text, contains(formatDate(first)));
    expect(text, contains(formatDate(second)));
    expect(text, contains('内容一'));
    expect(text, contains('内容二'));
    expect(find.text('已复制到剪贴板'), findsOneWidget);

    await disposeApp(tester);
  });
}
