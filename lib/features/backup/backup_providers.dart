import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/config/app_config.dart';
import '../../core/database/database_provider.dart';
import '../auth/auth_controller.dart';
import 'auto_backup_fingerprint.dart';
import 'auto_backup_runner.dart';
import 'auto_backup_settings.dart';
import 'backup_api.dart';
import 'backup_retention.dart';
import 'backup_service.dart';
import 'daily_snapshot.dart';
import 'local_files.dart';
import 'restore_service.dart';
import 'webdav_api.dart';
import 'webdav_config.dart';

final backupApiProvider = Provider<BackupApi>(
  (ref) => BackupApi(
    baseUrl: AppConfig.apiBaseUrl,
    sessionStore: ref.watch(sessionStoreProvider),
  ),
);

final backupServiceProvider = Provider<BackupService>(
  (ref) => BackupService(ref.watch(databaseProvider)),
);

final restoreServiceProvider = Provider<RestoreService>(
  (ref) => RestoreService(ref.watch(databaseProvider)),
);

final webDavConfigStoreProvider = Provider<WebDavConfigStore>(
  (ref) => SecureWebDavConfigStore(),
);

final webDavApiProvider = Provider<WebDavApi Function(WebDavConfig)>(
  (ref) => (config) => WebDavApi(config: config),
);

final localFileAccessProvider = Provider<LocalFileAccess>(
  (ref) => const SystemLocalFileAccess(),
);

final autoBackupSettingsStoreProvider = Provider<AutoBackupSettingsStore>(
  (ref) => FileAutoBackupSettingsStore(),
);

final autoBackupFingerprintProvider = Provider<AutoBackupFingerprint>(
  (ref) => AutoBackupFingerprint(ref.watch(databaseProvider)),
);

final dailySnapshotServiceProvider = Provider<DailySnapshotService>((ref) {
  final runner = ref.watch(autoBackupRunnerProvider);
  return DailySnapshotService(
    backupService: ref.watch(backupServiceProvider),
    fileAccess: ref.watch(localFileAccessProvider),
    lock: (action) => runner.runExclusive<void>(action),
  );
});

final autoBackupRunnerProvider = Provider<AutoBackupRunner>((ref) {
  final service = ref.watch(backupServiceProvider);

  Future<WebDavConfig?> readCloudConfig() async {
    try {
      return await ref.read(webDavConfigStoreProvider).read();
    } catch (_) {
      return null;
    }
  }

  return AutoBackupRunner(
    settingsStore: ref.watch(autoBackupSettingsStoreProvider),
    fingerprint: ref.watch(autoBackupFingerprintProvider),
    api: ref.watch(backupApiProvider),
    createArchive: service.createArchive,
    archiveName: service.archiveName,
    hasCloudTarget: () async => (await readCloudConfig())?.enabled == true,
    uploadToCloud: (bytes, filename) async {
      final config = await readCloudConfig();
      if (config == null || !config.enabled) {
        throw const WebDavException('未开启云盘备份');
      }
      final api = ref.read(webDavApiProvider)(config);
      await api.ensureFolder();
      await api.upload(bytes: bytes, filename: filename);
      try {
        await pruneWebDavBackups(api);
      } catch (_) {
        // 清理失败不影响本次备份结果，下次上传再清。
      }
    },
  );
});
