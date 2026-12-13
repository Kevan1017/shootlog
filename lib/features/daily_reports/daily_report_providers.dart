import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/database/database.dart';
import '../../data/repositories/repository_providers.dart';
import 'log_export.dart';

final dailyReportsProvider = StreamProvider<List<DailyReport>>(
  (ref) => ref.watch(dailyReportRepositoryProvider).watchAll(),
);

final logExporterProvider = Provider<LogExporter>(
  (ref) => DocxLogExporter(),
);
