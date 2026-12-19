import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'update_download_service.dart';
import 'update_installer.dart';
import 'update_service.dart';

const releasePackageName = 'top.lrevan.shootlog';
const _freeSpaceMargin = 20 * 1024 * 1024;

enum UpdatePhase {
  preparing,
  idle,
  downloading,
  verifying,
  ready,
  awaitingPermission,
  installing,
  failed,
}

class UpdateState {
  const UpdateState({
    this.phase = UpdatePhase.idle,
    this.receivedBytes = 0,
    this.totalBytes = 0,
    this.partialBytes = 0,
    this.apk,
    this.errorCode,
    this.installIncomplete = false,
  });

  final UpdatePhase phase;
  final int receivedBytes;
  final int totalBytes;
  final int partialBytes;
  final DownloadedApk? apk;
  final String? errorCode;
  final bool installIncomplete;

  bool get isDownloading => phase == UpdatePhase.downloading;

  double get progress {
    if (totalBytes <= 0) return 0;
    return (receivedBytes / totalBytes).clamp(0.0, 1.0);
  }
}

String updateErrorText(String? code) {
  return switch (code) {
    'insufficient_space' => '存储空间不足，请清理后重试',
    'size_mismatch' => '下载不完整，请重新下载',
    'digest_mismatch' => '安装包校验失败，请重新下载',
    'network_timeout' => '网络连接超时，请稍后重试',
    'network_error' => '下载失败，请检查网络后重试',
    'http_error' => '下载失败，请稍后重试',
    'untrusted_url' => '下载地址不安全，已停止下载',
    'write_failed' => '保存安装包失败，请检查存储空间',
    'invalid_apk' => '安装包无效，请重新下载',
    'package_mismatch' => '安装包与当前应用不匹配',
    'version_not_newer' => '安装包版本不高于当前版本',
    'no_permission' => '需要允许安装未知应用',
    'no_installer' => '无法打开系统安装器',
    'install_failed' => '无法启动安装，请重试',
    'file_missing' => '安装包已丢失，请重新下载',
    'download_failed' => '下载失败，请稍后重试',
    _ => '更新失败，请稍后重试',
  };
}

final updateDownloadServiceProvider = Provider<UpdateDownloadService>(
  (ref) => UpdateDownloadService(),
);

final updateInstallerProvider = Provider<UpdateInstaller>(
  (ref) => const MethodChannelUpdateInstaller(),
);

final updateControllerProvider = NotifierProvider<UpdateController, UpdateState>(
  UpdateController.new,
);

class UpdateController extends Notifier<UpdateState> {
  AppUpdate? _update;
  String _packageName = releasePackageName;
  UpdateCancelToken? _token;
  Future<void>? _task;
  int _generation = 0;

  bool get _canInstallInApp => _packageName == releasePackageName;

  @override
  UpdateState build() => const UpdateState();

  bool _sameUpdate(AppUpdate update) {
    final current = _update;
    return current != null &&
        current.version == update.version &&
        current.downloadUrl == update.downloadUrl &&
        current.sizeBytes == update.sizeBytes &&
        current.sha256 == update.sha256;
  }

  Future<void> prepare({
    required AppUpdate update,
    required String packageName,
    required String currentVersion,
  }) async {
    final same = _sameUpdate(update);
    if (same && state.phase != UpdatePhase.idle) return;

    final generation = ++_generation;
    if (!same) {
      final oldToken = _token;
      final oldTask = _task;
      oldToken?.cancel();
      if (oldTask != null) {
        try {
          await oldTask;
        } catch (_) {}
      }
      if (generation != _generation) return;
      _token = null;
      _task = null;
      _update = update;
      _packageName = packageName;
    }
    if (!_canInstallInApp) return;

    state = const UpdateState(phase: UpdatePhase.preparing);
    final service = ref.read(updateDownloadServiceProvider);
    await service.cleanupStale();
    await service.cleanupOtherVersions(update.version);
    final ready = await service.findReady(update);
    if (generation != _generation) return;
    if (ready != null) {
      state = UpdateState(
        phase: UpdatePhase.ready,
        receivedBytes: ready.sizeBytes,
        totalBytes: ready.sizeBytes,
        apk: ready,
      );
      return;
    }
    final partial = await service.partialSize(update);
    if (generation != _generation) return;
    state = UpdateState(
      phase: UpdatePhase.idle,
      receivedBytes: partial,
      totalBytes: update.sizeBytes,
      partialBytes: partial,
    );
  }

  Future<void> startOrResume() async {
    final update = _update;
    if (update == null || !_canInstallInApp) return;
    if (state.phase != UpdatePhase.idle && state.phase != UpdatePhase.failed) {
      return;
    }
    if (state.errorCode != null &&
        state.apk != null &&
        state.phase == UpdatePhase.failed) {
      return;
    }

    final oldToken = _token;
    final oldTask = _task;
    if (oldToken != null) {
      oldToken.cancel();
      if (oldTask != null) {
        try {
          await oldTask;
        } catch (_) {}
      }
    }
    final token = UpdateCancelToken();
    _token = token;
    final task = _runDownload(update, token);
    _task = task;
    await task;
  }

  Future<void> _runDownload(AppUpdate update, UpdateCancelToken token) async {
    final service = ref.read(updateDownloadServiceProvider);
    final installer = ref.read(updateInstallerProvider);
    try {
      int? free;
      try {
        final dir = await service.directory();
        free = await installer.availableBytes(dir.path);
      } catch (_) {}
      if (!identical(_token, token)) return;
      if (free != null &&
          update.sizeBytes > 0 &&
          free < update.sizeBytes + _freeSpaceMargin) {
        state = const UpdateState(
          phase: UpdatePhase.failed,
          errorCode: 'insufficient_space',
        );
        return;
      }

      final partial = await service.partialSize(update);
      if (!identical(_token, token)) return;
      state = UpdateState(
        phase: UpdatePhase.downloading,
        receivedBytes: partial,
        totalBytes: update.sizeBytes,
        partialBytes: partial,
      );

      final apk = await service.download(
        update,
        cancelToken: token,
        onProgress: (progress) {
          if (!identical(_token, token)) return;
          state = UpdateState(
            phase: UpdatePhase.downloading,
            receivedBytes: progress.received,
            totalBytes: progress.total > 0
                ? progress.total
                : update.sizeBytes,
          );
        },
      );
      if (!identical(_token, token)) return;
      state = UpdateState(
        phase: UpdatePhase.verifying,
        receivedBytes: apk.sizeBytes,
        totalBytes: apk.sizeBytes,
        apk: apk,
      );
      state = UpdateState(
        phase: UpdatePhase.ready,
        receivedBytes: apk.sizeBytes,
        totalBytes: apk.sizeBytes,
        apk: apk,
      );
    } on UpdateCancelledException {
      if (identical(_token, token)) state = const UpdateState();
    } on UpdateDownloadException catch (e) {
      if (identical(_token, token)) {
        state = UpdateState(
          phase: UpdatePhase.failed,
          errorCode: e.code,
          receivedBytes: state.receivedBytes,
          totalBytes: state.totalBytes,
        );
      }
    } catch (_) {
      if (identical(_token, token)) {
        state = const UpdateState(
          phase: UpdatePhase.failed,
          errorCode: 'download_failed',
        );
      }
    } finally {
      if (identical(_token, token)) {
        _token = null;
        _task = null;
      }
    }
  }

  Future<void> cancelDownload() async {
    final token = _token;
    if (token == null) return;
    token.cancel();
    final task = _task;
    if (task != null) {
      try {
        await task;
      } catch (_) {}
    }
  }

  Future<void> redownload() async {
    final update = _update;
    if (update == null || !_canInstallInApp) return;
    final token = _token;
    if (token != null) {
      token.cancel();
      final task = _task;
      if (task != null) {
        try {
          await task;
        } catch (_) {}
      }
    }
    await ref.read(updateDownloadServiceProvider).clear(update);
    if (!identical(_update, update)) return;
    state = const UpdateState();
    await startOrResume();
  }

  Future<bool> install() async {
    final update = _update;
    final apk = state.apk;
    if (update == null || apk == null || !_canInstallInApp) return false;
    final installer = ref.read(updateInstallerProvider);
    bool can;
    try {
      can = await installer.canInstallApk();
    } catch (_) {
      can = false;
    }
    if (!identical(_update, update) || state.apk != apk) return false;
    if (!can) {
      state = UpdateState(
        phase: UpdatePhase.awaitingPermission,
        receivedBytes: apk.sizeBytes,
        totalBytes: apk.sizeBytes,
        apk: apk,
      );
      return false;
    }

    state = UpdateState(
      phase: UpdatePhase.installing,
      receivedBytes: apk.sizeBytes,
      totalBytes: apk.sizeBytes,
      apk: apk,
    );
    try {
      await installer.installApk(
        path: apk.path,
        expectedPackageName: _packageName,
      );
      return true;
    } on UpdateInstallException catch (e) {
      if (e.code == 'no_permission') {
        state = UpdateState(
          phase: UpdatePhase.awaitingPermission,
          receivedBytes: apk.sizeBytes,
          totalBytes: apk.sizeBytes,
          apk: apk,
        );
        return false;
      }
      if (const {
        'invalid_args',
        'file_missing',
        'invalid_apk',
        'package_mismatch',
        'version_not_newer',
      }.contains(e.code)) {
        await ref.read(updateDownloadServiceProvider).clear(update);
        state = UpdateState(phase: UpdatePhase.failed, errorCode: e.code);
        return false;
      }
      state = UpdateState(
        phase: UpdatePhase.failed,
        errorCode: e.code,
        apk: apk,
        receivedBytes: apk.sizeBytes,
        totalBytes: apk.sizeBytes,
      );
      return false;
    } catch (_) {
      state = UpdateState(
        phase: UpdatePhase.failed,
        errorCode: 'install_failed',
        apk: apk,
        receivedBytes: apk.sizeBytes,
        totalBytes: apk.sizeBytes,
      );
      return false;
    }
  }

  Future<bool> openPermissionSettings() async {
    return ref.read(updateInstallerProvider).openInstallPermissionSettings();
  }

  Future<void> onAppResumed() async {
    if (state.phase == UpdatePhase.installing) {
      final apk = state.apk;
      if (apk != null) {
        state = UpdateState(
          phase: UpdatePhase.ready,
          apk: apk,
          receivedBytes: apk.sizeBytes,
          totalBytes: apk.sizeBytes,
          installIncomplete: true,
        );
      }
      return;
    }
    if (state.phase == UpdatePhase.awaitingPermission) {
      bool can = false;
      try {
        can = await ref.read(updateInstallerProvider).canInstallApk();
      } catch (_) {}
      if (can && state.phase == UpdatePhase.awaitingPermission) {
        await install();
      }
    }
  }
}
