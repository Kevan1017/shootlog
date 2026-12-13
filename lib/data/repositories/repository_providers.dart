import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/database/database_provider.dart';
import 'daily_report_repository.dart';
import 'income_record_repository.dart';
import 'project_repository.dart';
import 'space_repository.dart';
import 'todo_repository.dart';
import 'work_log_repository.dart';

final projectRepositoryProvider = Provider<ProjectRepository>(
  (ref) => ProjectRepository(ref.watch(databaseProvider)),
);

final dailyReportRepositoryProvider = Provider<DailyReportRepository>(
  (ref) => DailyReportRepository(ref.watch(databaseProvider)),
);

final spaceRepositoryProvider = Provider<SpaceRepository>(
  (ref) => SpaceRepository(ref.watch(databaseProvider)),
);

final workLogRepositoryProvider = Provider<WorkLogRepository>(
  (ref) => WorkLogRepository(ref.watch(databaseProvider)),
);

final incomeRecordRepositoryProvider = Provider<IncomeRecordRepository>(
  (ref) => IncomeRecordRepository(ref.watch(databaseProvider)),
);

final todoRepositoryProvider = Provider<TodoRepository>(
  (ref) => TodoRepository(ref.watch(databaseProvider)),
);
