import '../../core/format.dart';
import 'backup_service.dart';
import 'local_files.dart';

typedef SnapshotLock = Future<void> Function(Future<void> Function() action);

class DailySnapshotService {
  DailySnapshotService({
    required this.backupService,
    required this.fileAccess,
    required this.lock,
    DateTime Function()? now,
  }) : now = now ?? DateTime.now;

  static const prefix = 'snapshot-';
  static const keepSnapshots = 7;

  final BackupService backupService;
  final LocalFileAccess fileAccess;
  final SnapshotLock lock;
  final DateTime Function() now;

  static String dateStamp(DateTime value) =>
      '${value.year}${twoDigits(value.month)}${twoDigits(value.day)}';

  static String snapshotName(DateTime value) =>
      '$prefix${dateStamp(value)}-'
      '${twoDigits(value.hour)}${twoDigits(value.minute)}'
      '${twoDigits(value.second)}.zip';

  /// 每天首次成功保存一份快照；任何失败都静默跳过，不阻断启动。
  Future<bool> runIfNeeded({DateTime? now}) async {
    final at = now ?? this.now();
    try {
      var saved = false;
      await lock(() async {
        saved = await _run(at);
      });
      return saved;
    } catch (_) {
      return false;
    }
  }

  Future<bool> _run(DateTime now) async {
    try {
      if (!await fileAccess.hasFolderAccess()) return false;
    } catch (_) {
      return false;
    }

    final List<LocalBackupFile> files;
    try {
      files = await fileAccess.listBackups();
    } catch (_) {
      return false;
    }

    final todayPrefix = '$prefix${dateStamp(now)}-';
    final snapshots = files
        .where((file) => file.name.startsWith(prefix))
        .toList();
    if (snapshots.any((file) => file.name.startsWith(todayPrefix))) {
      return false;
    }

    final List<int> bytes;
    try {
      bytes = await backupService.createArchive();
    } catch (_) {
      return false;
    }

    final saved = await fileAccess.saveSnapshot(
      filename: snapshotName(now),
      bytes: bytes,
    );
    if (!saved) return false;

    await _prune();
    return true;
  }

  Future<void> _prune() async {
    try {
      final files = await fileAccess.listBackups();
      final snapshots = files
          .where((file) => file.name.startsWith(prefix))
          .toList();
      for (final file in snapshots.skip(keepSnapshots)) {
        try {
          await fileAccess.deleteBackup(file.name);
        } catch (_) {
          // 单份删除失败下次再清。
        }
      }
    } catch (_) {
      // 清理失败不影响本次快照结果。
    }
  }
}
