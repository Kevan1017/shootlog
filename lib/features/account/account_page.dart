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
import '../backup/backup_page.dart';
import '../backup/backup_providers.dart';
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
    final autoBackupWarning =
        autoBackup != null &&
        autoBackup.enabled &&
        autoBackup.lastFailure.isNotEmpty;
    final status = auth?.serverStatus ?? ServerStatus.unknown;
    final backupSummary = ref.watch(_backupSummaryProvider).value;

    return Scaffold(
      appBar: AppBar(title: const Text('我的')),
      body: ListView(
        padding: const EdgeInsets.all(AppSpacing.lg),
        children: [
          _IdentityCard(
            authenticated: authenticated,
            identity: identity,
            status: status,
            serverAddress: AppConfig.apiBaseUrl,
            latencyMs: auth?.latencyMs,
            lastVerifiedAt: auth?.lastVerifiedAt,
            backupSummary: backupSummary,
          ),
          if (authenticated && status == ServerStatus.unreachable)
            Padding(
              padding: const EdgeInsets.fromLTRB(4, 10, 4, 0),
              child: Text(
                '本地数据可正常使用，联网后可恢复。',
                style: TextStyle(
                  fontSize: 12,
                  color: scheme.onSurfaceVariant,
                ),
              ),
            ),
          if (authenticated) ...[
            const SizedBox(height: AppSpacing.xl),
            const AppSectionLabel('账号'),
            const SizedBox(height: AppSpacing.sm),
            AppCard(
              padding: EdgeInsets.zero,
              child: _AccountRow(
                key: const Key('change_password'),
                label: '修改密码',
                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => const ChangePasswordPage(),
                  ),
                ),
              ),
            ),
          ],
          const SizedBox(height: AppSpacing.xxl),
          const AppSectionLabel('设置'),
          const SizedBox(height: AppSpacing.sm),
          AppCard(
            padding: EdgeInsets.zero,
            child: Column(
              children: [
                _AccountRow(
                  key: const Key('backup_settings'),
                  label: '备份与恢复',
                  warning: autoBackupWarning,
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => const BackupPage(),
                    ),
                  ),
                ),
                const Divider(height: 1, indent: 16, endIndent: 16),
                _AccountRow(
                  key: const Key('ai_settings'),
                  label: 'AI 设置',
                  dimmed: !authenticated,
                  value: authenticated ? null : '登录后可用',
                  onTap: authenticated
                      ? () => Navigator.of(context).push(
                          MaterialPageRoute<void>(
                            builder: (_) => const AiSettingsPage(),
                          ),
                        )
                      : null,
                ),
                const Divider(height: 1, indent: 16, endIndent: 16),
                const UpdateCheckRow(),
              ],
            ),
          ),
          if (authenticated) ...[
            const SizedBox(height: AppSpacing.xxl),
            AppCard(
              padding: EdgeInsets.zero,
              child: InkWell(
                key: const Key('sign_out'),
                onTap: () =>
                    ref.read(authControllerProvider.notifier).signOut(),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 15),
                  child: Center(
                    child: Text(
                      '退出登录',
                      style: TextStyle(
                        fontSize: 14,
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _IdentityCard extends StatelessWidget {
  const _IdentityCard({
    required this.authenticated,
    required this.identity,
    required this.status,
    required this.serverAddress,
    required this.latencyMs,
    required this.lastVerifiedAt,
    required this.backupSummary,
  });

  final bool authenticated;
  final String? identity;
  final ServerStatus status;
  final String serverAddress;
  final int? latencyMs;
  final DateTime? lastVerifiedAt;
  final _BackupSummary? backupSummary;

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

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final statusLabel = switch (status) {
      ServerStatus.unknown => '正在校验…',
      ServerStatus.connected => '已连接',
      ServerStatus.unreachable => '未连接',
    };
    final statusColor = switch (status) {
      ServerStatus.unknown => scheme.onSurfaceVariant,
      ServerStatus.connected => todoDoneColor(Theme.of(context).brightness),
      ServerStatus.unreachable => scheme.error,
    };
    final showLatency =
        status == ServerStatus.connected && latencyMs != null;

    return AppCard(
      padding: EdgeInsets.zero,
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 14),
            child: Row(
              children: [
                Container(
                  width: 56,
                  height: 56,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: scheme.secondaryContainer,
                    shape: BoxShape.circle,
                  ),
                  child: authenticated
                      ? Text(
                          _initial,
                          style: TextStyle(
                            fontSize: 22,
                            fontWeight: FontWeight.w600,
                            color: scheme.onSecondaryContainer,
                          ),
                        )
                      : Icon(
                          Icons.person_outline,
                          size: 26,
                          color: scheme.onSecondaryContainer,
                        ),
                ),
                const SizedBox(width: 16),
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
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                      const SizedBox(height: 6),
                      if (authenticated)
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Container(
                              width: 7,
                              height: 7,
                              decoration: BoxDecoration(
                                color: statusColor,
                                shape: BoxShape.circle,
                              ),
                            ),
                            const SizedBox(width: 6),
                            Text(
                              statusLabel,
                              style: TextStyle(
                                fontSize: 12,
                                color: scheme.onSurfaceVariant,
                              ),
                            ),
                            if (showLatency) ...[
                              const SizedBox(width: 6),
                              Text(
                                '·',
                                style: TextStyle(
                                  fontSize: 12,
                                  color: scheme.outline,
                                ),
                              ),
                              const SizedBox(width: 6),
                              Text(
                                '$latencyMs ms',
                                key: const Key('account_latency'),
                                style: TextStyle(
                                  fontSize: 12,
                                  color: scheme.onSurfaceVariant,
                                ),
                              ),
                            ],
                          ],
                        )
                      else
                        Text(
                          '本地记录可正常使用',
                          style: TextStyle(
                            fontSize: 12,
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                    ],
                  ),
                ),
                if (!authenticated) ...[
                  const SizedBox(width: 8),
                  FilledButton.tonal(
                    key: const Key('login_entry'),
                    onPressed: () => Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => const LoginPage(),
                      ),
                    ),
                    style: FilledButton.styleFrom(
                      minimumSize: const Size(0, 36),
                      padding: const EdgeInsets.symmetric(horizontal: 14),
                    ),
                    child: const Text('登录'),
                  ),
                ],
              ],
            ),
          ),
          if (authenticated) ...[
            Divider(height: 1, color: scheme.outlineVariant),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 11),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '服务器',
                    style: TextStyle(
                      fontSize: 12,
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      serverAddress,
                      key: const Key('account_server'),
                      textAlign: TextAlign.right,
                      style: const TextStyle(fontSize: 12),
                    ),
                  ),
                ],
              ),
            ),
            Divider(height: 1, color: scheme.outlineVariant),
            IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Expanded(
                    child: _InfoCell(
                      label: '最近校验',
                      value: _verifiedText,
                      valueKey: const Key('account_verified'),
                    ),
                  ),
                  VerticalDivider(
                    width: 1,
                    thickness: 1,
                    color: scheme.outlineVariant,
                  ),
                  Expanded(
                    child: _InfoCell(
                      label: '云端备份',
                      value: _backupText,
                      valueKey: const Key('account_cloud_backups'),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _InfoCell extends StatelessWidget {
  const _InfoCell({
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

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 11),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: TextStyle(fontSize: 12, color: scheme.onSurfaceVariant),
          ),
          const SizedBox(height: 2),
          Text(value, key: valueKey, style: const TextStyle(fontSize: 13)),
        ],
      ),
    );
  }
}

class _AccountRow extends StatelessWidget {
  const _AccountRow({
    super.key,
    required this.label,
    this.value,
    this.warning = false,
    this.dimmed = false,
    this.onTap,
  });

  final String label;
  final String? value;

  /// 自动备份失败时在行尾亮一个红点，提醒进备份页查看。
  final bool warning;

  /// 不可用时整行降低对比度。
  final bool dimmed;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;

    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: EdgeInsets.fromLTRB(16, 14, onTap == null ? 16 : 10, 14),
        child: Row(
          children: [
            Expanded(
              child: Text(
                label,
                style: TextStyle(
                  fontSize: 14.5,
                  color: dimmed ? scheme.onSurfaceVariant : null,
                ),
              ),
            ),
            if (value != null)
              Text(
                value!,
                style: TextStyle(fontSize: 13, color: scheme.onSurfaceVariant),
              ),
            if (warning) ...[
              const SizedBox(width: 6),
              Semantics(
                label: '自动备份失败',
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
            if (onTap != null) ...[
              const SizedBox(width: 2),
              Icon(
                Icons.chevron_right,
                size: 18,
                color: scheme.onSurfaceVariant,
              ),
            ],
          ],
        ),
      ),
    );
  }
}
