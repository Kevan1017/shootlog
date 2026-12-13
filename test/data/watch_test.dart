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
  late int spaceId;

  setUp(() async {
    db = openTestDatabase();
    projects = ProjectRepository(db);
    workLogs = WorkLogRepository(db);
    spaceId = (await SpaceRepository(db).getAll()).first.id;
  });

  tearDown(() => db.close());

  test('新增项目后 watchAll 推送新列表', () async {
    final counts = <int>[];
    final sub = projects.watchAll().listen((list) => counts.add(list.length));
    await pumpEventQueue();

    await projects.create(name: '广告片', spaceId: spaceId);
    await pumpEventQueue();

    expect(counts.first, 0);
    expect(counts.last, 1);
    await sub.cancel();
  });

  test('新增工时后 watchByProject 推送新记录', () async {
    final projectId = await projects.create(
      name: '私活项目',
      spaceId: spaceId,
    );
    final counts = <int>[];
    final sub = workLogs
        .watchByProject(projectId)
        .listen((list) => counts.add(list.length));
    await pumpEventQueue();

    await workLogs.create(
      projectId: projectId,
      date: DateTime(2026, 10, 31),
      minutes: 120,
    );
    await pumpEventQueue();

    expect(counts.first, 0);
    expect(counts.last, 1);
    await sub.cancel();
  });
}
