import 'package:shootlog/features/todos/todo_reminder.dart';

class FakeTodoReminder implements TodoReminder {
  final scheduled = <TodoReminderEntry>[];
  final cancelled = <int>[];
  final resynced = <List<TodoReminderEntry>>[];

  @override
  Future<void> schedule(TodoReminderEntry entry) async => scheduled.add(entry);

  @override
  Future<void> cancel(int id) async => cancelled.add(id);

  @override
  Future<int> resync(Iterable<TodoReminderEntry> entries) async {
    final list = entries.toList();
    resynced.add(list);
    return list.length;
  }
}
