import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/config/app_config.dart';
import '../../core/format.dart';
import '../../core/theme.dart';
import '../../core/widgets/app_card.dart';
import '../../core/widgets/app_section_label.dart';
import '../ai/ai_settings_page.dart';
import '../auth/auth_controller.dart';
import '../auth/change_password_page.dart';
import '../auth/login_page.dart';
import '../backup/auto_backup_controller.dart';
import '../backup/auto_backup_freshness.dart';
import '../backup/auto_backup_settings.dart';
import '../backup/backup_page.dart';
import '../backup/backup_providers.dart';
import '../data_overview/data_overview.dart';
import '../data_overview/data_overview_providers.dart';
import '../update/update_check_row.dart';

class _BackupSummary {
  const _BackupSummary({required this.count, required this.bytes});

  final int count;
  final int bytes;
}

final _backupSummaryProvider = FutureProvider.autoDispose<_BackupSummary?>((
  ref,
) async {
  final auth = ref.watch(authControllerProvider).value;
  if (auth == null ||
      !auth.authenticated ||
      auth.serverStatus != ServerStatus.connected) {
    return null;
  }
  try {
    final items = await ref.read(backupApiProvider).list();
    var bytes = 0;
    for (final item in items) {
      bytes += item.size;
    }
    return _BackupSummary(count: items.length, bytes: bytes);
  } catch (_) {
    return null;
  }
});

class AccountPage extends ConsumerWidget {
  const AccountPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scheme = Theme.of(context).colorScheme;
    final auth = ref.watch(authControllerProvider).value;
    final authenticated = auth?.authenticated ?? false;
    final identity = auth?.identity;
    final autoBackup = ref.watch(autoBackupSettingsProvider).value;
    final now = DateTime.now();
    final autoBackupFreshnessValue = autoBackup == null
        ? AutoBackupFreshness.disabled
        : autoBackupFreshness(autoBackup, now: now);
    final autoBackupWarning =
        autoBackup != null && autoBackupNeedsAttention(autoBackup, now: now);
    final autoBackupStale =
        autoBackupFreshnessValue == AutoBackupFreshness.stale;
    final backupRowValue = switch (autoBackup) {
      null => null,
      AutoBackupSettings(lastSuccessAt: final last?) =>
        '上次成功 ${formatMonthDayTime(last)}',
      final settings when settings.enabled => '尚未成功备份',
      _ => null,
    };
    final status = auth?.serverStatus ?? ServerStatus.unknown;
    final backupSummary = ref.watch(_backupSummaryProvider).value;
    final dataOverview = ref.watch(dataOverviewProvider).value;

    return Scaffold(
      appBar: AppBar(title: const Text('我的')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.lg,
          AppSpacing.sm,
          AppSpacing.lg,
          AppSpacing.xxl,
        ),
        children: [
          _IdentityHero(
            authenticated: authenticated,
            identity: identity,
            status: status,
            serverAddress: AppConfig.apiBaseUrl,
            latencyMs: auth?.latencyMs,
            lastVerifiedAt: auth?.lastVerifiedAt,
            backupSummary: backupSummary,
            overview: dataOverview,
          ),
          if (authenticated && status == ServerStatus.unreachable)
            Padding(
              padding: const EdgeInsets.fromLTRB(4, 10, 4, 0),
              child: Text(
                '本地数据可正常使用，联网后可恢复。',
                style: TextStyle(fontSize: 12, color: scheme.onSurfaceVariant),
              ),
            ),
          if (!authenticated)
            Padding(
              padding: const EdgeInsets.fromLTRB(4, 10, 4, 0),
              child: Text(
                '登录后可开启云端备份、AI 设置与修改密码',
                style: TextStyle(fontSize: 12, color: scheme.onSurfaceVariant),
              ),
            ),
          if (authenticated) ...[
            const SizedBox(height: AppSpacing.lg),
            const AppSectionLabel('账号'),
            const SizedBox(height: AppSpacing.sm),
            AppCard(
              padding: EdgeInsets.zero,
              child: _AccountRow(
                key: const Key('change_password'),
                icon: Icons.lock_outline_rounded,
                label: '修改密码',
                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => const ChangePasswordPage(),
                  ),
                ),
              ),
            ),
          ],
          const SizedBox(height: AppSpacing.lg),
          const AppSectionLabel('设置'),
          const SizedBox(height: AppSpacing.sm),
          AppCard(
            padding: EdgeInsets.zero,
            child: Column(
              children: [
                _AccountRow(
                  key: const Key('backup_settings'),
                  icon: Icons.cloud_upload_outlined,
                  label: '备份与恢复',
                  value: backupRowValue,
                  warning: autoBackupWarning,
                  warningLabel: autoBackupStale ? '自动备份超过 7 天未成功' : '自动备份失败',
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(builder: (_) => const BackupPage()),
                  ),
                ),
                _rowDivider(context),
                _AccountRow(
                  key: const Key('ai_settings'),
                  icon: Icons.tune_rounded,
                  label: 'AI 设置',
                  dimmed: !authenticated,
                  locked: !authenticated,
                  value: authenticated ? null : '登录后可用',
                  onTap: authenticated
                      ? () => Navigator.of(context).push(
                          MaterialPageRoute<void>(
                            builder: (_) => const AiSettingsPage(),
                          ),
                        )
                      : null,
                ),
                _rowDivider(context),
                const UpdateCheckRow(),
              ],
            ),
          ),
          const SizedBox(height: AppSpacing.lg),
          const AppSectionLabel('数据档案'),
          const SizedBox(height: AppSpacing.sm),
          _DataOverviewCard(
            overview: dataOverview,
            onOpenBackup: () => Navigator.of(
              context,
            ).push(MaterialPageRoute<void>(builder: (_) => const BackupPage())),
          ),
          if (authenticated)
            Padding(
              padding: const EdgeInsets.only(top: AppSpacing.lg),
              child: SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  key: const Key('sign_out'),
                  onPressed: () =>
                      ref.read(authControllerProvider.notifier).signOut(),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: scheme.error,
                    backgroundColor: scheme.surface,
                    side: BorderSide(
                      color: scheme.error.withValues(alpha: 0.35),
                    ),
                    minimumSize: const Size.fromHeight(46),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(AppRadius.button),
                    ),
                    textStyle: const TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  icon: const Icon(Icons.logout_rounded, size: 18),
                  label: const Text('退出登录'),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _rowDivider(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Divider(
      height: 1,
      indent: 54,
      color: scheme.outline.withValues(alpha: 0.55),
    );
  }
}

class _IdentityHero extends StatelessWidget {
  const _IdentityHero({
    required this.authenticated,
    required this.identity,
    required this.status,
    required this.serverAddress,
    required this.latencyMs,
    required this.lastVerifiedAt,
    required this.backupSummary,
    required this.overview,
  });

  final bool authenticated;
  final String? identity;
  final ServerStatus status;
  final String serverAddress;
  final int? latencyMs;
  final DateTime? lastVerifiedAt;
  final _BackupSummary? backupSummary;
  final DataOverview? overview;

  String get _initial {
    final text = (identity ?? '').trim();
    if (text.isEmpty) return '?';
    return String.fromCharCode(text.runes.first).toUpperCase();
  }

  String get _verifiedText {
    final value = lastVerifiedAt;
    if (value == null) return '—';
    final now = DateTime.now();
    final sameDay =
        value.year == now.year &&
        value.month == now.month &&
        value.day == now.day;
    return sameDay ? formatTime(value) : formatMonthDayTime(value);
  }

  String get _backupText {
    final summary = backupSummary;
    if (summary == null) return '—';
    if (summary.count == 0) return '0 份';
    return '${summary.count} 份 · ${formatBackupSize(summary.bytes)}';
  }

  String get _unreceivedText {
    final cents = overview?.unreceivedIncomeCents;
    return cents == null ? '—' : formatYuanCompact(cents);
  }

  String get _workText {
    final minutes = overview?.totalWorkMinutes;
    return minutes == null ? '—' : '${formatHoursValue(minutes)} 小时';
  }

  String get _activeText {
    final count = overview?.activeProjectCount;
    return count == null ? '—' : '$count 个';
  }

  @override
  Widget build(BuildContext context) {
    final statusLabel = switch (status) {
      ServerStatus.unknown => '正在校验…',
      ServerStatus.connected => '已连接',
      ServerStatus.unreachable => '未连接',
    };
    final dotColor = switch (status) {
      ServerStatus.connected => const Color(0xFFD5FBE6),
      ServerStatus.unreachable => const Color(0xFFFFD3C8),
      ServerStatus.unknown => AppColors.heroSecondary,
    };
    final showLatency = status == ServerStatus.connected && latencyMs != null;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 14),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(22),
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [AppColors.heroGradientStart, AppColors.heroGradientEnd],
        ),
        boxShadow: const [
          BoxShadow(
            color: AppColors.heroShadow,
            blurRadius: 18,
            offset: Offset(0, 8),
          ),
        ],
      ),
      child: Column(
        children: [
          Row(
            children: [
              Container(
                width: 46,
                height: 46,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: const Color(0x26FFFFFF),
                  shape: BoxShape.circle,
                  border: Border.all(color: const Color(0x38FFFFFF)),
                ),
                child: authenticated
                    ? Text(
                        _initial,
                        style: const TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.w600,
                          color: Colors.white,
                        ),
                      )
                    : const Icon(
                        Icons.person_outline,
                        size: 22,
                        color: Colors.white,
                      ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      authenticated ? (identity ?? '—') : '未登录',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w600,
                        color: Colors.white,
                      ),
                    ),
                    const SizedBox(height: 4),
                    if (authenticated)
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerLeft,
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Container(
                              width: 7,
                              height: 7,
                              decoration: BoxDecoration(
                                color: dotColor,
                                shape: BoxShape.circle,
                              ),
                            ),
                            const SizedBox(width: 6),
                            Text(
                              statusLabel,
                              style: const TextStyle(
                                fontSize: 12,
                                color: AppColors.heroSecondary,
                              ),
                            ),
                            if (showLatency) ...[
                              const SizedBox(width: 6),
                              const Text(
                                '·',
                                style: TextStyle(
                                  fontSize: 12,
                                  color: AppColors.heroSecondary,
                                ),
                              ),
                              const SizedBox(width: 6),
                              Text(
                                '$latencyMs ms',
                                key: const Key('account_latency'),
                                style: const TextStyle(
                                  fontSize: 12,
                                  color: AppColors.heroSecondary,
                                ),
                              ),
                            ],
                          ],
                        ),
                      )
                    else
                      const Text(
                        '本地记录可正常使用',
                        style: TextStyle(
                          fontSize: 12,
                          color: AppColors.heroSecondary,
                        ),
                      ),
                  ],
                ),
              ),
              if (authenticated) ...[
                const SizedBox(width: 8),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 9,
                    vertical: 5,
                  ),
                  decoration: BoxDecoration(
                    color: AppColors.heroChipBg,
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Text(
                        '云端',
                        style: TextStyle(
                          fontSize: 11,
                          color: AppColors.heroChipFg,
                        ),
                      ),
                      const SizedBox(width: 4),
                      Text(
                        _backupText,
                        key: const Key('account_cloud_backups'),
                        style: const TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: AppColors.heroChipFg,
                        ),
                      ),
                    ],
                  ),
                ),
              ] else ...[
                const SizedBox(width: 8),
                FilledButton(
                  key: const Key('login_entry'),
                  onPressed: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(builder: (_) => const LoginPage()),
                  ),
                  style: FilledButton.styleFrom(
                    backgroundColor: AppColors.heroChipBg,
                    foregroundColor: AppColors.heroChipFg,
                    minimumSize: const Size(0, 36),
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    shape: const StadiumBorder(),
                    textStyle: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  child: const Text('登录'),
                ),
              ],
            ],
          ),
          if (authenticated) ...[
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 12),
              child: Divider(height: 1, color: AppColors.heroDivider),
            ),
            Row(
              children: [
                Expanded(
                  child: _HeroMetric(
                    label: '未结回款',
                    value: _unreceivedText,
                    valueKey: const Key('hero_unreceived'),
                  ),
                ),
                Expanded(
                  child: _HeroMetric(
                    label: '累计加班',
                    value: _workText,
                    valueKey: const Key('hero_work_minutes'),
                  ),
                ),
                Expanded(
                  child: _HeroMetric(
                    label: '进行中项目',
                    value: _activeText,
                    valueKey: const Key('hero_active_projects'),
                  ),
                ),
              ],
            ),
            const Padding(
              padding: EdgeInsets.only(top: 12),
              child: Divider(height: 1, color: AppColors.heroDivider),
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                const Icon(
                  Icons.dns_outlined,
                  size: 13,
                  color: AppColors.heroSecondary,
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    serverAddress,
                    key: const Key('account_server'),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 12,
                      color: AppColors.heroSecondary,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                const Text(
                  '最近校验',
                  style: TextStyle(
                    fontSize: 11,
                    color: AppColors.heroSecondary,
                  ),
                ),
                const SizedBox(width: 6),
                Text(
                  _verifiedText,
                  key: const Key('account_verified'),
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w500,
                    color: Colors.white,
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

class _HeroMetric extends StatelessWidget {
  const _HeroMetric({
    required this.label,
    required this.value,
    required this.valueKey,
  });

  final String label;
  final String value;
  final Key valueKey;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          height: 22,
          child: Align(
            alignment: Alignment.centerLeft,
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(
                value,
                key: valueKey,
                maxLines: 1,
                style: const TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.w600,
                  height: 1.1,
                  color: Colors.white,
                ),
              ),
            ),
          ),
        ),
        const SizedBox(height: 3),
        Text(
          label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(fontSize: 11, color: AppColors.heroSecondary),
        ),
      ],
    );
  }
}

class _DataOverviewCard extends StatelessWidget {
  const _DataOverviewCard({required this.overview, required this.onOpenBackup});

  final DataOverview? overview;
  final VoidCallback onOpenBackup;

  String _count(int? value, String unit) => value == null ? '—' : '$value$unit';

  String _time(DateTime? value) =>
      value == null ? '—' : formatDateTimeMinute(value);

  @override
  Widget build(BuildContext context) {
    final dividerColor = Theme.of(context).colorScheme.outline
        .withValues(alpha: 0.55);

    return AppCard(
      padding: EdgeInsets.zero,
      child: Column(
        children: [
          IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _DataCell(
                  label: '本地数据库',
                  value: overview?.databaseBytes == null
                      ? '—'
                      : formatBackupSize(overview!.databaseBytes!),
                  valueKey: const Key('data_db_size'),
                ),
                VerticalDivider(width: 1, thickness: 1, color: dividerColor),
                _DataCell(
                  label: '日报',
                  value: _count(overview?.reportCount, ' 篇'),
                  valueKey: const Key('data_report_count'),
                ),
                VerticalDivider(width: 1, thickness: 1, color: dividerColor),
                _DataCell(
                  label: '项目',
                  value: _count(overview?.projectCount, ' 个'),
                  valueKey: const Key('data_project_count'),
                ),
              ],
            ),
          ),
          Divider(height: 1, color: dividerColor),
          IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _DataCell(
                  label: '加班',
                  value: _count(overview?.workLogCount, ' 条'),
                  valueKey: const Key('data_work_log_count'),
                ),
                VerticalDivider(width: 1, thickness: 1, color: dividerColor),
                _DataCell(
                  label: '收入',
                  value: _count(overview?.incomeCount, ' 条'),
                  valueKey: const Key('data_income_count'),
                ),
                VerticalDivider(width: 1, thickness: 1, color: dividerColor),
                _DataCell(
                  label: '待办',
                  value: _count(overview?.todoCount, ' 条'),
                  valueKey: const Key('data_todo_count'),
                ),
              ],
            ),
          ),
          Divider(height: 1, color: dividerColor),
          _DataLinkRow(
            key: const Key('data_last_backup'),
            label: '最近备份',
            value: _time(overview?.lastBackupAt),
            valueKey: const Key('data_last_backup_value'),
            onTap: onOpenBackup,
          ),
          Divider(height: 1, indent: 14, endIndent: 14, color: dividerColor),
          _DataLinkRow(
            key: const Key('data_last_restore'),
            label: '上次恢复',
            value: _time(overview?.lastRestoreAt),
            valueKey: const Key('data_last_restore_value'),
            onTap: onOpenBackup,
          ),
        ],
      ),
    );
  }
}

class _DataCell extends StatelessWidget {
  const _DataCell({
    required this.label,
    required this.value,
    required this.valueKey,
  });

  final String label;
  final String value;
  final Key valueKey;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;

    return Expanded(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 9, 8, 9),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 12, color: scheme.onSurfaceVariant),
            ),
            const SizedBox(height: 3),
            Text(
              value,
              key: valueKey,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
            ),
          ],
        ),
      ),
    );
  }
}

class _DataLinkRow extends StatelessWidget {
  const _DataLinkRow({
    super.key,
    required this.label,
    required this.value,
    required this.valueKey,
    required this.onTap,
  });

  final String label;
  final String value;
  final Key valueKey;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;

    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
        child: Row(
          children: [
            Text(
              label,
              style: TextStyle(fontSize: 12, color: scheme.onSurfaceVariant),
            ),
            const Spacer(),
            Text(
              value,
              key: valueKey,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w500,
                color: scheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(width: 2),
            Icon(Icons.chevron_right, size: 16, color: scheme.onSurfaceVariant),
          ],
        ),
      ),
    );
  }
}

class _AccountRow extends StatelessWidget {
  const _AccountRow({
    super.key,
    required this.icon,
    required this.label,
    this.value,
    this.warning = false,
    this.warningLabel = '自动备份失败',
    this.dimmed = false,
    this.locked = false,
    this.onTap,
  });

  final IconData icon;
  final String label;
  final String? value;

  /// 自动备份失败或超过 7 天未成功时在行尾亮一个红点，提醒进备份页查看。
  final bool warning;
  final String warningLabel;

  /// 不可用时整行降低对比度。
  final bool dimmed;
  final bool locked;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;

    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 10, 8, 10),
        child: Row(
          children: [
            Container(
              width: 30,
              height: 30,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: dimmed
                    ? scheme.surfaceContainerHighest
                    : scheme.primaryContainer,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(
                icon,
                size: 16,
                color: dimmed ? scheme.onSurfaceVariant : scheme.primary,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w500,
                  color: dimmed ? scheme.onSurfaceVariant : scheme.onSurface,
                ),
              ),
            ),
            if (value != null)
              Text(
                value!,
                maxLines: 1,
                style: TextStyle(fontSize: 12, color: scheme.onSurfaceVariant),
              ),
            if (warning) ...[
              const SizedBox(width: 6),
              Semantics(
                label: warningLabel,
                child: Container(
                  key: const Key('backup_warning_dot'),
                  width: 7,
                  height: 7,
                  decoration: BoxDecoration(
                    color: scheme.error,
                    shape: BoxShape.circle,
                  ),
                ),
              ),
            ],
            const SizedBox(width: 2),
            Icon(
              locked ? Icons.lock_outline : Icons.chevron_right,
              size: 18,
              color: scheme.onSurfaceVariant,
            ),
          ],
        ),
      ),
    );
  }
}
