import 'package:flutter_test/flutter_test.dart';
import 'package:shootlog/features/backup/auto_backup_scheduler.dart';
import 'package:shootlog/features/backup/auto_backup_settings.dart';

final _now = DateTime(2026, 12, 13, 15);

AutoBackupDecision decide({
  bool enabled = true,
  bool loggedIn = true,
  DateTime? lastSuccessAt,
  String lastFingerprint = 'fp-1',
  String currentFingerprint = 'fp-2',
  DateTime? now,
  Duration minInterval = autoBackupMinInterval,
}) => decideAutoBackup(
  settings: AutoBackupSettings(
    enabled: enabled,
    lastSuccessAt: lastSuccessAt,
    fingerprint: lastFingerprint,
  ),
  loggedIn: loggedIn,
  currentFingerprint: currentFingerprint,
  now: now ?? _now,
  minInterval: minInterval,
);

void main() {
  test('开关关闭时跳过', () {
    final decision = decide(
      enabled: false,
      lastSuccessAt: _now.subtract(const Duration(days: 1)),
    );

    expect(decision.shouldRun, isFalse);
    expect(decision.reason, AutoBackupSkipReason.disabled);
  });

  test('未登录时跳过', () {
    final decision = decide(
      loggedIn: false,
      lastSuccessAt: _now.subtract(const Duration(days: 1)),
    );

    expect(decision.reason, AutoBackupSkipReason.notLoggedIn);
  });

  test('距上次成功不足最小间隔时跳过', () {
    final decision = decide(
      lastSuccessAt: _now.subtract(const Duration(minutes: 10)),
    );

    expect(decision.reason, AutoBackupSkipReason.tooSoon);
  });

  test('刚好达到最小间隔时允许执行', () {
    final decision = decide(
      lastSuccessAt: _now.subtract(autoBackupMinInterval),
    );

    expect(decision.shouldRun, isTrue);
    expect(decision.reason, isNull);
  });

  test('数据指纹未变化时跳过', () {
    final decision = decide(
      lastSuccessAt: _now.subtract(const Duration(hours: 2)),
      currentFingerprint: 'fp-1',
    );

    expect(decision.reason, AutoBackupSkipReason.unchanged);
  });

  test('从未成功过且有数据时允许执行', () {
    final decision = decide();

    expect(decision.shouldRun, isTrue);
  });

  test('时钟被调早时按太近跳过', () {
    final decision = decide(lastSuccessAt: _now.add(const Duration(hours: 1)));

    expect(decision.reason, AutoBackupSkipReason.tooSoon);
  });

  test('数据有变化且间隔足够时执行', () {
    final decision = decide(
      lastSuccessAt: _now.subtract(const Duration(hours: 2)),
    );

    expect(decision.shouldRun, isTrue);
  });
}
