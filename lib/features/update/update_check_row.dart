import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:package_info_plus/package_info_plus.dart';

import '../../core/widgets/app_toast.dart';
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
      );
    } finally {
      if (mounted) setState(() => _checking = false);
    }
  }

  void _toast(String text, {AppToastTone tone = AppToastTone.info}) {
    if (!mounted) return;
    showAppToast(context, text, tone: tone);
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final label = _checking ? '检查中…' : _version ?? '';

    return InkWell(
      key: const Key('check_update'),
      onTap: _checking ? null : _check,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 14, 10, 14),
        child: Row(
          children: [
            const Expanded(
              child: Text('检查更新', style: TextStyle(fontSize: 14.5)),
            ),
            if (label.isNotEmpty)
              Text(
                label,
                style: TextStyle(fontSize: 13, color: scheme.onSurfaceVariant),
              ),
            const SizedBox(width: 2),
            Icon(
              Icons.chevron_right,
              size: 18,
              color: scheme.onSurfaceVariant,
            ),
          ],
        ),
      ),
    );
  }
}
