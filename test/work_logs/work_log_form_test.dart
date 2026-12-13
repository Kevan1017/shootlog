import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shootlog/core/database/database.dart';
import 'package:shootlog/core/database/database_provider.dart';
import 'package:shootlog/data/repositories/project_repository.dart';
import 'package:shootlog/data/repositories/space_repository.dart';
import 'package:shootlog/data/repositories/work_log_repository.dart';
import 'package:shootlog/features/work_logs/work_log_form_sheet.dart';

void main() {
  late AppDatabase db;
  late WorkLogRepository workLogs;
  late int projectId;

  setUp(() async {
    db = AppDatabase(NativeDatabase.memory());
    workLogs = WorkLogRepository(db);
    final spaceId = (await SpaceRepository(db).getAll()).first.id;
    projectId = await ProjectRepository(db).create(
      name: '剧组加班项目',
      spaceId: spaceId,
    );
  });

  tearDown(() => db.close());

  Future<void> openForm(WidgetTester tester, {WorkLog? log}) async {
    tester.view.physicalSize = const Size(1800, 3000);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [databaseProvider.overrideWithValue(db)],
        child: MaterialApp(
          home: Builder(
            builder: (context) => Scaffold(
              body: Center(
                child: ElevatedButton(
                  onPressed: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => Scaffold(
                        body: WorkLogFormSheet(
                          projectId: projectId,
                          log: log,
                        ),
                      ),
                    ),
                  ),
                  child: const Text('open'),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
  }

  test('跨夜自动时长按次日计算', () {
    expect(segmentAutoMinutes(420, 540), 120);
    expect(segmentAutoMinutes(1380, 120), 180);
    expect(segmentAutoMinutes(null, 120), isNull);
    expect(segmentAutoMinutes(120, 120), isNull);
  });

  testWidgets('记加班日期使用三列日期弹层', (tester) async {
    await openForm(tester);

    await tester.tap(find.byKey(const Key('worklog_date')));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('date_picker_sheet')), findsOneWidget);
  });

  testWidgets('选择开始和结束时间后自动计算时长', (tester) async {
    await openForm(tester);

    await tester.tap(find.byKey(const Key('worklog_segment_start_0')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('time_picker_confirm')));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('worklog_segment_end_0')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('time_picker_confirm')));
    await tester.pumpAndSettle();

    expect(find.text('自动 1 小时'), findsOneWidget);
    expect(find.text('1 小时'), findsWidgets);
  });

  testWidgets('只填时长时多段累加并保存', (tester) async {
    await openForm(tester);

    await tester.enterText(
      find.byKey(const Key('worklog_segment_minutes_0')),
      '1',
    );
    await tester.tap(find.byKey(const Key('worklog_add_segment')));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const Key('worklog_segment_minutes_1')),
      '2',
    );
    await tester.pumpAndSettle();

    expect(find.text('3 小时'), findsOneWidget);

    await tester.ensureVisible(find.byKey(const Key('worklog_save')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('worklog_save')));
    await tester.pumpAndSettle();

    final logs = await workLogs.getByProject(projectId);
    expect(logs, hasLength(1));
    expect(logs.single.minutes, 180);
    final segments = await workLogs.getSegments(logs.single.id);
    expect(segments, hasLength(2));
    expect(segments.first.startMinute, isNull);
    expect(segments.first.minutes, 60);
    expect(segments.last.minutes, 120);
  });

  testWidgets('最多添加 5 个时间段', (tester) async {
    await openForm(tester);

    for (var i = 0; i < 4; i++) {
      await tester.tap(find.byKey(const Key('worklog_add_segment')));
      await tester.pumpAndSettle();
    }

    expect(find.byKey(const Key('worklog_segment_minutes_4')), findsOneWidget);
    expect(find.text('最多 5 段'), findsOneWidget);
    expect(
      tester
          .widget<OutlinedButton>(find.byKey(const Key('worklog_add_segment')))
          .onPressed,
      isNull,
    );
  });

  testWidgets('编辑已有加班时回填并整条覆盖', (tester) async {
    final id = await workLogs.createWithSegments(
      projectId: projectId,
      date: DateTime(2026, 12, 11),
      segments: const [
        WorkLogSegmentInput(
          startMinute: 420,
          endMinute: 540,
          autoMinutes: 120,
          minutes: 60,
        ),
      ],
      note: '旧备注',
    );
    final log = await workLogs.findById(id);

    await openForm(tester, log: log);

    expect(find.text('编辑加班'), findsOneWidget);
    expect(find.text('开始 07:00'), findsOneWidget);
    expect(find.text('结束 09:00'), findsOneWidget);
    expect(find.text('旧备注'), findsOneWidget);

    await tester.enterText(
      find.byKey(const Key('worklog_segment_minutes_0')),
      '3',
    );
    await tester.enterText(find.byKey(const Key('worklog_note')), '');
    await tester.ensureVisible(find.byKey(const Key('worklog_save')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('worklog_save')));
    await tester.pumpAndSettle();

    final logs = await workLogs.getByProject(projectId);
    expect(logs, hasLength(1));
    expect(logs.single.minutes, 180);
    expect(logs.single.note, isNull);
    final segments = await workLogs.getSegments(id);
    expect(segments, hasLength(1));
    expect(segments.single.startMinute, 420);
    expect(segments.single.minutes, 180);
  });

  testWidgets('时长未填时拒绝保存', (tester) async {
    await openForm(tester);

    await tester.ensureVisible(find.byKey(const Key('worklog_save')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('worklog_save')));
    await tester.pumpAndSettle();

    expect(find.text('请填写每段加班时长'), findsOneWidget);
    expect(await workLogs.getByProject(projectId), isEmpty);
  });
}
