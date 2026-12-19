import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:package_info_plus/package_info_plus.dart';

import '../../core/widgets/app_toast.dart';
import 'update_controller.dart';
import 'update_service.dart';
import 'update_sheet.dart';

/// 设置里的「检查更新」行：显示当前版本，点击去 GitHub 查最新发行版。
/// 检查失败只提示，不影响任何本地功能。
class UpdateCheckRow extends ConsumerStatefulWidget {
  const UpdateCheckRow({super.key});

  @override
  ConsumerState<UpdateCheckRow> createState() => _UpdateCheckRowState();
}

class _UpdateCheckRowState extends ConsumerState<UpdateCheckRow> {
  bool _checking = false;
  String? _version;

  @override
  void initState() {
    super.initState();
    PackageInfo.fromPlatform()
        .then((info) {
          if (mounted) setState(() => _version = 'v${info.version}');
        })
        .catchError((_) {});
  }

  Future<void> _check() async {
    if (_checking) return;
    setState(() => _checking = true);
    try {
      PackageInfo info;
      try {
        info = await PackageInfo.fromPlatform();
      } catch (_) {
        _toast('检查更新失败，请稍后再试', tone: AppToastTone.error);
        return;
      }
      final update = await ref.read(updateApiProvider).fetchLatest();
      if (!mounted) return;
      if (update == null) {
        _toast('检查更新失败，请稍后再试', tone: AppToastTone.error);
        return;
      }
      if (!isNewerVersion(update.version, info.version)) {
        _toast('已是最新版本 v${info.version}', tone: AppToastTone.success);
        return;
      }
      await showUpdateSheet(
        context,
        update: update,
        currentVersion: info.version,
        packageName: info.packageName,
      );
    } finally {
      if (mounted) setState(() => _checking = false);
    }
  }

  void _toast(String text, {AppToastTone tone = AppToastTone.info}) {
    if (!mounted) return;
    showAppToast(context, text, tone: tone);
  }

  String? _stateLabel(UpdateState state) {
    return switch (state.phase) {
      UpdatePhase.preparing => '准备中…',
      UpdatePhase.downloading => '正在下载 ${(state.progress * 100).round()}%',
      UpdatePhase.verifying => '正在校验',
      UpdatePhase.ready => '可安装',
      UpdatePhase.awaitingPermission => '可安装',
      UpdatePhase.installing => '安装中…',
      _ => null,
    };
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final updateState = ref.watch(updateControllerProvider);
    final label = _checking
        ? '检查中…'
        : _stateLabel(updateState) ?? _version ?? '';

    return InkWell(
      key: const Key('check_update'),
      onTap: _checking ? null : _check,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 10, 8, 10),
        child: Row(
          children: [
            Container(
              width: 30,
              height: 30,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: scheme.primaryContainer,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(
                Icons.system_update_alt_rounded,
                size: 16,
                color: scheme.primary,
              ),
            ),
            const SizedBox(width: 12),
            const Expanded(
              child: Text(
                '检查更新',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 15, fontWeight: FontWeight.w500),
              ),
            ),
            if (label.isNotEmpty)
              Text(
                label,
                style: TextStyle(fontSize: 12, color: scheme.onSurfaceVariant),
              ),
            const SizedBox(width: 2),
            Icon(Icons.chevron_right, size: 18, color: scheme.onSurfaceVariant),
          ],
        ),
      ),
    );
  }
}
