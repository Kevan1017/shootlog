import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/widgets/app_toast.dart';
import 'update_controller.dart';
import 'update_service.dart';

Future<void> showUpdateSheet(
  BuildContext context, {
  required AppUpdate update,
  required String currentVersion,
  String packageName = releasePackageName,
}) {
  final inAppInstall = packageName == releasePackageName;
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (_) => _UpdateSheet(
      update: update,
      currentVersion: currentVersion,
      packageName: packageName,
      inAppInstall: inAppInstall,
    ),
  );
}

class _UpdateSheet extends ConsumerStatefulWidget {
  const _UpdateSheet({
    required this.update,
    required this.currentVersion,
    required this.packageName,
    required this.inAppInstall,
  });

  final AppUpdate update;
  final String currentVersion;
  final String packageName;
  final bool inAppInstall;

  @override
  ConsumerState<_UpdateSheet> createState() => _UpdateSheetState();
}

class _UpdateSheetState extends ConsumerState<_UpdateSheet>
    with WidgetsBindingObserver {
  bool _waitingReturn = false;

  @override
  void initState() {
    super.initState();
    if (!widget.inAppInstall) return;
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      ref
          .read(updateControllerProvider.notifier)
          .prepare(
            update: widget.update,
            packageName: widget.packageName,
            currentVersion: widget.currentVersion,
          );
    });
  }

  @override
  void dispose() {
    if (widget.inAppInstall) {
      WidgetsBinding.instance.removeObserver(this);
    }
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed || !_waitingReturn) return;
    _waitingReturn = false;
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted) return;
      final controller = ref.read(updateControllerProvider.notifier);
      await controller.onAppResumed();
      if (!mounted) return;
      final current = ref.read(updateControllerProvider);
      if (current.phase == UpdatePhase.installing) {
        _waitingReturn = true;
      } else if (current.phase == UpdatePhase.awaitingPermission) {
        showAppToast(context, '尚未获得安装权限', tone: AppToastTone.error);
      }
    });
  }

  Future<void> _openBrowser() async {
    var opened = false;
    try {
      opened = await launchUrl(
        widget.update.downloadUrl,
        mode: LaunchMode.externalApplication,
      );
    } catch (_) {
      opened = false;
    }
    if (!opened && mounted) {
      showAppToast(
        context,
        '无法打开浏览器，请访问 ${widget.update.downloadUrl}',
        tone: AppToastTone.error,
      );
    }
  }

  Future<void> _install() async {
    _waitingReturn = true;
    final launched = await ref
        .read(updateControllerProvider.notifier)
        .install();
    if (!launched && mounted) _waitingReturn = false;
  }

  Future<void> _openPermissionSettings() async {
    _waitingReturn = true;
    final opened = await ref
        .read(updateControllerProvider.notifier)
        .openPermissionSettings();
    if (!opened) _waitingReturn = false;
  }

  String _formatMb(int bytes) {
    if (bytes <= 0) return '0 MB';
    return '${(bytes / 1024 / 1024).toStringAsFixed(1)} MB';
  }

  String _progressLabel(UpdateState state) {
    final total = state.totalBytes > 0
        ? state.totalBytes
        : widget.update.sizeBytes;
    final received = state.receivedBytes;
    if (total > 0) {
      final percent = (received * 100 ~/ total).clamp(0, 100);
      return '已下载 ${_formatMb(received)} / ${_formatMb(total)} · $percent%';
    }
    return '已下载 ${_formatMb(received)}';
  }

  List<Widget> _header() {
    final scheme = Theme.of(context).colorScheme;
    final meta = [
      '当前 v${widget.currentVersion}',
      if (widget.update.sizeLabel.isNotEmpty) widget.update.sizeLabel,
    ].join(' · ');
    return [
      const Text(
        '发现新版本',
        style: TextStyle(fontSize: 18, fontWeight: FontWeight.w600),
      ),
      const SizedBox(height: 6),
      Text(
        'v${widget.update.version}  ·  $meta',
        style: TextStyle(fontSize: 13, color: scheme.onSurfaceVariant),
      ),
      if (widget.update.notes.isNotEmpty) ...[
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
              widget.update.notes,
              style: const TextStyle(fontSize: 13.5, height: 1.5),
            ),
          ),
        ),
      ],
    ];
  }

  Widget _buttonRow(List<Widget> children) {
    return Wrap(
      alignment: WrapAlignment.center,
      spacing: 4,
      children: children,
    );
  }

  Widget _browserButton() {
    return TextButton(
      key: const Key('update_browser'),
      onPressed: _openBrowser,
      child: const Text('用浏览器下载'),
    );
  }

  Widget _laterButton() {
    return TextButton(
      key: const Key('update_later'),
      onPressed: () => Navigator.of(context).pop(),
      child: const Text('稍后'),
    );
  }

  Widget _buildLegacy() {
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            ..._header(),
            const SizedBox(height: 18),
            FilledButton(
              key: const Key('update_download'),
              onPressed: _openBrowser,
              style: FilledButton.styleFrom(minimumSize: const Size(0, 46)),
              child: const Text('前往下载'),
            ),
            _laterButton(),
          ],
        ),
      ),
    );
  }

  Widget? _status(UpdateState state, ColorScheme scheme) {
    switch (state.phase) {
      case UpdatePhase.preparing:
        return const Row(
          children: [
            SizedBox(
              width: 16,
              height: 16,
              child: CircularProgressIndicator(strokeWidth: 2),
            ),
            SizedBox(width: 10),
            Text('正在准备…', style: TextStyle(fontSize: 13)),
          ],
        );
      case UpdatePhase.idle:
        if (state.partialBytes <= 0) return null;
        return Text(
          '已下载 ${_formatMb(state.partialBytes)}，可继续下载',
          style: TextStyle(fontSize: 13, color: scheme.onSurfaceVariant),
        );
      case UpdatePhase.downloading:
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            LinearProgressIndicator(
              key: const Key('update_progress'),
              value: state.totalBytes > 0 ? state.progress : null,
              minHeight: 6,
              borderRadius: BorderRadius.circular(3),
            ),
            const SizedBox(height: 8),
            Text(
              _progressLabel(state),
              style: TextStyle(fontSize: 12.5, color: scheme.onSurfaceVariant),
            ),
          ],
        );
      case UpdatePhase.verifying:
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const LinearProgressIndicator(minHeight: 6),
            const SizedBox(height: 8),
            Text(
              '正在校验安装包…',
              style: TextStyle(fontSize: 12.5, color: scheme.onSurfaceVariant),
            ),
          ],
        );
      case UpdatePhase.ready:
        return Text(
          state.installIncomplete ? '安装未完成，可重新安装' : '下载完成，准备安装',
          style: TextStyle(fontSize: 13, color: scheme.onSurfaceVariant),
        );
      case UpdatePhase.awaitingPermission:
        return Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: scheme.surfaceContainerHighest,
            borderRadius: BorderRadius.circular(12),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                '请允许「拾光」安装未知应用',
                style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w500),
              ),
              const SizedBox(height: 4),
              Text(
                '在系统设置中打开「允许来自此应用的安装」，返回后会自动继续。',
                style: TextStyle(fontSize: 12, color: scheme.onSurfaceVariant),
              ),
            ],
          ),
        );
      case UpdatePhase.installing:
        return Text(
          '正在打开系统安装器…',
          style: TextStyle(fontSize: 13, color: scheme.onSurfaceVariant),
        );
      case UpdatePhase.failed:
        return Text(
          updateErrorText(state.errorCode),
          style: TextStyle(fontSize: 13, color: scheme.error),
        );
    }
  }

  List<Widget> _actions(UpdateState state) {
    final controller = ref.read(updateControllerProvider.notifier);
    switch (state.phase) {
      case UpdatePhase.preparing:
        return [
          _buttonRow([_laterButton()]),
        ];
      case UpdatePhase.idle:
        final resuming = state.partialBytes > 0;
        return [
          FilledButton(
            key: const Key('update_download'),
            onPressed: controller.startOrResume,
            style: FilledButton.styleFrom(minimumSize: const Size(0, 46)),
            child: Text(resuming ? '继续下载' : '立即更新'),
          ),
          _buttonRow([
            if (resuming)
              TextButton(
                key: const Key('update_redownload'),
                onPressed: controller.redownload,
                child: const Text('重新下载'),
              ),
            _browserButton(),
            _laterButton(),
          ]),
        ];
      case UpdatePhase.downloading:
        return [
          OutlinedButton(
            key: const Key('update_cancel'),
            onPressed: controller.cancelDownload,
            style: OutlinedButton.styleFrom(minimumSize: const Size(0, 46)),
            child: const Text('取消下载'),
          ),
        ];
      case UpdatePhase.verifying:
        return [
          _buttonRow([_laterButton()]),
        ];
      case UpdatePhase.ready:
        return [
          FilledButton(
            key: const Key('update_install'),
            onPressed: _install,
            style: FilledButton.styleFrom(minimumSize: const Size(0, 46)),
            child: Text(state.installIncomplete ? '重新安装' : '立即安装'),
          ),
          _buttonRow([_browserButton(), _laterButton()]),
        ];
      case UpdatePhase.awaitingPermission:
        return [
          FilledButton(
            key: const Key('update_permission_settings'),
            onPressed: _openPermissionSettings,
            style: FilledButton.styleFrom(minimumSize: const Size(0, 46)),
            child: const Text('去设置'),
          ),
          _buttonRow([_laterButton()]),
        ];
      case UpdatePhase.installing:
        return [
          _buttonRow([_laterButton()]),
        ];
      case UpdatePhase.failed:
        final hasApk = state.apk != null;
        return [
          FilledButton(
            key: Key(hasApk ? 'update_install' : 'update_download'),
            onPressed: hasApk ? _install : controller.startOrResume,
            style: FilledButton.styleFrom(minimumSize: const Size(0, 46)),
            child: Text(hasApk ? '重新安装' : '重试'),
          ),
          _buttonRow([_browserButton(), _laterButton()]),
        ];
    }
  }

  Widget _buildInApp(UpdateState state) {
    final scheme = Theme.of(context).colorScheme;
    final status = _status(state, scheme);
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            ..._header(),
            if (status != null) ...[
              const SizedBox(height: 14),
              status,
            ],
            const SizedBox(height: 18),
            ..._actions(state),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.inAppInstall) return _buildLegacy();
    final state = ref.watch(updateControllerProvider);
    return _buildInApp(state);
  }
}
