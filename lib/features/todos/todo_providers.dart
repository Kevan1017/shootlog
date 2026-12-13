import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/database/database.dart';
import '../../data/repositories/repository_providers.dart';
import 'todo_actions.dart';
import 'todo_reminder.dart';

final todoListProvider = StreamProvider<List<Todo>>(
  (ref) => ref.watch(todoRepositoryProvider).watchAll(),
);

final todoReminderProvider = Provider<TodoReminder>(
  (ref) => LocalTodoReminder(),
);

final todoActionsProvider = Provider<TodoActions>(
  (ref) => TodoActions(
    ref.watch(todoRepositoryProvider),
    ref.watch(todoReminderProvider),
  ),
);
