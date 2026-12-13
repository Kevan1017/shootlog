import 'package:flutter_test/flutter_test.dart';
import 'package:shootlog/core/database/database.dart';
import 'package:shootlog/data/repositories/project_repository.dart';
import 'package:shootlog/data/repositories/space_repository.dart';
import 'package:shootlog/data/repositories/work_log_repository.dart';
import 'package:shootlog/features/work_logs/work_log_summary.dart';

import '../helpers/test_database.dart';

void main() {
  late AppDatabase db;
  late ProjectRepository projects;
  late WorkLogRepository workLogs;

  setUp(() async {
    db = openTestDatabase();
    projects = ProjectRepository(db);
    workLogs = WorkLogRepository(db);
  });

  tearDown(() => db.close());

  test('累计与本月工时按记录统计', () async {
    final spaceId = (await SpaceRepository(db).getAll()).first.id;
    final projectId = await projects.create(
      name: '统计项目',
      spaceId: spaceId,
    );
    await workLogs.create(
      projectId: projectId,
      date: DateTime(2026, 9, 30),
      minutes: 60,
    );
    await workLogs.create(
      projectId: projectId,
      date: DateTime(2026, 10, 5),
      minutes: 480,
    );
    await workLogs.create(
      projectId: projectId,
      date: DateTime(2026, 10, 6),
      minutes: 120,
    );

    final logs = await workLogs.getByProject(projectId);

    expect(totalMinutes(logs), 660);
    expect(minutesInMonth(logs, DateTime(2026, 10)), 600);
    expect(minutesInMonth(logs, DateTime(2026, 9)), 60);
  });

  test('空记录时汇总为零', () {
    expect(totalMinutes(const []), 0);
    expect(minutesInMonth(const [], DateTime(2026, 10)), 0);
  });

  test('工时摘要按总分钟格式化', () async {
    final spaceId = (await SpaceRepository(db).getAll()).first.id;
    final projectId = await projects.create(
      name: '摘要项目',
      spaceId: spaceId,
    );
    await workLogs.create(
      projectId: projectId,
      date: DateTime(2026, 10, 5),
      minutes: 90,
    );
    await workLogs.create(
      projectId: projectId,
      date: DateTime(2026, 10, 6),
      minutes: 30,
    );

    final logs = await workLogs.getByProject(projectId);
    expect(workSummaryText(logs), '加班 2 小时');
    expect(workSummaryText(const []), '');
  });
}
