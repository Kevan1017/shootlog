import 'dart:convert';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import 'home_overview.dart';

abstract class OverviewSettingsStore {
  Future<List<OverviewMetric>> read();

  Future<void> write(List<OverviewMetric> metrics);
}

class FileOverviewSettingsStore implements OverviewSettingsStore {
  FileOverviewSettingsStore({Future<Directory> Function()? documentsDir})
    : _documentsDir = documentsDir ?? getApplicationDocumentsDirectory;

  static const fileName = 'home_overview.json';

  final Future<Directory> Function() _documentsDir;

  Future<File> _file() async =>
      File(p.join((await _documentsDir()).path, fileName));

  @override
  Future<List<OverviewMetric>> read() async {
    try {
      final file = await _file();
      if (!await file.exists()) return List.of(defaultOverviewMetrics);
      return overviewMetricsFromJson(jsonDecode(await file.readAsString()));
    } catch (_) {
      return List.of(defaultOverviewMetrics);
    }
  }

  @override
  Future<void> write(List<OverviewMetric> metrics) async {
    final file = await _file();
    await file.writeAsString(
      jsonEncode(overviewMetricsToJson(metrics)),
      flush: true,
    );
  }
}

final overviewSettingsStoreProvider = Provider<OverviewSettingsStore>(
  (ref) => FileOverviewSettingsStore(),
);

final overviewMetricsProvider =
    AsyncNotifierProvider<OverviewMetricsController, List<OverviewMetric>>(
      OverviewMetricsController.new,
    );

class OverviewMetricsController extends AsyncNotifier<List<OverviewMetric>> {
  @override
  Future<List<OverviewMetric>> build() =>
      ref.read(overviewSettingsStoreProvider).read();

  Future<void> save(List<OverviewMetric> metrics) async {
    final normalized = normalizeOverviewMetrics(metrics);
    await ref.read(overviewSettingsStoreProvider).write(normalized);
    state = AsyncData(normalized);
  }
}
