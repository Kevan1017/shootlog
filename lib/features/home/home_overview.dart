import '../../core/format.dart';

enum OverviewMetric {
  monthWork,
  monthIncome,
  unreceived,
  todayTodos,
  unsubmittedWork,
  weekWork,
  lastBackup,
}

extension OverviewMetricLabel on OverviewMetric {
  String get label => switch (this) {
    OverviewMetric.monthWork => '本月加班',
    OverviewMetric.monthIncome => '本月收入',
    OverviewMetric.unreceived => '未结款',
    OverviewMetric.todayTodos => '今日待办',
    OverviewMetric.unsubmittedWork => '未提交加班',
    OverviewMetric.weekWork => '本周加班',
    OverviewMetric.lastBackup => '最近备份',
  };
}

const defaultOverviewMetrics = [
  OverviewMetric.monthWork,
  OverviewMetric.monthIncome,
  OverviewMetric.unreceived,
  OverviewMetric.todayTodos,
];

List<OverviewMetric> normalizeOverviewMetrics(Iterable<OverviewMetric> input) {
  final result = <OverviewMetric>[];
  for (final metric in input) {
    if (result.contains(metric)) continue;
    result.add(metric);
    if (result.length == defaultOverviewMetrics.length) break;
  }
  if (result.length != defaultOverviewMetrics.length) {
    return List.of(defaultOverviewMetrics);
  }
  return result;
}

List<OverviewMetric> overviewMetricsFromJson(Object? json) {
  final raw = json is Map<String, dynamic> ? json['metrics'] : json;
  if (raw is! List) return List.of(defaultOverviewMetrics);
  final parsed = <OverviewMetric>[];
  for (final item in raw) {
    if (item is! String) return List.of(defaultOverviewMetrics);
    OverviewMetric? metric;
    for (final value in OverviewMetric.values) {
      if (value.name == item) {
        metric = value;
        break;
      }
    }
    if (metric == null || parsed.contains(metric)) {
      return List.of(defaultOverviewMetrics);
    }
    parsed.add(metric);
  }
  if (parsed.length != defaultOverviewMetrics.length) {
    return List.of(defaultOverviewMetrics);
  }
  return parsed;
}

Map<String, dynamic> overviewMetricsToJson(List<OverviewMetric> metrics) => {
  'metrics': [for (final metric in normalizeOverviewMetrics(metrics)) metric.name],
};

String formatOverviewBackupTime(DateTime? at) {
  if (at == null) return '—';
  return '${twoDigits(at.month)}-${twoDigits(at.day)} ${formatTime(at)}';
}
