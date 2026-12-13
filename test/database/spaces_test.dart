import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shootlog/core/database/database.dart';
import 'package:shootlog/core/database/enums.dart';
import 'package:shootlog/data/repositories/project_repository.dart';
import 'package:shootlog/data/repositories/space_repository.dart';

import '../helpers/test_database.dart';

void main() {
  late AppDatabase db;
  late SpaceRepository spaces;
  late ProjectRepository projects;

  setUp(() async {
    db = openTestDatabase();
    spaces = SpaceRepository(db);
    projects = ProjectRepository(db);
  });

  tearDown(() => db.close());

  test('首次建库生成两个默认空间与归属', () async {
    final all = await spaces.getAll();
    expect(all.map((s) => s.name), ['公司项目', '个人项目']);
    expect(all.first.color, '#3B5BDB');
    expect(all.last.color, '#B45309');
    expect(all.first.kind, SpaceKind.work);
    expect(all.last.kind, SpaceKind.personal);
  });

  test('新建、改名、换色与换归属', () async {
    final id = await spaces.create(
      name: '短视频',
      color: '#0F766E',
      kind: SpaceKind.work,
    );

    expect(await spaces.rename(id, '短视频项目'), isTrue);
    expect(await spaces.updateColor(id, '#6D28D9'), isTrue);
    expect(await spaces.updateKind(id, SpaceKind.personal), isTrue);

    final space = (await spaces.getAll()).firstWhere((s) => s.id == id);
    expect(space.name, '短视频项目');
    expect(space.color, '#6D28D9');
    expect(space.kind, SpaceKind.personal);
  });

  test('空间名称重复时被拒绝', () async {
    await expectLater(
      spaces.create(name: '公司项目', color: '#0F766E', kind: SpaceKind.work),
      throwsA(
        predicate(
          (Object e) => e.toString().contains('UNIQUE constraint failed'),
        ),
      ),
    );
  });

  test('空空间可以删除', () async {
    final id = await spaces.create(
      name: '临时空间',
      color: '#475569',
      kind: SpaceKind.work,
    );

    expect(await spaces.delete(id), isTrue);
    expect((await spaces.getAll()).where((s) => s.id == id), isEmpty);
  });

  test('旧版本数据库升级时整库重建为默认数据', () async {
    final upgraded = AppDatabase(
      NativeDatabase.memory(
        setup: (raw) {
          raw.execute(
            'CREATE TABLE spaces ('
            'id INTEGER NOT NULL PRIMARY KEY AUTOINCREMENT, '
            'name TEXT NOT NULL UNIQUE, '
            'color TEXT NOT NULL, '
            'sort_order INTEGER NOT NULL DEFAULT 0)',
          );
          raw.execute(
            "INSERT INTO spaces (name, color, sort_order) "
            "VALUES ('公司拍摄', '#3B5BDB', 0)",
          );
          raw.execute(
            "INSERT INTO spaces (name, color, sort_order) "
            "VALUES ('我的私活', '#0F766E', 1)",
          );
          raw.userVersion = 6;
        },
      ),
    );
    addTearDown(upgraded.close);

    final upgradedSpaces = await SpaceRepository(upgraded).getAll();

    expect(upgradedSpaces.map((s) => s.name), ['公司项目', '个人项目']);
    expect(upgradedSpaces.first.kind, SpaceKind.work);
    expect(upgradedSpaces.last.kind, SpaceKind.personal);
  });

  test('有项目的空间不能删除', () async {
    final space = (await spaces.getAll()).first;
    final projectId = await projects.create(
      name: '占用空间的项目',
      spaceId: space.id,
    );

    expect(await spaces.projectCount(space.id), 1);
    expect(await spaces.delete(space.id), isFalse);
    expect((await spaces.getAll()).where((s) => s.id == space.id), hasLength(1));

    await projects.delete(projectId);
    expect(await spaces.delete(space.id), isTrue);
  });
}
