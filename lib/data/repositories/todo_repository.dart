import 'package:drift/drift.dart';

import '../../core/database/database.dart';

class TodoRepository {
  TodoRepository(this._db);

  final AppDatabase _db;

  Stream<List<Todo>> watchAll() => (_db.select(_db.todos)..orderBy([
    (t) => OrderingTerm.asc(t.done),
    (t) => OrderingTerm.asc(t.dueDate),
    (t) => OrderingTerm.desc(t.createdAt),
  ])).watch();

  Future<List<Todo>> getAll() => (_db.select(_db.todos)..orderBy([
    (t) => OrderingTerm.asc(t.done),
    (t) => OrderingTerm.asc(t.dueDate),
    (t) => OrderingTerm.desc(t.createdAt),
  ])).get();

  Future<Todo?> findById(int id) =>
      (_db.select(_db.todos)..where((t) => t.id.equals(id)))
          .getSingleOrNull();

  Future<int> create({
    required String title,
    required DateTime dueDate,
    int? projectId,
  }) => _db.into(_db.todos).insert(
    TodosCompanion.insert(
      title: title,
      dueDate: _minuteOf(dueDate),
      projectId: Value(projectId),
    ),
  );

  Future<bool> update(
    int id, {
    required String title,
    required DateTime dueDate,
    int? projectId,
  }) async {
    final updated = await (_db.update(_db.todos)
          ..where((t) => t.id.equals(id)))
        .write(
          TodosCompanion(
            title: Value(title),
            dueDate: Value(_minuteOf(dueDate)),
            projectId: Value(projectId),
          ),
        );
    return updated > 0;
  }

  Future<bool> setDone(int id, bool done) async {
    final updated = await (_db.update(_db.todos)
          ..where((t) => t.id.equals(id)))
        .write(
          TodosCompanion(
            done: Value(done),
            doneAt: Value(done ? DateTime.now() : null),
          ),
        );
    return updated > 0;
  }

  Future<int> delete(int id) =>
      (_db.delete(_db.todos)..where((t) => t.id.equals(id))).go();

  Future<int> restore(Todo todo) => _db.into(_db.todos).insert(
    TodosCompanion.insert(
      id: Value(todo.id),
      title: todo.title,
      dueDate: _minuteOf(todo.dueDate),
      projectId: Value(todo.projectId),
      done: Value(todo.done),
      doneAt: Value(todo.doneAt),
      createdAt: Value(todo.createdAt),
    ),
  );

  DateTime _minuteOf(DateTime value) => DateTime(
    value.year,
    value.month,
    value.day,
    value.hour,
    value.minute,
  );
}
