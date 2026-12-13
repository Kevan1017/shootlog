import 'package:flutter_test/flutter_test.dart';
import 'package:shootlog/core/database/database.dart';
import 'package:shootlog/core/database/enums.dart';
import 'package:shootlog/data/repositories/income_record_repository.dart';
import 'package:shootlog/data/repositories/project_repository.dart';
import 'package:shootlog/data/repositories/space_repository.dart';
import 'package:shootlog/data/repositories/todo_repository.dart';
import 'package:shootlog/data/repositories/work_log_repository.dart';

import '../helpers/test_database.dart';

void main() {
  late AppDatabase db;
  late ProjectRepository projects;
  late int spaceId;

  setUp(() async {
    db = openTestDatabase();
    projects = ProjectRepository(db);
    spaceId = (await SpaceRepository(db).getAll()).first.id;
  });

  tearDown(() => db.close());

  test('新建项目：默认进行中，合同额为空', () async {
    final id = await projects.create(
      name: '品牌广告片',
      spaceId: spaceId,
      clientName: '客户甲',
    );

    final project = await projects.findById(id);
    expect(project, isNotNull);
    expect(project!.name, '品牌广告片');
    expect(project.spaceId, spaceId);
    expect(project.clientName, '客户甲');
    expect(project.status, ProjectStatus.active);
    expect(project.contractAmount, isNull);
    expect(project.createdAt.isAfter(DateTime(2026, 1, 1)), isTrue);
  });

  test('项目合同总额按分保存', () async {
    final id = await projects.create(
      name: '婚礼跟拍',
      spaceId: spaceId,
      contractAmount: 1280000,
    );

    final project = await projects.findById(id);
    expect(project!.contractAmount, 1280000);
  });

  test('项目时间与地点可保存，日期归一化到当天', () async {
    final id = await projects.create(
      name: '新疆拍摄',
      spaceId: spaceId,
      startDate: DateTime(2026, 10, 1, 18, 30),
      endDate: DateTime(2026, 10, 5, 9),
      location: '乌鲁木齐',
    );

    final project = await projects.findById(id);
    expect(project!.startDate, DateTime(2026, 10, 1));
    expect(project.endDate, DateTime(2026, 10, 5));
    expect(project.location, '乌鲁木齐');
  });

  test('更新项目字段', () async {
    final id = await projects.create(name: '企业宣传片', spaceId: spaceId);
    final project = await projects.findById(id);

    final updated = await projects.update(
      project!.copyWith(name: '企业宣传片（终版）', status: ProjectStatus.completed),
    );
    final reloaded = await projects.findById(id);

    expect(updated, isTrue);
    expect(reloaded!.name, '企业宣传片（终版）');
    expect(reloaded.status, ProjectStatus.completed);
  });

  test('删除项目后查不到', () async {
    final id = await projects.create(name: '短片', spaceId: spaceId);

    expect(await projects.delete(id), 1);
    expect(await projects.findById(id), isNull);
    expect(await projects.getAll(), isEmpty);
  });

  test('删除项目级联删除工时与收入，待办解除项目关联', () async {
    final projectId = await projects.create(
      name: '待删除项目',
      spaceId: spaceId,
    );
    final workLogId = await WorkLogRepository(db).create(
      projectId: projectId,
      date: DateTime(2026, 11, 2),
      minutes: 60,
    );
    final incomeId = await IncomeRecordRepository(db).create(
      projectId: projectId,
      date: DateTime(2026, 11, 2),
      amount: 80000,
    );
    final todoId = await TodoRepository(db).create(
      title: '跟项目待办',
      dueDate: DateTime(2026, 11, 3, 9),
      projectId: projectId,
    );

    expect(await projects.delete(projectId), 1);
    expect(await WorkLogRepository(db).findById(workLogId), isNull);
    expect(await IncomeRecordRepository(db).findById(incomeId), isNull);
    final todo = await TodoRepository(db).findById(todoId);
    expect(todo, isNotNull);
    expect(todo!.projectId, isNull);
  });
}
