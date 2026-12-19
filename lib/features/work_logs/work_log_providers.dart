import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/database/database.dart';
import '../../data/repositories/repository_providers.dart';

final allWorkLogsProvider = StreamProvider<List<WorkLog>>(
  (ref) => ref.watch(workLogRepositoryProvider).watchAll(),
);

final workLogsProvider = StreamProvider.family<List<WorkLog>, int>(
  (ref, projectId) =>
      ref.watch(workLogRepositoryProvider).watchByProject(projectId),
);

final allWorkLogSegmentsProvider = StreamProvider<List<WorkLogSegment>>(
  (ref) => ref.watch(workLogRepositoryProvider).watchAllSegments(),
);

final workLogSegmentsProvider =
    StreamProvider.family<List<WorkLogSegment>, int>(
      (ref, workLogId) =>
          ref.watch(workLogRepositoryProvider).watchSegments(workLogId),
    );

