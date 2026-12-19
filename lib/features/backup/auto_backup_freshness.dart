import 'auto_backup_settings.dart';

/// 超过该时长没有成功自动备份即视为过期。
const autoBackupStaleAfter = Duration(days: 7);

enum AutoBackupFreshness { disabled, failed, stale, fresh, never }

AutoBackupFreshness autoBackupFreshness(
  AutoBackupSettings settings, {
  DateTime? now,
}) {
  if (!settings.enabled) return AutoBackupFreshness.disabled;
  if (settings.lastFailure.isNotEmpty) return AutoBackupFreshness.failed;
  final lastSuccessAt = settings.lastSuccessAt;
  if (lastSuccessAt == null) return AutoBackupFreshness.never;
  final elapsed = (now ?? DateTime.now()).difference(lastSuccessAt);
  if (elapsed > autoBackupStaleAfter) return AutoBackupFreshness.stale;
  return AutoBackupFreshness.fresh;
}

bool autoBackupNeedsAttention(
  AutoBackupSettings settings, {
  DateTime? now,
}) {
  final freshness = autoBackupFreshness(settings, now: now);
  return freshness == AutoBackupFreshness.failed ||
      freshness == AutoBackupFreshness.stale;
}
