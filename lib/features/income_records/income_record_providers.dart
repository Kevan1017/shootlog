import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/database/database.dart';
import '../../data/repositories/repository_providers.dart';

final allIncomeRecordsProvider = StreamProvider<List<IncomeRecord>>(
  (ref) => ref.watch(incomeRecordRepositoryProvider).watchAll(),
);

final incomeRecordsProvider = StreamProvider.family<List<IncomeRecord>, int>(
  (ref, projectId) =>
      ref.watch(incomeRecordRepositoryProvider).watchByProject(projectId),
);
