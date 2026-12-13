import 'auto_backup_fingerprint.dart';
import 'auto_backup_scheduler.dart';
import 'auto_backup_settings.dart';
import 'backup_api.dart';

enum AutoBackupOutcome { uploaded, skipped, failed }

class AutoBackupRunResult {
  const AutoBackupRunResult._(this.outcome, this.skipReason, this.message);

  const AutoBackupRunResult.uploaded()
    : this._(AutoBackupOutcome.uploaded, null, null);

  const AutoBackupRunResult.skipped(AutoBackupSkipReason reason)
    : this._(AutoBackupOutcome.skipped, reason, null);

  const AutoBackupRunResult.failed(String message)
    : this._(AutoBackupOutcome.failed, null, message);

  final AutoBackupOutcome outcome;
  final AutoBackupSkipReason? skipReason;
  final String? message;
}

typedef ArchiveBuilder = Future<List<int>> Function();
typedef ArchiveNamer = String Function({String prefix});
typedef CloudArchiveUploader =
    Future<void> Function(List<int> bytes, String filename);

/// 执行一次自动备份：判定 → 压缩 → 上传（服务器 + 已配置的云盘）→
/// 记录状态 → 清理旧的自动备份。
///
/// 所有任务经 [runExclusive] 串行执行，避免和手动备份同时压缩同一个库。
class AutoBackupRunner {
  AutoBackupRunner({
    required this.settingsStore,
    required this.fingerprint,
    required this.api,
    required this.createArchive,
    required this.archiveName,
    this.hasCloudTarget,
    this.uploadToCloud,
    DateTime Function()? now,
  }) : now = now ?? DateTime.now;

  /// 自动备份的文件名前缀，同时也是清理时的识别标记。
  static const autoPrefix = 'auto-';

  /// 服务器和云盘上最多保留的自动备份份数；手动备份不受影响。
  static const keepAutoBackups = 5;

  final AutoBackupSettingsStore settingsStore;
  final AutoBackupFingerprint fingerprint;
  final BackupApi api;
  final ArchiveBuilder createArchive;
  final ArchiveNamer archiveName;
  final Future<bool> Function()? hasCloudTarget;
  final CloudArchiveUploader? uploadToCloud;
  final DateTime Function() now;

  Future<void> _tail = Future<void>.value();

  /// 把任务排进串行队列；前一个失败不会卡住后面的任务。
  Future<T> runExclusive<T>(Future<T> Function() action) {
    final result = _tail.then((_) => action());
    _tail = result.then<void>((_) {}, onError: (_) {});
    return result;
  }

  Future<AutoBackupRunResult> runIfNeeded({required bool loggedIn}) =>
      runExclusive(() => _run(loggedIn: loggedIn));

  Future<bool> _cloudAvailable() async {
    if (hasCloudTarget == null || uploadToCloud == null) return false;
    try {
      return await hasCloudTarget!();
    } catch (_) {
      return false;
    }
  }

  Future<AutoBackupRunResult> _run({required bool loggedIn}) async {
    final settings = await settingsStore.read();
    if (!settings.enabled) {
      return const AutoBackupRunResult.skipped(AutoBackupSkipReason.disabled);
    }

    // 未登录只支持本地备份，自动备份整体不跑（云盘也一样）。
    if (!loggedIn) {
      return const AutoBackupRunResult.skipped(
        AutoBackupSkipReason.notLoggedIn,
      );
    }

    final hasCloud = await _cloudAvailable();
    final canServer = settings.serverEnabled;
    final canUpload = canServer || hasCloud;
    if (!canUpload) {
      return const AutoBackupRunResult.skipped(
        AutoBackupSkipReason.noTarget,
      );
    }

    final currentFingerprint = await fingerprint.compute();
    final currentTime = now();
    final decision = decideAutoBackup(
      settings: settings,
      loggedIn: canUpload,
      currentFingerprint: currentFingerprint,
      now: currentTime,
    );
    if (!decision.shouldRun) {
      return AutoBackupRunResult.skipped(decision.reason!);
    }

    final List<int> bytes;
    try {
      bytes = await createArchive();
    } catch (_) {
      const message = '备份失败，请稍后重试';
      await _record(settings.markFailure(message));
      return const AutoBackupRunResult.failed(message);
    }

    final filename = archiveName(prefix: autoPrefix);
    final errors = <String>[];
    var serverUploaded = false;
    var cloudUploaded = false;

    if (canServer) {
      try {
        await api.upload(bytes: bytes, filename: filename);
        serverUploaded = true;
      } on BackupApiException catch (e) {
        errors.add(e.message);
      } catch (_) {
        errors.add('备份失败，请稍后重试');
      }
    }

    if (hasCloud) {
      try {
        await uploadToCloud!(bytes, filename);
        cloudUploaded = true;
      } catch (e) {
        errors.add('$e');
      }
    }

    if (!serverUploaded && !cloudUploaded) {
      final message = errors.isNotEmpty ? errors.first : '备份失败，请稍后重试';
      await _record(settings.markFailure(message));
      return AutoBackupRunResult.failed(message);
    }

    await _record(settings.markSuccess(currentTime, currentFingerprint));
    // 云盘的旧备份由云盘上传回调自行清理，这里只清服务器。
    if (serverUploaded) await _prune();
    return const AutoBackupRunResult.uploaded();
  }

  /// 状态写盘失败不影响本次结果，最多导致下次重复备份一次。
  Future<void> _record(AutoBackupSettings settings) async {
    try {
      await settingsStore.write(settings);
    } catch (_) {}
  }

  /// 只删除超出保留份数的最旧自动备份；手动备份永不自动删除。
  Future<void> _prune() async {
    try {
      final items = await api.list();
      final autos =
          items
              .where(
                (item) =>
                    item.auto || item.filename.startsWith(autoPrefix),
              )
              .toList()
            ..sort((a, b) {
              final byTime = b.createdAt.compareTo(a.createdAt);
              return byTime != 0 ? byTime : b.id.compareTo(a.id);
            });
      for (final item in autos.skip(keepAutoBackups)) {
        try {
          await api.delete(item.id);
        } catch (_) {
          // 单份删除失败下次再清，不改变本次备份结果。
        }
      }
    } catch (_) {
      // 列表拉取失败下次再清。
    }
  }
}
