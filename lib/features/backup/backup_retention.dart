import 'auto_backup_runner.dart';
import 'backup_api.dart';
import 'webdav_api.dart';

/// 手动备份在服务器上只保留最近 5 份；自动备份同样按 5 份计算。
const keepManualBackups = 5;

Future<void> pruneManualBackups(
  BackupApi api, {
  int keep = keepManualBackups,
}) async {
  final items = await api.list();
  final manuals =
      items
          .where(
            (item) =>
                !item.auto &&
                !item.filename.startsWith(AutoBackupRunner.autoPrefix),
          )
          .toList()
        ..sort((a, b) {
          final byTime = b.createdAt.compareTo(a.createdAt);
          return byTime != 0 ? byTime : b.id.compareTo(a.id);
        });
  for (final item in manuals.skip(keep)) {
    try {
      await api.delete(item.id);
    } catch (_) {
      // 单份删除失败下次再清。
    }
  }
}

/// 云盘手动备份与自动备份都保留最近 5 份。
const keepCloudBackups = 5;

Future<void> pruneWebDavBackups(
  WebDavApi api, {
  int keepManual = keepCloudBackups,
  int keepAuto = AutoBackupRunner.keepAutoBackups,
}) async {
  // list() 已按修改时间从新到旧排序。
  final items = await api.list();
  final manuals = items.where((item) => !item.auto).toList();
  final autos = items.where((item) => item.auto).toList();
  for (final item in [...manuals.skip(keepManual), ...autos.skip(keepAuto)]) {
    try {
      await api.delete(item);
    } catch (_) {
      // 单份删除失败下次再清。
    }
  }
}
