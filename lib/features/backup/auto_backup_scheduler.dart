import 'auto_backup_settings.dart';

/// 两次自动备份之间的最小间隔，避免频繁上传。
const autoBackupMinInterval = Duration(minutes: 15);

enum AutoBackupSkipReason { disabled, notLoggedIn, noTarget, tooSoon, unchanged }

class AutoBackupDecision {
  const AutoBackupDecision.run() : reason = null;

  const AutoBackupDecision.skip(AutoBackupSkipReason this.reason);

  final AutoBackupSkipReason? reason;

  bool get shouldRun => reason == null;
}

/// 判断此刻是否应该执行一次自动备份。
///
/// 只看四个条件：已开启、已登录、距上次成功超过最小间隔、数据有变化。
/// 通知权限、网络等运行期问题不参与判定，由执行器负责记录失败。
AutoBackupDecision decideAutoBackup({
  required AutoBackupSettings settings,
  required bool loggedIn,
  required String currentFingerprint,
  required DateTime now,
  Duration minInterval = autoBackupMinInterval,
}) {
  if (!settings.enabled) {
    return const AutoBackupDecision.skip(AutoBackupSkipReason.disabled);
  }
  if (!loggedIn) {
    return const AutoBackupDecision.skip(AutoBackupSkipReason.notLoggedIn);
  }

  final lastSuccessAt = settings.lastSuccessAt;
  if (lastSuccessAt != null && now.difference(lastSuccessAt) < minInterval) {
    // 包含时钟被调早导致 now 早于上次成功的情况，按「太近」跳过。
    return const AutoBackupDecision.skip(AutoBackupSkipReason.tooSoon);
  }

  if (currentFingerprint == settings.fingerprint) {
    return const AutoBackupDecision.skip(AutoBackupSkipReason.unchanged);
  }

  return const AutoBackupDecision.run();
}
