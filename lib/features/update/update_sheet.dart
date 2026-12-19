import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/widgets/app_toast.dart';
import 'update_service.dart';

Future<void> showUpdateSheet(
  BuildContext context, {
  required AppUpdate update,
  required String currentVersion,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (_) => _UpdateSheet(update: update, currentVersion: currentVersion),
  );
}

class _UpdateSheet extends StatelessWidget {
  const _UpdateSheet({required this.update, required this.currentVersion});

  final AppUpdate update;
  final String currentVersion;

  Future<void> _download(BuildContext context) async {
    var opened = false;
    try {
      opened = await launchUrl(
        update.downloadUrl,
        mode: LaunchMode.externalApplication,
      );
    } catch (_) {
      opened = false;
    }
    if (!opened && context.mounted) {
      showAppToast(
        context,
        '无法打开浏览器，请访问 ${update.downloadUrl}',
        tone: AppToastTone.error,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final meta = [
      '当前 v$currentVersion',
      if (update.sizeLabel.isNotEmpty) update.sizeLabel,
    ].join(' · ');

    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              '发现新版本',
              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 6),
            Text(
              'v${update.version}  ·  $meta',
              style: TextStyle(fontSize: 13, color: scheme.onSurfaceVariant),
            ),
            if (update.notes.isNotEmpty) ...[
              const SizedBox(height: 14),
              Container(
                constraints: const BoxConstraints(maxHeight: 220),
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: scheme.surfaceContainerHighest,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: SingleChildScrollView(
                  child: Text(
                    update.notes,
                    style: const TextStyle(fontSize: 13.5, height: 1.5),
                  ),
                ),
              ),
            ],
            const SizedBox(height: 18),
            FilledButton(
              key: const Key('update_download'),
              onPressed: () => _download(context),
              style: FilledButton.styleFrom(minimumSize: const Size(0, 46)),
              child: const Text('前往下载'),
            ),
            TextButton(
              key: const Key('update_later'),
              onPressed: () => Navigator.of(context).pop(),
              child: const Text('稍后'),
            ),
          ],
        ),
      ),
    );
  }
}
