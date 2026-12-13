import 'package:flutter_test/flutter_test.dart';
import 'package:shootlog/core/database/database.dart';
import 'package:shootlog/data/repositories/project_repository.dart';
import 'package:shootlog/data/repositories/space_repository.dart';
import 'package:shootlog/data/repositories/todo_repository.dart';

import '../helpers/test_database.dart';

void main() {
  late AppDatabase db;
  late TodoRepository todos;

  setUp(() {
    db = openTestDatabase();
    todos = TodoRepository(db);
  });

  tearDown(() => db.close());

  Future<List<String>> titles() async =>
      (await todos.getAll()).map((todo) => todo.title).toList();

  test('新建待办保留到分钟，秒被抹掉', () async {
    await todos.create(
      title: '催尾款',
      dueDate: DateTime(2026, 11, 5, 14, 30, 45),
    );

    final todo = (await todos.getAll()).single;
    expect(todo.dueDate, DateTime(2026, 11, 5, 14, 30));
    expect(todo.done, isFalse);
    expect(todo.doneAt, isNull);
    expect(todo.projectId, isNull);
  });

  test('未完成在前，按提醒时间升序', () async {
    await todos.create(
      title: '晚',
      dueDate: DateTime(2026, 11, 20, 10),
    );
    await todos.create(
      title: '早',
      dueDate: DateTime(2026, 11, 3, 9),
    );
    final doneId = await todos.create(
      title: '已完成但时间最早',
      dueDate: DateTime(2026, 11, 1, 8),
    );
    await todos.setDone(doneId, true);

    expect(await titles(), ['早', '晚', '已完成但时间最早']);
  });

  test('勾选完成带完成时间，取消后清空', () async {
    final id = await todos.create(
      title: '交片',
      dueDate: DateTime(2026, 11, 5, 14),
    );

    expect(await todos.setDone(id, true), isTrue);
    var todo = (await todos.getAll()).single;
    expect(todo.done, isTrue);
    expect(todo.doneAt, isNotNull);

    await todos.setDone(id, false);
    todo = (await todos.getAll()).single;
    expect(todo.done, isFalse);
    expect(todo.doneAt, isNull);
  });

  test('编辑可改提醒时间并清空项目', () async {
    final space = (await SpaceRepository(db).getAll()).first;
    final projectId = await ProjectRepository(db).create(
      name: 'A 项目',
      spaceId: space.id,
    );
    final id = await todos.create(
      title: '旧标题',
      dueDate: DateTime(2026, 11, 9, 9),
      projectId: projectId,
    );

    await todos.update(
      id,
      title: '新标题',
      dueDate: DateTime(2026, 11, 10, 8, 15),
      projectId: null,
    );

    final todo = (await todos.getAll()).single;
    expect(todo.title, '新标题');
    expect(todo.dueDate, DateTime(2026, 11, 10, 8, 15));
    expect(todo.projectId, isNull);
  });

  test('删除项目时待办保留，只解除关联', () async {
    final space = (await SpaceRepository(db).getAll()).first;
    final projects = ProjectRepository(db);
    final projectId = await projects.create(
      name: '会被删的项目',
      spaceId: space.id,
    );
    await todos.create(
      title: '跟项目绑着的待办',
      dueDate: DateTime(2026, 11, 5, 14),
      projectId: projectId,
    );

    await projects.delete(projectId);

    final todo = (await todos.getAll()).single;
    expect(todo.title, '跟项目绑着的待办');
    expect(todo.projectId, isNull);
  });

  test('删除待办', () async {
    final id = await todos.create(
      title: '删掉我',
      dueDate: DateTime(2026, 11, 5, 14),
    );

    expect(await todos.delete(id), 1);
    expect(await todos.getAll(), isEmpty);
  });
}
