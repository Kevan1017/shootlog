import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../../core/format.dart';
import '../../core/widgets/app_card.dart';
import '../../core/widgets/app_confirm_sheet.dart';
import '../../core/widgets/app_empty_state.dart';
import '../../core/widgets/app_form_sheet.dart';
import '../../core/widgets/app_loading.dart';
import '../../core/widgets/app_menu_sheet.dart';
import '../../core/widgets/app_section_label.dart';
import '../../core/widgets/app_toast.dart';
import '../../core/widgets/sheet_handle.dart';
import '../auth/auth_controller.dart';
import '../auth/login_page.dart';
import 'auto_backup_controller.dart';
import 'auto_backup_runner.dart';
import 'auto_backup_settings.dart';
import 'backup_api.dart';
import 'backup_providers.dart';
import 'backup_retention.dart';
import 'local_files.dart';
import 'restore_service.dart';
import 'webdav_api.dart';
import 'webdav_config.dart';

class BackupPage extends ConsumerStatefulWidget {
  const BackupPage({super.key});

  @override
  ConsumerState<BackupPage> createState() => _BackupPageState();
}

class _BackupPageState extends ConsumerState<BackupPage> {
  bool _busy = false;
  bool _needLogin = false;

  WebDavConfig? _webdav;
  bool _davBusy = false;
  bool _localBusy = false;
  bool _restoring = false;

  bool get _loggedIn =>
      ref.read(authControllerProvider).value?.authenticated ?? false;

  @override
  void initState() {
    super.initState();
    _loadWebDav();
  }

  Future<void> _login() async {
    await Navigator.of(context)
        .push(MaterialPageRoute<void>(builder: (_) => const LoginPage()));
    if (mounted) setState(() => _needLogin = false);
  }

  Future<void> _backupNow() async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final runner = ref.read(autoBackupRunnerProvider);
      await runner.runExclusive(() async {
        final service = ref.read(backupServiceProvider);
        final bytes = await service.createArchive();
        await ref
            .read(backupApiProvider)
            .upload(bytes: bytes, filename: service.archiveName());
      });
      try {
        await pruneManualBackups(ref.read(backupApiProvider));
      } catch (_) {
        // 清理失败不影响本次备份结果，下次上传再清。
      }
      _toast('备份完成', tone: AppToastTone.success);
    } on BackupApiException catch (e) {
      if (e.unauthorized) {
        if (mounted) setState(() => _needLogin = true);
      } else {
        _toast(e.message, tone: AppToastTone.error);
      }
    } catch (_) {
      _toast('备份失败，请稍后重试', tone: AppToastTone.error);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _saveToLocal() async {
    if (_localBusy) return;
    setState(() => _localBusy = true);
    final access = ref.read(localFileAccessProvider);
    try {
      final service = ref.read(backupServiceProvider);
      final bytes = await service.createArchive();
      final saved = await access.save(
        filename: service.archiveName(),
        bytes: bytes,
      );
      if (saved) _toast('已保存到「拾光」', tone: AppToastTone.success);
    } on StoragePermissionRequired {
      if (!mounted) return;
      setState(() => _localBusy = false);
      await _promptStoragePermission();
    } catch (_) {
      _toast('保存失败，请稍后重试', tone: AppToastTone.error);
    } finally {
      if (mounted) setState(() => _localBusy = false);
    }
  }

  Future<void> _promptStoragePermission() async {
    final go = await showAppConfirmSheet(
      context,
      title: '需要文件权限',
      message: '备份会保存到内部存储的「拾光」文件夹，需要先开启「所有文件访问权限」。',
      confirmLabel: '去开启',
      confirmKey: const Key('open_storage_settings'),
      icon: Icons.folder_outlined,
    );
    if (go) await ref.read(localFileAccessProvider).openStorageSettings();
  }

  Future<void> _toggleAutoBackup(bool enabled) async {
    final controller = ref.read(autoBackupSettingsProvider.notifier);
    await controller.setEnabled(enabled);
    // 开启后立刻尝试一次；失败只写状态，界面靠状态行反馈。
    if (enabled) unawaited(controller.runIfNeeded(loggedIn: _loggedIn));
  }

  Future<void> _toggleServerBackup(bool enabled) async {
    await ref
        .read(autoBackupSettingsProvider.notifier)
        .setServerEnabled(enabled);
  }

  String _autoBackupHint(
    AutoBackupSettings settings, {
    required bool hasServer,
    required bool hasCloud,
  }) {
    if (!hasServer && !hasCloud) {
      return '开启云端备份或配置云盘后自动上传';
    }
    final target = hasServer && hasCloud
        ? '服务器和云盘'
        : hasServer
        ? '服务器'
        : '云盘';
    if (!settings.enabled) return '开启后数据有变化时自动上传到$target';
    if (settings.lastFailure.isNotEmpty) {
      return '上次自动备份失败：${settings.lastFailure}';
    }
    final lastSuccessAt = settings.lastSuccessAt;
    if (lastSuccessAt != null) {
      return '上次自动备份：${formatDateTimeMinute(lastSuccessAt)} · '
          '最多保留 ${AutoBackupRunner.keepAutoBackups} 份';
    }
    return '数据有变化时自动上传到$target，最多保留 '
        '${AutoBackupRunner.keepAutoBackups} 份';
  }

  Future<void> _loadWebDav() async {
    final config = await ref.read(webDavConfigStoreProvider).read();
    if (!mounted) return;
    setState(() => _webdav = config);
  }

  Future<void> _configureWebDav() async {
    final config = await showModalBottomSheet<WebDavConfig>(
      context: context,
      isScrollControlled: true,
      builder: (_) => _WebDavConfigSheet(initial: _webdav),
    );
    if (config == null || !mounted) return;

    await ref.read(webDavConfigStoreProvider).write(config);
    if (!mounted) return;
    setState(() => _webdav = config.normalized());
  }

  Future<void> _manageWebDav() async {
    final config = _webdav;
    if (config == null) return;
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (_) => _WebDavManageSheet(config: config),
    );
  }

  Future<void> _manageServer() async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (_) => const _ServerManageSheet(),
    );
  }

  Future<void> _manageLocal() async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (_) => const _LocalManageSheet(),
    );
  }

  Future<void> _toggleWebDav(bool enabled) async {
    final config = _webdav;
    if (config == null) return;
    final next = config.withEnabled(enabled);
    await ref.read(webDavConfigStoreProvider).write(next);
    if (!mounted) return;
    setState(() => _webdav = next);
  }

  Future<void> _backupToWebDav() async {
    final config = _webdav;
    if (config == null || !config.enabled || _davBusy) return;

    setState(() => _davBusy = true);
    try {
      final service = ref.read(backupServiceProvider);
      final bytes = await service.createArchive();
      final api = ref.read(webDavApiProvider)(config);
      await api.ensureFolder();
      await api.upload(bytes: bytes, filename: service.archiveName());
      try {
        await pruneWebDavBackups(api);
      } catch (_) {
        // 清理失败不影响本次上传结果，下次上传再清。
      }
      _toast('已上传到云盘', tone: AppToastTone.success);
    } on WebDavException catch (e) {
      _toast(e.message, tone: AppToastTone.error);
    } catch (_) {
      _toast('上传失败，请稍后重试', tone: AppToastTone.error);
    } finally {
      if (mounted) setState(() => _davBusy = false);
    }
  }

  Future<void> _startRestore({
    required String filename,
    required Future<List<int>> Function() load,
    String? expectedSha256,
  }) async {
    if (_restoring) return;
    if (!await _confirmRestore(filename) || !mounted) return;

    setState(() => _restoring = true);
    try {
      // 恢复是覆盖式操作，先给当前数据留一份到「拾光」；留底失败就取消恢复。
      try {
        final runner = ref.read(autoBackupRunnerProvider);
        await runner.runExclusive(() async {
          final backup = ref.read(backupServiceProvider);
          final current = await backup.createArchive();
          await ref.read(localFileAccessProvider).save(
            filename: backup.archiveName(prefix: 'pre-restore-'),
            bytes: current,
          );
        });
      } on StoragePermissionRequired {
        if (!mounted) return;
        setState(() => _restoring = false);
        await _promptStoragePermission();
        return;
      } catch (_) {
        _toast('当前数据备份失败，已取消恢复', tone: AppToastTone.error);
        return;
      }

      final bytes = await load();
      final service = ref.read(restoreServiceProvider);
      final preview = await service.inspect(
        bytes,
        expectedSha256: expectedSha256,
      );
      await service.apply(preview);
      if (!mounted) return;
      await _showRestoreDone();
    } on BackupApiException catch (e) {
      if (!mounted) return;
      if (e.unauthorized) {
        setState(() => _needLogin = true);
      } else {
        _toast(e.message, tone: AppToastTone.error);
      }
    } on WebDavException catch (e) {
      _toast(e.message, tone: AppToastTone.error);
    } on RestoreException catch (e) {
      _toast(e.message, tone: AppToastTone.error);
    } catch (_) {
      _toast('恢复失败，请稍后重试', tone: AppToastTone.error);
    } finally {
      if (mounted) setState(() => _restoring = false);
    }
  }

  Future<bool> _confirmRestore(String filename) {
    return showAppConfirmSheet(
      context,
      title: '恢复备份',
      message: '将用「$filename」覆盖当前全部数据，且无法撤销。恢复前会先把当前数据存一份到「拾光」。'
          '附件不在备份中，恢复后不会显示。',
      confirmLabel: '恢复',
      destructive: true,
      icon: Icons.restore,
      confirmKey: const Key('confirm_restore'),
    );
  }

  Future<void> _showRestoreDone() async {
    await showModalBottomSheet<void>(
      context: context,
      isDismissible: false,
      enableDrag: false,
      builder: (sheetContext) => PopScope(
        canPop: false,
        child: SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 10, 20, 16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const SheetHandle(),
                const SizedBox(height: 20),
                Row(
                  children: [
                    Container(
                      width: 40,
                      height: 40,
                      decoration: BoxDecoration(
                        color: Theme.of(sheetContext)
                            .colorScheme
                            .secondaryContainer,
                        shape: BoxShape.circle,
                      ),
                      child: Icon(
                        Icons.check_rounded,
                        size: 20,
                        color: Theme.of(sheetContext).colorScheme.secondary,
                      ),
                    ),
                    const SizedBox(width: 12),
                    const Expanded(
                      child: Text(
                        '恢复完成',
                        style: TextStyle(
                          fontSize: 19,
                          fontWeight: FontWeight.w500,
                          letterSpacing: -0.2,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Text(
                  '请重新打开 App，使用恢复后的数据。',
                  style: TextStyle(
                    fontSize: 13,
                    height: 1.6,
                    color: Theme.of(sheetContext).colorScheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 20),
                FilledButton(
                  key: const Key('restore_close_app'),
                  onPressed: () {
                    Navigator.of(sheetContext).pop();
                    SystemNavigator.pop();
                  },
                  child: const Text('关闭 App'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _openRestore() async {
    final serverEnabled =
        ref.read(autoBackupSettingsProvider).value?.serverEnabled ?? true;
    final choice = await showModalBottomSheet<_RestoreChoice>(
      context: context,
      isScrollControlled: true,
      builder: (_) => _RestorePickerSheet(
        loggedIn: _loggedIn,
        serverDisabled: !serverEnabled,
        webdav: _loggedIn && _webdav?.enabled == true ? _webdav : null,
        cloudConfigured: _webdav != null,
      ),
    );
    if (choice == null || !mounted) return;
    await _startRestore(
      filename: choice.filename,
      load: choice.load,
      expectedSha256: choice.expectedSha256,
    );
  }

  void _toast(String message, {AppToastTone tone = AppToastTone.info}) {
    if (!mounted) return;
    showAppToast(context, message, tone: tone);
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final loggedIn =
        ref.watch(authControllerProvider).value?.authenticated ?? false;
    final showLogin = !loggedIn || _needLogin;
    final autoSettings =
        ref.watch(autoBackupSettingsProvider).value ?? AutoBackupSettings.empty;

    return Scaffold(
      appBar: AppBar(title: const Text('备份')),
      body: SafeArea(
        child: Stack(
          children: [
            ListView(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 96),
              children: [
                  AppCard(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            const Expanded(
                              child: Text(
                                '本地备份',
                                style: TextStyle(
                                  fontSize: 15,
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                            ),
                            TextButton(
                              key: const Key('local_manage'),
                              onPressed: _manageLocal,
                              child: const Text('管理'),
                            ),
                          ],
                        ),
                        const SizedBox(height: 2),
                        Text(
                          '保存 zip 到手机「拾光」文件夹，导出到电脑或换机时使用，不需要登录；'
                          '手动备份最多保留 ${SystemLocalFileAccess.keepManualLocal} 份。',
                          style: TextStyle(
                            fontSize: 12,
                            height: 1.6,
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                        const SizedBox(height: 14),
                        SizedBox(
                          width: double.infinity,
                          child: FilledButton.tonalIcon(
                            key: const Key('local_backup_now'),
                            onPressed: _localBusy ? null : _saveToLocal,
                            icon: _localBusy
                                ? const AppSpinner(size: 16)
                                : const Icon(Icons.save_alt, size: 18),
                            label: Text(_localBusy ? '正在打包' : '保存到手机'),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),
                  if (showLogin)
                    AppCard(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            '需要登录',
                            style: TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            '备份保存在服务器上，登录后才能上传和恢复服务器备份。',
                            style: TextStyle(
                              fontSize: 12,
                              height: 1.6,
                              color: scheme.onSurfaceVariant,
                            ),
                          ),
                          const SizedBox(height: 14),
                          SizedBox(
                            width: double.infinity,
                            child: FilledButton.icon(
                              key: const Key('backup_login'),
                              onPressed: _login,
                              icon: const Icon(Icons.login, size: 18),
                              label: const Text('登录'),
                            ),
                          ),
                        ],
                      ),
                    )
                  else
                    AppCard(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              const Expanded(
                                child: Text(
                                  '云端备份',
                                  style: TextStyle(
                                    fontSize: 15,
                                    fontWeight: FontWeight.w500,
                                  ),
                                ),
                              ),
                              TextButton(
                                key: const Key('server_manage'),
                                onPressed: _manageServer,
                                child: const Text('管理'),
                              ),
                              _AutoBackupToggle(
                                key: const Key('server_backup_toggle'),
                                value: autoSettings.serverEnabled,
                                onChanged: _toggleServerBackup,
                              ),
                            ],
                          ),
                          const SizedBox(height: 6),
                          Text(
                            autoSettings.serverEnabled
                                ? '把本地数据库打包上传到服务器，保留最近 $keepManualBackups 份，换手机时可以恢复。'
                                : '已关闭，开启右侧开关后才会上传，自动备份也不再以服务器为目标。',
                            style: TextStyle(
                              fontSize: 12,
                              height: 1.6,
                              color: scheme.onSurfaceVariant,
                            ),
                          ),
                          if (autoSettings.serverEnabled) ...[
                            const SizedBox(height: 14),
                            SizedBox(
                              width: double.infinity,
                              child: FilledButton.icon(
                                key: const Key('backup_now'),
                                onPressed: _busy ? null : _backupNow,
                                icon: _busy
                                    ? const AppSpinner(
                                        size: 16,
                                        color: Colors.white,
                                      )
                                    : const Icon(
                                        Icons.cloud_upload_outlined,
                                        size: 18,
                                      ),
                                label: Text(_busy ? '正在备份' : '立即备份'),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  if (!showLogin) ...[
                    const SizedBox(height: 12),
                    AppCard(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              const Expanded(
                                child: Text(
                                  '云盘备份',
                                  style: TextStyle(
                                    fontSize: 15,
                                    fontWeight: FontWeight.w500,
                                  ),
                                ),
                              ),
                              if (_webdav != null && _webdav!.enabled) ...[
                                TextButton(
                                  key: const Key('webdav_manage'),
                                  onPressed: _davBusy ? null : _manageWebDav,
                                  child: const Text('管理'),
                                ),
                              ],
                              if (_webdav != null) ...[
                                TextButton(
                                  key: const Key('webdav_configure'),
                                  onPressed: _configureWebDav,
                                  child: const Text('配置'),
                                ),
                              ],
                              const SizedBox(width: 4),
                              _AutoBackupToggle(
                                key: const Key('webdav_toggle'),
                                value: _webdav?.enabled ?? false,
                                onChanged: _webdav == null
                                    ? null
                                    : _toggleWebDav,
                              ),
                            ],
                          ),
                          const SizedBox(height: 2),
                          Text(
                            _webdav == null
                                ? '支持坚果云等 WebDAV 云盘，备份内容相同；手动备份与自动备份各保留最近 5 份。'
                                : _webdav!.enabled
                                    ? '${_webdav!.username} · ${_webdav!.host}'
                                    : '${_webdav!.username} · ${_webdav!.host} · 已关闭',
                            style: TextStyle(
                              fontSize: 12,
                              height: 1.6,
                              color: scheme.onSurfaceVariant,
                            ),
                          ),
                          if (_webdav == null || _webdav!.enabled) ...[
                            const SizedBox(height: 14),
                            SizedBox(
                              width: double.infinity,
                              child: _webdav == null
                                  ? FilledButton.tonalIcon(
                                      key: const Key('webdav_configure'),
                                      onPressed: _configureWebDav,
                                      icon: const Icon(
                                        Icons.settings_outlined,
                                        size: 18,
                                      ),
                                      label: const Text('配置云盘'),
                                    )
                                  : FilledButton.icon(
                                      key: const Key('webdav_backup_now'),
                                      onPressed: _davBusy
                                          ? null
                                          : _backupToWebDav,
                                      icon: _davBusy
                                          ? const AppSpinner(
                                              size: 16,
                                              color: Colors.white,
                                            )
                                          : const Icon(
                                              Icons.cloud_sync_outlined,
                                              size: 18,
                                            ),
                                      label: Text(
                                        _davBusy ? '正在上传' : '上传到云盘',
                                      ),
                                    ),
                            ),
                          ],
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),
                    AppCard(
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Text(
                                  '自动备份',
                                  style: TextStyle(
                                    fontSize: 15,
                                    fontWeight: FontWeight.w500,
                                  ),
                                ),
                                const SizedBox(height: 6),
                                Text(
                                  _autoBackupHint(
                                    autoSettings,
                                    hasServer: autoSettings.serverEnabled,
                                    hasCloud: _webdav?.enabled == true,
                                  ),
                                  style: TextStyle(
                                    fontSize: 12,
                                    height: 1.6,
                                    color: scheme.onSurfaceVariant,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 12),
                          _AutoBackupToggle(
                            key: const Key('auto_backup_toggle'),
                            value: autoSettings.enabled,
                            onChanged:
                                autoSettings.serverEnabled ||
                                    _webdav?.enabled == true
                                ? _toggleAutoBackup
                                : null,
                          ),
                        ],
                      ),
                    ),
                  ],
                  const SizedBox(height: 20),
                  SizedBox(
                    width: double.infinity,
                    child: OutlinedButton.icon(
                      key: const Key('restore_entry'),
                      onPressed: _restoring ? null : _openRestore,
                      icon: const Icon(Icons.restore, size: 18),
                      label: const Text('恢复备份'),
                    ),
                  ),
                ],
              ),
            if (_restoring) const AppBlockingOverlay(message: '正在恢复'),
          ],
        ),
      ),
    );
  }
}

class _RestoreChoice {
  const _RestoreChoice({
    required this.filename,
    required this.load,
    this.expectedSha256,
  });

  final String filename;
  final Future<List<int>> Function() load;
  final String? expectedSha256;
}

class _RestorePickerSheet extends ConsumerStatefulWidget {
  const _RestorePickerSheet({
    required this.loggedIn,
    this.serverDisabled = false,
    this.webdav,
    this.cloudConfigured = false,
  });

  final bool loggedIn;
  final bool serverDisabled;
  final WebDavConfig? webdav;
  final bool cloudConfigured;

  @override
  ConsumerState<_RestorePickerSheet> createState() =>
      _RestorePickerSheetState();
}

class _RestorePickerSheetState extends ConsumerState<_RestorePickerSheet> {
  List<BackupItem> _serverItems = const [];
  bool _serverLoading = false;
  String? _serverError;

  List<WebDavItem> _davItems = const [];
  bool _davLoading = false;
  String? _davError;

  bool _pickingLocal = false;
  String? _localError;

  @override
  void initState() {
    super.initState();
    if (widget.loggedIn && !widget.serverDisabled) _loadServer();
    if (widget.webdav != null) _loadDav();
  }

  Future<void> _loadServer() async {
    setState(() {
      _serverLoading = true;
      _serverError = null;
    });
    try {
      final items = await ref.read(backupApiProvider).list();
      if (!mounted) return;
      setState(() => _serverItems = items);
    } on BackupApiException catch (e) {
      if (!mounted) return;
      setState(() => _serverError = e.message);
    } catch (_) {
      if (mounted) setState(() => _serverError = '加载失败，请稍后重试');
    } finally {
      if (mounted) setState(() => _serverLoading = false);
    }
  }

  Future<void> _loadDav() async {
    final config = widget.webdav;
    if (config == null) return;

    setState(() {
      _davLoading = true;
      _davError = null;
    });
    try {
      final items = await ref.read(webDavApiProvider)(config).list();
      if (!mounted) return;
      setState(() => _davItems = items);
    } on WebDavException catch (e) {
      if (!mounted) return;
      setState(() => _davError = e.message);
    } catch (_) {
      if (mounted) setState(() => _davError = '云盘备份加载失败，请稍后重试');
    } finally {
      if (mounted) setState(() => _davLoading = false);
    }
  }

  void _pick(_RestoreChoice choice) => Navigator.of(context).pop(choice);

  Future<void> _pickLocal() async {
    if (_pickingLocal) return;
    setState(() {
      _pickingLocal = true;
      _localError = null;
    });
    try {
      final picked = await ref.read(localFileAccessProvider).pickZip();
      if (!mounted) return;
      if (picked == null) {
        setState(() => _pickingLocal = false);
        return;
      }
      _pick(
        _RestoreChoice(
          filename: picked.name,
          load: () async => picked.bytes,
        ),
      );
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _pickingLocal = false;
        _localError = '无法读取所选文件';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    // 选中后弹层会先关闭，回调里不能再碰 ref / widget。
    final api = ref.read(backupApiProvider);
    final webdav = widget.webdav;
    final webdavApi = ref.read(webDavApiProvider);

    return SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * 0.7,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Padding(
              padding: EdgeInsets.fromLTRB(20, 10, 20, 0),
              child: SheetHandle(),
            ),
            const Padding(
              padding: EdgeInsets.fromLTRB(20, 18, 20, 0),
              child: Text(
                '恢复备份',
                style: TextStyle(fontSize: 19, fontWeight: FontWeight.w500),
              ),
            ),
            const SizedBox(height: 4),
            Flexible(
              child: ListView(
                shrinkWrap: true,
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 20),
                children: [
                  _sectionLabel('本地文件'),
                  const SizedBox(height: 8),
                  _restoreList([
                    _RestoreRow(
                      key: const Key('restore_local_pick'),
                      title: '选择 zip 文件',
                      meta: _pickingLocal
                          ? '正在读取…'
                          : '从手机文件管理器中选择备份',
                      onTap: _pickLocal,
                    ),
                  ]),
                  if (_localError != null) ...[
                    const SizedBox(height: 6),
                    Text(
                      _localError!,
                      style: TextStyle(fontSize: 13, color: scheme.error),
                    ),
                  ],
                  const SizedBox(height: 20),
                  _sectionLabel('服务器备份'),
                  const SizedBox(height: 8),
                  if (!widget.loggedIn)
                    _hint('登录后可恢复服务器备份', scheme)
                  else if (widget.serverDisabled)
                    _hint('云端备份已关闭', scheme)
                  else if (_serverLoading)
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: 16),
                      child: Center(child: AppSpinner(size: 22)),
                    )
                  else if (_serverError != null)
                    _errorBlock(_serverError!, _loadServer, scheme)
                  else if (_serverItems.isEmpty)
                    _hint('没有服务器备份', scheme)
                  else
                    _restoreList([
                      for (final item in _serverItems)
                        _RestoreRow(
                          key: Key('restore_server_${item.id}'),
                          title: item.filename,
                          meta: [
                            formatBackupSize(item.size),
                            formatDateTimeMinute(item.createdAt),
                            if (item.auto) '自动备份',
                          ].join(' · '),
                          onTap: () => _pick(
                            _RestoreChoice(
                              filename: item.filename,
                              load: () => api.download(item.id),
                              expectedSha256: item.sha256,
                            ),
                          ),
                        ),
                    ]),
                  const SizedBox(height: 20),
                  _sectionLabel('云盘备份'),
                  const SizedBox(height: 8),
                  if (webdav == null)
                    _hint(
                      !widget.loggedIn
                          ? '登录后可恢复云盘备份'
                          : widget.cloudConfigured
                          ? '云盘备份已关闭'
                          : '未配置云盘',
                      scheme,
                    )
                  else if (_davLoading)
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: 16),
                      child: Center(child: AppSpinner(size: 22)),
                    )
                  else if (_davError != null)
                    _errorBlock(_davError!, _loadDav, scheme)
                  else if (_davItems.isEmpty)
                    _hint('没有云盘备份', scheme)
                  else
                    _restoreList([
                      for (final item in _davItems)
                        _RestoreRow(
                          key: ValueKey('restore_webdav_${item.url}'),
                          title: item.name,
                          meta: [
                            formatBackupSize(item.size),
                            if (item.modified != null)
                              formatDateTimeMinute(item.modified!),
                            if (item.auto) '自动备份',
                          ].join(' · '),
                          onTap: () => _pick(
                            _RestoreChoice(
                              filename: item.name,
                              load: () => webdavApi(webdav).download(item),
                            ),
                          ),
                        ),
                    ]),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _sectionLabel(String text) => AppSectionLabel(text);

  Widget _hint(String text, ColorScheme scheme) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 8),
    child: Text(
      text,
      style: TextStyle(fontSize: 13, color: scheme.onSurfaceVariant),
    ),
  );

  Widget _errorBlock(String message, VoidCallback onRetry, ColorScheme scheme) =>
      Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(message, style: TextStyle(fontSize: 13, color: scheme.error)),
          TextButton(onPressed: onRetry, child: const Text('重试')),
        ],
      );

  Widget _restoreList(List<Widget> rows) => AppCard(
    padding: EdgeInsets.zero,
    child: Column(
      children: [
        for (var index = 0; index < rows.length; index++) ...[
          if (index > 0) const Divider(indent: 16, endIndent: 16),
          rows[index],
        ],
      ],
    ),
  );
}

class _RestoreRow extends StatelessWidget {
  const _RestoreRow({
    super.key,
    required this.title,
    required this.meta,
    required this.onTap,
  });

  final String title;
  final String meta;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;

    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: const TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    meta,
                    style: TextStyle(
                      fontSize: 12,
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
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

class _WebDavRow extends StatelessWidget {
  const _WebDavRow({
    required this.item,
    required this.onDownload,
    required this.onDelete,
  });

  final WebDavItem item;
  final VoidCallback onDownload;
  final VoidCallback onDelete;

  Future<void> _openMenu(BuildContext context) async {
    final action = await showAppMenuSheet<String>(
      context,
      title: item.name,
      items: [
        AppMenuItem(
          value: 'download',
          label: '下载',
          icon: Icons.download_outlined,
          key: ValueKey('webdav_download_${item.url}'),
        ),
        AppMenuItem(
          value: 'delete',
          label: '删除',
          icon: Icons.delete_outline,
          destructive: true,
          key: ValueKey('webdav_delete_${item.url}'),
        ),
      ],
    );
    switch (action) {
      case 'download':
        onDownload();
      case 'delete':
        onDelete();
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final modified = item.modified;
    final meta = [
      formatBackupSize(item.size),
      if (modified != null) formatDateTimeMinute(modified),
      if (item.auto) '自动备份',
    ].join(' · ');

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 8, 8),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  item.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w500,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  meta,
                  style: TextStyle(
                    fontSize: 12,
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
          IconButton(
            key: ValueKey('webdav_menu_${item.url}'),
            tooltip: '更多',
            visualDensity: VisualDensity.compact,
            icon: const Icon(Icons.more_vert, size: 20),
            onPressed: () => _openMenu(context),
          ),
        ],
      ),
    );
  }
}

class _LocalRow extends StatelessWidget {
  const _LocalRow({required this.item, required this.onDelete});

  final LocalBackupFile item;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final meta = [
      formatBackupSize(item.size),
      if (item.modified != null) formatDateTimeMinute(item.modified!),
    ].join(' · ');

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 8, 8),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  item.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w500,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  meta,
                  style: TextStyle(
                    fontSize: 12,
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
          IconButton(
            key: ValueKey('local_delete_${item.name}'),
            tooltip: '删除',
            visualDensity: VisualDensity.compact,
            icon: const Icon(Icons.delete_outline, size: 20),
            onPressed: onDelete,
          ),
        ],
      ),
    );
  }
}

class _LocalManageSheet extends ConsumerStatefulWidget {
  const _LocalManageSheet();

  @override
  ConsumerState<_LocalManageSheet> createState() => _LocalManageSheetState();
}

class _LocalManageSheetState extends ConsumerState<_LocalManageSheet> {
  late final LocalFileAccess _access;

  List<LocalBackupFile> _items = const [];
  bool _loading = true;
  bool _busy = false;
  bool _needPermission = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _access = ref.read(localFileAccessProvider);
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _needPermission = false;
      _error = null;
    });
    try {
      final items = await _access.listBackups();
      if (!mounted) return;
      setState(() => _items = items);
    } on StoragePermissionRequired {
      if (!mounted) return;
      setState(() => _needPermission = true);
    } catch (_) {
      if (mounted) setState(() => _error = '本地备份加载失败，请稍后重试');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _delete(LocalBackupFile item) async {
    if (_busy) return;
    final confirmed = await showAppConfirmSheet(
      context,
      title: '删除备份',
      message: '删除「${item.name}」后不可恢复。',
      confirmLabel: '删除',
      destructive: true,
      icon: Icons.delete_outline,
      confirmKey: const Key('confirm_delete_local'),
    );
    if (!confirmed || !mounted) return;

    setState(() => _busy = true);
    try {
      await _access.deleteBackup(item.name);
      _toast('已删除', tone: AppToastTone.success);
      await _load();
    } on StoragePermissionRequired {
      if (mounted) setState(() => _needPermission = true);
    } catch (_) {
      _toast('删除失败，请稍后重试', tone: AppToastTone.error);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _openSettings() async {
    await _access.openStorageSettings();
  }

  void _toast(String message, {AppToastTone tone = AppToastTone.info}) {
    if (!mounted) return;
    showAppToast(context, message, tone: tone);
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;

    return SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * 0.7,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Padding(
              padding: EdgeInsets.fromLTRB(20, 10, 20, 0),
              child: SheetHandle(),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 18, 8, 0),
              child: Row(
                children: [
                  const Expanded(
                    child: Text(
                      '本地备份管理',
                      style: TextStyle(
                        fontSize: 19,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: '刷新',
                    visualDensity: VisualDensity.compact,
                    onPressed: _loading ? null : _load,
                    icon: const Icon(Icons.refresh, size: 20),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 4),
            Flexible(
              child: ListView(
                shrinkWrap: true,
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 20),
                children: [
                  if (_loading)
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: 24),
                      child: Center(child: AppSpinner(size: 22)),
                    )
                  else if (_needPermission)
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '需要「所有文件访问权限」才能查看和删除「拾光」里的备份。',
                          style: TextStyle(
                            fontSize: 13,
                            height: 1.6,
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                        const SizedBox(height: 8),
                        FilledButton.tonal(
                          key: const Key('local_open_settings'),
                          onPressed: _openSettings,
                          child: const Text('去开启'),
                        ),
                      ],
                    )
                  else if (_error != null)
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          _error!,
                          style: TextStyle(fontSize: 13, color: scheme.error),
                        ),
                        TextButton(onPressed: _load, child: const Text('重试')),
                      ],
                    )
                  else if (_items.isEmpty)
                    const AppEmptyState(
                      topPadding: 24,
                      icon: Icons.folder_open_outlined,
                      title: '还没有本地备份',
                      hint: '点「保存到手机」创建第一份',
                    )
                  else
                    AppCard(
                      padding: EdgeInsets.zero,
                      child: Column(
                        children: [
                          for (
                            var index = 0;
                            index < _items.length;
                            index++
                          ) ...[
                            if (index > 0)
                              const Divider(indent: 16, endIndent: 16),
                            _LocalRow(
                              item: _items[index],
                              onDelete: () => _delete(_items[index]),
                            ),
                          ],
                        ],
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _WebDavManageSheet extends ConsumerStatefulWidget {
  const _WebDavManageSheet({required this.config});

  final WebDavConfig config;

  @override
  ConsumerState<_WebDavManageSheet> createState() =>
      _WebDavManageSheetState();
}

class _WebDavManageSheetState extends ConsumerState<_WebDavManageSheet> {
  late final WebDavApi _api;

  List<WebDavItem> _items = const [];
  bool _loading = true;
  bool _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _api = ref.read(webDavApiProvider)(widget.config);
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final items = await _api.list();
      if (!mounted) return;
      setState(() => _items = items);
    } on WebDavException catch (e) {
      if (!mounted) return;
      setState(() => _error = e.message);
    } catch (_) {
      if (mounted) setState(() => _error = '云盘备份加载失败，请稍后重试');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<bool> _confirmDelete(String filename) {
    return showAppConfirmSheet(
      context,
      title: '删除备份',
      message: '删除「$filename」后不可恢复。',
      confirmLabel: '删除',
      destructive: true,
      icon: Icons.delete_outline,
      confirmKey: const Key('confirm_delete_backup'),
    );
  }

  Future<void> _download(WebDavItem item) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final bytes = await _api.download(item);
      final dir = await getTemporaryDirectory();
      await _cleanupOldShares(dir, item.name);
      final file = File(p.join(dir.path, item.name));
      await file.writeAsBytes(bytes, flush: true);
      await SharePlus.instance.share(
        ShareParams(
          files: [XFile(file.path, mimeType: 'application/zip')],
          subject: item.name,
        ),
      );
    } on WebDavException catch (e) {
      _toast(e.message, tone: AppToastTone.error);
    } catch (_) {
      _toast('下载失败，请稍后重试', tone: AppToastTone.error);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _delete(WebDavItem item) async {
    if (_busy) return;
    if (!await _confirmDelete(item.name)) return;

    setState(() => _busy = true);
    try {
      await _api.delete(item);
      _toast('已删除', tone: AppToastTone.success);
      await _load();
    } on WebDavException catch (e) {
      _toast(e.message, tone: AppToastTone.error);
    } catch (_) {
      _toast('删除失败，请稍后重试', tone: AppToastTone.error);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _toast(String message, {AppToastTone tone = AppToastTone.info}) {
    if (!mounted) return;
    showAppToast(context, message, tone: tone);
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;

    return SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * 0.7,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Padding(
              padding: EdgeInsets.fromLTRB(20, 10, 20, 0),
              child: SheetHandle(),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 18, 8, 0),
              child: Row(
                children: [
                  const Expanded(
                    child: Text(
                      '云盘备份管理',
                      style: TextStyle(
                        fontSize: 19,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: '刷新',
                    visualDensity: VisualDensity.compact,
                    onPressed: _loading ? null : _load,
                    icon: const Icon(Icons.refresh, size: 20),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 4),
            Flexible(
              child: ListView(
                shrinkWrap: true,
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 20),
                children: [
                  if (_loading)
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: 24),
                      child: Center(child: AppSpinner(size: 22)),
                    )
                  else if (_error != null)
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          _error!,
                          style: TextStyle(fontSize: 13, color: scheme.error),
                        ),
                        TextButton(onPressed: _load, child: const Text('重试')),
                      ],
                    )
                  else if (_items.isEmpty)
                    const AppEmptyState(
                      topPadding: 24,
                      icon: Icons.cloud_off_outlined,
                      title: '还没有云盘备份',
                      hint: '点「上传到云盘」创建第一份',
                    )
                  else
                    AppCard(
                      padding: EdgeInsets.zero,
                      child: Column(
                        children: [
                          for (
                            var index = 0;
                            index < _items.length;
                            index++
                          ) ...[
                            if (index > 0)
                              const Divider(indent: 16, endIndent: 16),
                            _WebDavRow(
                              item: _items[index],
                              onDownload: () => _download(_items[index]),
                              onDelete: () => _delete(_items[index]),
                            ),
                          ],
                        ],
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ServerManageSheet extends ConsumerStatefulWidget {
  const _ServerManageSheet();

  @override
  ConsumerState<_ServerManageSheet> createState() => _ServerManageSheetState();
}

class _ServerManageSheetState extends ConsumerState<_ServerManageSheet> {
  List<BackupItem> _items = const [];
  bool _loading = true;
  bool _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final items = await ref.read(backupApiProvider).list();
      if (!mounted) return;
      setState(() => _items = items);
    } on BackupApiException catch (e) {
      if (!mounted) return;
      setState(() => _error = e.message);
    } catch (_) {
      if (mounted) setState(() => _error = '云端备份加载失败，请稍后重试');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<bool> _confirmDelete(String filename) {
    return showAppConfirmSheet(
      context,
      title: '删除备份',
      message: '删除「$filename」后不可恢复。',
      confirmLabel: '删除',
      destructive: true,
      icon: Icons.delete_outline,
      confirmKey: const Key('confirm_delete_server'),
    );
  }

  Future<void> _download(BackupItem item) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final bytes = await ref.read(backupApiProvider).download(item.id);
      final dir = await getTemporaryDirectory();
      await _cleanupOldShares(dir, item.filename);
      final file = File(p.join(dir.path, item.filename));
      await file.writeAsBytes(bytes, flush: true);
      await SharePlus.instance.share(
        ShareParams(
          files: [XFile(file.path, mimeType: 'application/zip')],
          subject: item.filename,
        ),
      );
    } on BackupApiException catch (e) {
      _toast(e.message, tone: AppToastTone.error);
    } catch (_) {
      _toast('下载失败，请稍后重试', tone: AppToastTone.error);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _delete(BackupItem item) async {
    if (_busy) return;
    if (!await _confirmDelete(item.filename)) return;

    setState(() => _busy = true);
    try {
      await ref.read(backupApiProvider).delete(item.id);
      _toast('已删除', tone: AppToastTone.success);
      await _load();
    } on BackupApiException catch (e) {
      _toast(e.message, tone: AppToastTone.error);
    } catch (_) {
      _toast('删除失败，请稍后重试', tone: AppToastTone.error);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _toast(String message, {AppToastTone tone = AppToastTone.info}) {
    if (!mounted) return;
    showAppToast(context, message, tone: tone);
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;

    return SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * 0.7,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Padding(
              padding: EdgeInsets.fromLTRB(20, 10, 20, 0),
              child: SheetHandle(),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 18, 8, 0),
              child: Row(
                children: [
                  const Expanded(
                    child: Text(
                      '云端备份管理',
                      style: TextStyle(
                        fontSize: 19,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: '刷新',
                    visualDensity: VisualDensity.compact,
                    onPressed: _loading ? null : _load,
                    icon: const Icon(Icons.refresh, size: 20),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 4),
            Flexible(
              child: ListView(
                shrinkWrap: true,
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 20),
                children: [
                  if (_loading)
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: 24),
                      child: Center(child: AppSpinner(size: 22)),
                    )
                  else if (_error != null)
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          _error!,
                          style: TextStyle(fontSize: 13, color: scheme.error),
                        ),
                        TextButton(onPressed: _load, child: const Text('重试')),
                      ],
                    )
                  else if (_items.isEmpty)
                    const AppEmptyState(
                      topPadding: 24,
                      icon: Icons.cloud_off_outlined,
                      title: '还没有云端备份',
                      hint: '点「立即备份」创建第一份',
                    )
                  else ...[
                    for (final group in [
                      ('手动备份', _items.where((item) => !item.auto).toList()),
                      ('自动备份', _items.where((item) => item.auto).toList()),
                    ])
                      if (group.$2.isNotEmpty) ...[
                        AppSectionLabel(group.$1),
                        const SizedBox(height: 8),
                        AppCard(
                          padding: EdgeInsets.zero,
                          child: Column(
                            children: [
                              for (
                                var index = 0;
                                index < group.$2.length;
                                index++
                              ) ...[
                                if (index > 0)
                                  const Divider(indent: 16, endIndent: 16),
                                _ServerBackupRow(
                                  item: group.$2[index],
                                  onDownload: () =>
                                      _download(group.$2[index]),
                                  onDelete: () => _delete(group.$2[index]),
                                ),
                              ],
                            ],
                          ),
                        ),
                        const SizedBox(height: 16),
                      ],
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ServerBackupRow extends StatelessWidget {
  const _ServerBackupRow({
    required this.item,
    required this.onDownload,
    required this.onDelete,
  });

  final BackupItem item;
  final VoidCallback onDownload;
  final VoidCallback onDelete;

  Future<void> _openMenu(BuildContext context) async {
    final action = await showAppMenuSheet<String>(
      context,
      title: item.filename,
      items: [
        AppMenuItem(
          value: 'download',
          label: '下载',
          icon: Icons.download_outlined,
          key: ValueKey('server_download_${item.id}'),
        ),
        AppMenuItem(
          value: 'delete',
          label: '删除',
          icon: Icons.delete_outline,
          destructive: true,
          key: ValueKey('server_delete_${item.id}'),
        ),
      ],
    );
    switch (action) {
      case 'download':
        onDownload();
      case 'delete':
        onDelete();
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final meta = [
      formatBackupSize(item.size),
      formatDateTimeMinute(item.createdAt),
    ].join(' · ');

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 8, 8),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  item.filename,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w500,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  meta,
                  style: TextStyle(
                    fontSize: 12,
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
          IconButton(
            key: ValueKey('server_menu_${item.id}'),
            tooltip: '更多',
            visualDensity: VisualDensity.compact,
            icon: const Icon(Icons.more_vert, size: 20),
            onPressed: () => _openMenu(context),
          ),
        ],
      ),
    );
  }
}

class _WebDavConfigSheet extends StatefulWidget {
  const _WebDavConfigSheet({this.initial});

  final WebDavConfig? initial;

  @override
  State<_WebDavConfigSheet> createState() => _WebDavConfigSheetState();
}

class _WebDavConfigSheetState extends State<_WebDavConfigSheet> {
  late final TextEditingController _url = TextEditingController(
    text: widget.initial?.baseUrl ?? WebDavConfig.defaultBaseUrl,
  );
  late final TextEditingController _user = TextEditingController(
    text: widget.initial?.username ?? '',
  );
  late final TextEditingController _password = TextEditingController(
    text: widget.initial?.password ?? '',
  );
  String? _error;

  @override
  void dispose() {
    _url.dispose();
    _user.dispose();
    _password.dispose();
    super.dispose();
  }

  void _save() {
    final config = WebDavConfig(
      baseUrl: _url.text,
      username: _user.text,
      password: _password.text,
      enabled: widget.initial?.enabled ?? true,
    );
    if (!config.isValid) {
      setState(() => _error = '请填写服务器地址、账号和应用密码');
      return;
    }
    final uri = Uri.tryParse(config.baseUrl.trim());
    if (uri == null || uri.scheme != 'https' || uri.host.isEmpty) {
      setState(() => _error = '服务器地址需以 https:// 开头');
      return;
    }
    Navigator.of(context).pop(config.normalized());
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;

    return AppFormSheet(
      title: '云盘备份配置',
      onSave: _save,
      saving: false,
      error: _error,
      saveKey: const Key('webdav_save'),
      children: [
        Text(
          '坚果云：账号填登录邮箱，密码填「安全选项 → 添加应用密码」生成的密码。',
          style: TextStyle(
            fontSize: 12,
            height: 1.6,
            color: scheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: 16),
        TextField(
          key: const Key('webdav_url'),
          controller: _url,
          keyboardType: TextInputType.url,
          decoration: const InputDecoration(
            labelText: '服务器地址',
            hintText: WebDavConfig.defaultBaseUrl,
          ),
        ),
        const SizedBox(height: 12),
        TextField(
          key: const Key('webdav_user'),
          controller: _user,
          keyboardType: TextInputType.emailAddress,
          decoration: const InputDecoration(labelText: '账号'),
        ),
        const SizedBox(height: 12),
        TextField(
          key: const Key('webdav_password'),
          controller: _password,
          obscureText: true,
          decoration: const InputDecoration(labelText: '应用密码'),
        ),
      ],
    );
  }
}

class _AutoBackupToggle extends StatelessWidget {
  const _AutoBackupToggle({
    super.key,
    required this.value,
    required this.onChanged,
  });

  final bool value;
  final ValueChanged<bool>? onChanged;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final enabled = onChanged != null;
    final active = value && enabled;

    return Opacity(
      opacity: enabled ? 1 : 0.4,
      child: InkWell(
        borderRadius: BorderRadius.circular(13),
        onTap: enabled ? () => onChanged!(!value) : null,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          width: 42,
          height: 26,
          padding: const EdgeInsets.all(3),
          decoration: BoxDecoration(
            color: active ? scheme.secondary : scheme.outlineVariant,
            borderRadius: BorderRadius.circular(13),
          ),
          child: AnimatedAlign(
            duration: const Duration(milliseconds: 160),
            alignment: active ? Alignment.centerRight : Alignment.centerLeft,
            child: Container(
              width: 20,
              height: 20,
              decoration: BoxDecoration(
                color: scheme.surface,
                shape: BoxShape.circle,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// 分享用的临时 zip 不会自动删除，每次下载前清掉一小时前的旧文件。
Future<void> _cleanupOldShares(Directory dir, String currentName) async {
  try {
    final cutoff = DateTime.now().subtract(const Duration(hours: 1));
    await for (final entity in dir.list()) {
      if (entity is! File) continue;
      final name = p.basename(entity.path);
      if (name == currentName ||
          !name.startsWith('shootlog-') ||
          !name.endsWith('.zip')) {
        continue;
      }
      final stat = await entity.stat();
      if (stat.modified.isBefore(cutoff)) {
        await entity.delete();
      }
    }
  } catch (_) {
    // 清理失败不阻碍分享。
  }
}

String formatBackupSize(int bytes) {
  if (bytes >= 1024 * 1024) {
    return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
  }
  if (bytes >= 1024) {
    return '${(bytes / 1024).toStringAsFixed(0)} KB';
  }
  return '$bytes B';
}
