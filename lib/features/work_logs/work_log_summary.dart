import '../../core/database/database.dart';
import '../../core/format.dart';

int totalMinutes(Iterable<WorkLog> logs) =>
    logs.fold(0, (sum, log) => sum + log.minutes);

int minutesInMonth(Iterable<WorkLog> logs, DateTime month) => logs
    .where((log) => log.date.year == month.year && log.date.month == month.month)
    .fold(0, (sum, log) => sum + log.minutes);

/// 一行工时摘要，例如「工时 2 小时」。
String workSummaryText(Iterable<WorkLog> logs) {
  final minutes = totalMinutes(logs);
  return minutes > 0 ? '加班 ${formatHours(minutes)}' : '';
}
