import 'package:drift/drift.dart' show Value;
import 'package:flutter_test/flutter_test.dart';
import 'package:shootlog/core/database/database.dart';
import 'package:shootlog/data/repositories/project_repository.dart';
import 'package:shootlog/data/repositories/space_repository.dart';
import 'package:shootlog/data/repositories/work_log_repository.dart';

import '../helpers/test_database.dart';

void main() {
  late AppDatabase db;
  late ProjectRepository projects;
  late WorkLogRepository workLogs;
  late int projectId;

  setUp(() async {
    db = openTestDatabase();
    projects = ProjectRepository(db);
    workLogs = WorkLogRepository(db);
    final spaceId = (await SpaceRepository(db).getAll()).first.id;
    projectId = await projects.create(name: '剧组工时项目', spaceId: spaceId);
  });

  tearDown(() => db.close());

  test('工时日期归一化到当天零点', () async {
    final id = await workLogs.create(
      projectId: projectId,
      date: DateTime(2026, 10, 31, 21, 45),
      minutes: 120,
    );

    final stored = await workLogs.findById(id);
    expect(stored!.date, DateTime(2026, 10, 31));
    expect(stored.minutes, 120);
    expect(stored.note, isNull);
  });

  test('同项目同日允许多条工时', () async {
    await workLogs.create(
      projectId: projectId,
      date: DateTime(2026, 10, 31, 21),
      minutes: 120,
    );
    await workLogs.create(
      projectId: projectId,
      date: DateTime(2026, 10, 31, 22),
      minutes: 60,
    );
    await workLogs.create(
      projectId: projectId,
      date: DateTime(2026, 10, 31, 23),
      minutes: 90,
    );

    expect(await workLogs.getByProject(projectId), hasLength(3));
  });

  test('不同项目同一天可各记工时', () async {
    final spaceId = (await SpaceRepository(db).getAll()).first.id;
    final otherProjectId = await projects.create(
      name: '另一个项目',
      spaceId: spaceId,
    );

    await workLogs.create(
      projectId: projectId,
      date: DateTime(2026, 10, 31),
      minutes: 120,
    );
    await workLogs.create(
      projectId: otherProjectId,
      date: DateTime(2026, 10, 31),
      minutes: 60,
    );

    expect(await workLogs.getByProject(projectId), hasLength(1));
    expect(await workLogs.getByProject(otherProjectId), hasLength(1));
  });

  test('更新单条工时', () async {
    final id = await workLogs.create(
      projectId: projectId,
      date: DateTime(2026, 10, 31),
      minutes: 120,
    );
    final log = await workLogs.findById(id);

    await workLogs.update(
      log!.copyWith(minutes: 180, note: const Value('补拍夜戏')),
    );

    final reloaded = await workLogs.findById(id);
    expect(reloaded!.minutes, 180);
    expect(reloaded.note, '补拍夜戏');
  });

  test('删除单条工时', () async {
    final id = await workLogs.create(
      projectId: projectId,
      date: DateTime(2026, 10, 31),
      minutes: 120,
    );

    expect(await workLogs.delete(id), 1);
    expect(await workLogs.findById(id), isNull);
  });

  test('删除项目级联删除该项目的工时', () async {
    await workLogs.create(
      projectId: projectId,
      date: DateTime(2026, 10, 31),
      minutes: 120,
    );

    await projects.delete(projectId);

    expect(await workLogs.getByProject(projectId), isEmpty);
  });

  test('时间段按最终时长合计，只填时长时区间为空', () async {
    final id = await workLogs.createWithSegments(
      projectId: projectId,
      date: DateTime(2026, 12, 12, 7),
      segments: const [
        WorkLogSegmentInput(
          startMinute: 420,
          endMinute: 540,
          autoMinutes: 120,
          minutes: 60,
        ),
        WorkLogSegmentInput(
          startMinute: 1140,
          endMinute: 1260,
          autoMinutes: 120,
          minutes: 120,
        ),
        WorkLogSegmentInput(autoMinutes: 0, minutes: 60),
      ],
      note: '拷贝素材',
    );

    final stored = await workLogs.findById(id);
    expect(stored!.minutes, 240);
    expect(stored.note, '拷贝素材');

    final segments = await workLogs.getSegments(id);
    expect(segments, hasLength(3));
    expect(segments.first.startMinute, 420);
    expect(segments.first.minutes, 60);
    expect(segments.last.startMinute, isNull);
    expect(segments.last.endMinute, isNull);
    expect(segments.last.minutes, 60);
  });

  test('跨夜区间原样保存，自动时长由界面计算', () async {
    final id = await workLogs.createWithSegments(
      projectId: projectId,
      date: DateTime(2026, 12, 12),
      segments: const [
        WorkLogSegmentInput(
          startMinute: 1380,
          endMinute: 120,
          autoMinutes: 180,
          minutes: 180,
        ),
      ],
    );

    final segments = await workLogs.getSegments(id);
    expect(segments.single.startMinute, 1380);
    expect(segments.single.endMinute, 120);
    expect(segments.single.autoMinutes, 180);
    expect(segments.single.minutes, 180);
  });

  test('删除加班记录级联删除时间段', () async {
    final id = await workLogs.createWithSegments(
      projectId: projectId,
      date: DateTime(2026, 12, 12),
      segments: const [WorkLogSegmentInput(autoMinutes: 0, minutes: 60)],
    );

    await workLogs.delete(id);

    expect(await workLogs.getSegments(id), isEmpty);
  });

  test('整条覆盖加班记录并替换时间段', () async {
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
        WorkLogSegmentInput(autoMinutes: 0, minutes: 60),
      ],
      note: '旧备注',
    );

    await workLogs.updateWithSegments(
      workLogId: id,
      date: DateTime(2026, 12, 12, 9),
      segments: const [
        WorkLogSegmentInput(
          startMinute: 1140,
          endMinute: 120,
          autoMinutes: 180,
          minutes: 180,
        ),
      ],
    );

    final stored = await workLogs.findById(id);
    expect(stored!.date, DateTime(2026, 12, 12));
    expect(stored.minutes, 180);
    expect(stored.note, isNull);

    final segments = await workLogs.getSegments(id);
    expect(segments, hasLength(1));
    expect(segments.single.startMinute, 1140);
    expect(segments.single.endMinute, 120);
    expect(segments.single.minutes, 180);
  });

  test('覆盖更新同样拒绝空段与零合计', () {
    expect(
      () => workLogs.updateWithSegments(
        workLogId: 1,
        date: DateTime(2026, 12, 12),
        segments: const [],
      ),
      throwsArgumentError,
    );
    expect(
      () => workLogs.updateWithSegments(
        workLogId: 1,
        date: DateTime(2026, 12, 12),
        segments: const [WorkLogSegmentInput(minutes: 0)],
      ),
      throwsArgumentError,
    );
  });

  test('时间段为空或合计为 0 时拒绝保存', () {
    expect(
      () => workLogs.createWithSegments(
        projectId: projectId,
        date: DateTime(2026, 12, 12),
        segments: const [],
      ),
      throwsArgumentError,
    );
    expect(
      () => workLogs.createWithSegments(
        projectId: projectId,
        date: DateTime(2026, 12, 12),
        segments: const [WorkLogSegmentInput(minutes: 0)],
      ),
      throwsArgumentError,
    );
  });
}
