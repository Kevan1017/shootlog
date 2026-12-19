import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/database/database_provider.dart';
import '../backup/auto_backup_controller.dart';
import 'data_meta.dart';
import 'data_overview.dart';

final dataMetaStoreProvider = Provider<DataMetaStore>(
  (ref) => FileDataMetaStore(),
);

final dataMetaProvider = AsyncNotifierProvider<DataMetaController, DataMeta>(
  DataMetaController.new,
);

class DataMetaController extends AsyncNotifier<DataMeta> {
  @override
  Future<DataMeta> build() => ref.read(dataMetaStoreProvider).read();

  Future<void> recordBackup(DateTime at) =>
      _record((store) => store.recordBackup(at));

  Future<void> recordRestore(DateTime at) =>
      _record((store) => store.recordRestore(at));

  Future<void> _record(
    Future<void> Function(DataMetaStore store) action,
  ) async {
    try {
      final store = ref.read(dataMetaStoreProvider);
      await action(store);
      state = AsyncData(await store.read());
    } catch (_) {
      // 时间戳只用于概况展示，失败不影响备份与恢复。
    }
  }
}

final dataOverviewServiceProvider = Provider<DataOverviewService>(
  (ref) => DataOverviewService(ref.watch(databaseProvider)),
);

DateTime? latestDateTime(Iterable<DateTime?> values) {
  DateTime? latest;
  for (final value in values) {
    if (value == null) continue;
    if (latest == null || value.isAfter(latest)) latest = value;
  }
  return latest;
}

final lastBackupAtProvider = Provider.autoDispose<DateTime?>((ref) {
  final meta = ref.watch(dataMetaProvider).value;
  final auto = ref.watch(autoBackupSettingsProvider).value;
  return latestDateTime([meta?.lastBackupAt, auto?.lastSuccessAt]);
});

final dataOverviewProvider = FutureProvider.autoDispose<DataOverview>((
  ref,
) async {
  final service = ref.watch(dataOverviewServiceProvider);
  final metaFuture = ref.watch(dataMetaProvider.future);
  final auto = ref.watch(autoBackupSettingsProvider).value;
  final base = await service.load();
  final meta = await metaFuture;
  return DataOverview(
    databaseBytes: base.databaseBytes,
    reportCount: base.reportCount,
    projectCount: base.projectCount,
    workLogCount: base.workLogCount,
    incomeCount: base.incomeCount,
    todoCount: base.todoCount,
    unreceivedIncomeCents: base.unreceivedIncomeCents,
    totalWorkMinutes: base.totalWorkMinutes,
    activeProjectCount: base.activeProjectCount,
    lastBackupAt: latestDateTime([meta.lastBackupAt, auto?.lastSuccessAt]),
    lastRestoreAt: meta.lastRestoreAt,
  );
});
