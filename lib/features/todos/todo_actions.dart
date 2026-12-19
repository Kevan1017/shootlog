import '../../core/database/database.dart';
import '../../data/repositories/todo_repository.dart';
import 'todo_reminder.dart';

/// 待办写库与提醒调度的组合入口，界面只调用这里。
class TodoActions {
  TodoActions(this._repository, this._reminder);

  final TodoRepository _repository;
  final TodoReminder _reminder;

  Future<void> create({
    required String title,
    required DateTime dueDate,
    int? projectId,
  }) async {
    final id = await _repository.create(
      title: title,
      dueDate: dueDate,
      projectId: projectId,
    );
    await _reminder.schedule((id: id, title: title, dueDate: dueDate));
  }

  Future<void> update(
    int id, {
    required String title,
    required DateTime dueDate,
    int? projectId,
    bool reopen = false,
  }) async {
    await _repository.update(
      id,
      title: title,
      dueDate: dueDate,
      projectId: projectId,
    );
    if (reopen) {
      await _repository.setDone(id, false);
    }
    final todo = await _repository.findById(id);
    if (todo == null) return;
    if (todo.done) {
      await _reminder.cancel(id);
    } else {
      await _reminder.schedule((
        id: todo.id,
        title: todo.title,
        dueDate: todo.dueDate,
      ));
    }
  }

  Future<void> setDone(Todo todo, bool done) async {
    await _repository.setDone(todo.id, done);
    if (done) {
      await _reminder.cancel(todo.id);
    } else {
      await _reminder.schedule((
        id: todo.id,
        title: todo.title,
        dueDate: todo.dueDate,
      ));
    }
  }

  Future<void> delete(Todo todo) async {
    await _reminder.cancel(todo.id);
    await _repository.delete(todo.id);
  }

  Future<void> restore(Todo todo) async {
    await _repository.restore(todo);
    if (!todo.done) {
      await _reminder.schedule((
        id: todo.id,
        title: todo.title,
        dueDate: todo.dueDate,
      ));
    }
  }

  Future<int> resync() async {
    final todos = await _repository.getAll();
    return _reminder.resync([
      for (final todo in todos)
        if (!todo.done)
          (id: todo.id, title: todo.title, dueDate: todo.dueDate),
    ]);
  }
}
