import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'ai_config.dart';
import 'ai_config_store.dart';
import 'ai_report_service.dart';

final aiConfigStoreProvider = Provider<AiConfigStore>(
  (ref) => SecureAiConfigStore(),
);

final aiConfigProvider = AsyncNotifierProvider<AiConfigController, AiConfig?>(
  AiConfigController.new,
);

class AiConfigController extends AsyncNotifier<AiConfig?> {
  @override
  Future<AiConfig?> build() =>
      ref.read(aiConfigStoreProvider).read();

  Future<void> save(AiConfig config) async {
    await ref.read(aiConfigStoreProvider).write(config);
    state = AsyncData(config);
  }

  Future<void> clear() async {
    await ref.read(aiConfigStoreProvider).clear();
    state = const AsyncData(null);
  }
}

final aiReportServiceProvider = Provider<AiReportService?>((ref) {
  final config = ref.watch(aiConfigProvider).value;
  if (config == null || !config.isConfigured) return null;
  return OpenAiReportService(config: config);
});
