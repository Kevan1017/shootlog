import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme.dart';
import '../../core/widgets/app_card.dart';
import '../../core/widgets/app_section_label.dart';
import '../ai/ai_settings_page.dart';
import '../auth/auth_controller.dart';
import '../auth/change_password_page.dart';
import '../auth/login_page.dart';
import '../backup/auto_backup_controller.dart';
import '../backup/backup_page.dart';
import '../update/update_check_row.dart';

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

    return Scaffold(
      appBar: AppBar(title: const Text('我的')),
      body: ListView(
        padding: const EdgeInsets.all(AppSpacing.lg),
        children: [
          _IdentityCard(
            authenticated: authenticated,
            identity: identity,
            status: status,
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
  });

  final bool authenticated;
  final String? identity;
  final ServerStatus status;

  String get _initial {
    final text = (identity ?? '').trim();
    if (text.isEmpty) return '?';
    return String.fromCharCode(text.runes.first).toUpperCase();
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

    return AppCard(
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
                MaterialPageRoute<void>(builder: (_) => const LoginPage()),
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
