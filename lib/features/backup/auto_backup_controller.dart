import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'auto_backup_runner.dart';
import 'auto_backup_settings.dart';
import 'backup_providers.dart';

final autoBackupSettingsProvider =
    AsyncNotifierProvider<AutoBackupController, AutoBackupSettings>(
      AutoBackupController.new,
    );

class AutoBackupController extends AsyncNotifier<AutoBackupSettings> {
  @override
  Future<AutoBackupSettings> build() =>
      ref.read(autoBackupSettingsStoreProvider).read();

  Future<void> setEnabled(bool enabled) async {
    final store = ref.read(autoBackupSettingsStoreProvider);
    final current = state.value ?? await store.read();
    final next = current.withEnabled(enabled);
    await store.write(next);
    state = AsyncData(next);
  }

  Future<void> setServerEnabled(bool serverEnabled) async {
    final store = ref.read(autoBackupSettingsStoreProvider);
    final current = state.value ?? await store.read();
    final next = current.withServerEnabled(serverEnabled);
    await store.write(next);
    state = AsyncData(next);
  }

  /// 跑一次自动备份并把结果同步回界面。
  ///
  /// 任何异常都在这里吞掉：自动备份失败只记录状态，不能影响启动和前台使用。
  Future<AutoBackupRunResult?> runIfNeeded({required bool loggedIn}) async {
    try {
      final result = await ref
          .read(autoBackupRunnerProvider)
          .runIfNeeded(loggedIn: loggedIn);
      state = AsyncData(await ref.read(autoBackupSettingsStoreProvider).read());
      return result;
    } catch (_) {
      return null;
    }
  }
}
