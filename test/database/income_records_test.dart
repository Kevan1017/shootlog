import 'package:drift/drift.dart' show Value;
import 'package:flutter_test/flutter_test.dart';
import 'package:shootlog/core/database/database.dart';
import 'package:shootlog/data/repositories/income_record_repository.dart';
import 'package:shootlog/data/repositories/project_repository.dart';
import 'package:shootlog/data/repositories/space_repository.dart';

import '../helpers/test_database.dart';

void main() {
  late AppDatabase db;
  late ProjectRepository projects;
  late IncomeRecordRepository records;
  late int projectId;

  setUp(() async {
    db = openTestDatabase();
    projects = ProjectRepository(db);
    records = IncomeRecordRepository(db);
    final spaceId = (await SpaceRepository(db).getAll()).last.id;
    projectId = await projects.create(name: '婚礼跟拍', spaceId: spaceId);
  });

  tearDown(() => db.close());

  test('新建收入记录：日期归一化、金额存分、默认未结款', () async {
    final id = await records.create(
      projectId: projectId,
      date: DateTime(2026, 1, 3, 21, 45),
      amount: 80000,
      event: '午宴',
    );

    final stored = await records.findById(id);
    expect(stored!.date, DateTime(2026, 1, 3));
    expect(stored.amount, 80000);
    expect(stored.received, isFalse);
    expect(stored.receivedDate, isNull);
    expect(stored.event, '午宴');
    expect(stored.note, isNull);
  });

  test('同项目同日允许多条收入记录', () async {
    await records.create(
      projectId: projectId,
      date: DateTime(2026, 1, 3, 10),
      amount: 80000,
    );
    await records.create(
      projectId: projectId,
      date: DateTime(2026, 1, 3, 18),
      amount: 60000,
    );

    expect(await records.watchByProject(projectId).first, hasLength(2));
  });

  test('标记结款：写入结款状态与结款日期', () async {
    final id = await records.create(
      projectId: projectId,
      date: DateTime(2026, 1, 3),
      amount: 80000,
    );

    await records.markReceived(id, DateTime(2026, 1, 10, 15, 30));

    final stored = await records.findById(id);
    expect(stored!.received, isTrue);
    expect(stored.receivedDate, DateTime(2026, 1, 10));
  });

  test('更新单条收入记录', () async {
    final id = await records.create(
      projectId: projectId,
      date: DateTime(2026, 1, 3),
      amount: 80000,
    );
    final record = await records.findById(id);

    await records.update(
      record!.copyWith(amount: 90000, note: const Value('含快剪')),
    );

    final reloaded = await records.findById(id);
    expect(reloaded!.amount, 90000);
    expect(reloaded.note, '含快剪');
  });

  test('删除单条收入记录', () async {
    final id = await records.create(
      projectId: projectId,
      date: DateTime(2026, 1, 3),
      amount: 80000,
    );

    expect(await records.delete(id), 1);
    expect(await records.findById(id), isNull);
  });

  test('删除项目级联删除该项目的收入记录', () async {
    await records.create(
      projectId: projectId,
      date: DateTime(2026, 1, 3),
      amount: 80000,
    );

    await projects.delete(projectId);

    expect(await records.watchByProject(projectId).first, isEmpty);
  });

  test('新增收入记录后 watchAll 推送新列表', () async {
    final counts = <int>[];
    final sub = records.watchAll().listen((list) => counts.add(list.length));
    await pumpEventQueue();

    await records.create(
      projectId: projectId,
      date: DateTime(2026, 1, 3),
      amount: 80000,
    );
    await pumpEventQueue();

    expect(counts.first, 0);
    expect(counts.last, 1);
    await sub.cancel();
  });
}
