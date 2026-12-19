import '../../core/database/database.dart';
import '../../core/format.dart';

/// 分钟数转 HH:mm；1440 显示为 24:00。
String formatClock(int minutes) =>
    '${twoDigits(minutes ~/ 60)}:${twoDigits(minutes % 60)}';

/// 时间段展示：结束为 00:00 视为当天 24:00，跨夜才标「次日」。
String formatSegmentRange(int start, int end) {
  if (end == 0 && start > 0) return '${formatClock(start)}–24:00';
  return isCrossNightClock(start, end)
      ? '${formatClock(start)}–次日 ${formatClock(end)}'
      : '${formatClock(start)}–${formatClock(end)}';
}

bool isCrossNightClock(int? start, int? end) =>
    start != null && end != null && end > 0 && end < start;

/// 把跨夜时间段的实际分钟数按钟面跨度分到开始日与次日两半。
({int startPart, int endPart}) splitCrossNightMinutes({
  required int startMinute,
  required int endMinute,
  required int totalMinutes,
}) {
  final rawStart = 24 * 60 - startMinute;
  final rawEnd = endMinute;
  final rawTotal = rawStart + rawEnd;
  if (totalMinutes <= 0 || rawTotal <= 0) {
    return (startPart: 0, endPart: 0);
  }
  final endPart = (totalMinutes * rawEnd / rawTotal)
      .round()
      .clamp(0, totalMinutes)
      .toInt();
  return (startPart: totalMinutes - endPart, endPart: endPart);
}

enum DayWorkRowKind { normal, crossNightStart, crossNightEnd }

class DayWorkRow {
  const DayWorkRow({
    required this.date,
    required this.timeLabel,
    required this.minutes,
    required this.kind,
  });

  /// 缺省时间段沿用固定时长写法。
  const DayWorkRow.fixed({required this.date, required this.minutes})
    : timeLabel = '固定',
      kind = DayWorkRowKind.normal;

  final DateTime date;
  final String timeLabel;
  final int minutes;
  final DayWorkRowKind kind;
}

class DayWorkBreakdown {
  const DayWorkBreakdown({
    required this.rows,
    required this.segmentCount,
    required this.totalMinutes,
    required this.crossNightMinutes,
    this.logCount = 0,
    this.unsubmittedCount = 0,
  });

  final List<DayWorkRow> rows;
  final int segmentCount;
  final int totalMinutes;
  final int crossNightMinutes;
  final int logCount;
  final int unsubmittedCount;

  bool get hasWork => totalMinutes > 0 || rows.isNotEmpty;
  bool get hasCrossNight => crossNightMinutes > 0;
  bool get hasLogs => logCount > 0;
  bool get hasUnsubmitted => unsubmittedCount > 0;
  bool get allSubmitted => logCount > 0 && unsubmittedCount == 0;
}

DayWorkBreakdown dayWorkBreakdown(
  Iterable<WorkLog> logs,
  Map<int, List<WorkLogSegment>> segmentsByLog,
) {
  final rows = <DayWorkRow>[];
  var segmentCount = 0;
  var totalMinutes = 0;
  var crossNightMinutes = 0;
  var logCount = 0;
  var unsubmittedCount = 0;

  for (final log in logs) {
    logCount += 1;
    if (!log.dingtalkSubmitted) unsubmittedCount += 1;
    totalMinutes += log.minutes;
    final logDate = dayOf(log.date);
    final segments = segmentsByLog[log.id] ?? const <WorkLogSegment>[];
    for (final segment in segments) {
      segmentCount += 1;
      final start = segment.startMinute;
      final end = segment.endMinute;
      if (start == null || end == null) {
        rows.add(DayWorkRow.fixed(date: logDate, minutes: segment.minutes));
        continue;
      }
      if (isCrossNightClock(start, end)) {
        final endDate = DateTime(logDate.year, logDate.month, logDate.day + 1);
        final parts = splitCrossNightMinutes(
          startMinute: start,
          endMinute: end,
          totalMinutes: segment.minutes,
        );
        crossNightMinutes += segment.minutes;
        rows.add(
          DayWorkRow(
            date: logDate,
            timeLabel: '${formatClock(start)} – 24:00',
            minutes: parts.startPart,
            kind: DayWorkRowKind.crossNightStart,
          ),
        );
        rows.add(
          DayWorkRow(
            date: endDate,
            timeLabel: '00:00 – ${formatClock(end)}',
            minutes: parts.endPart,
            kind: DayWorkRowKind.crossNightEnd,
          ),
        );
        continue;
      }
      final endLabel = end == 0 && start > 0 ? '24:00' : formatClock(end);
      rows.add(
        DayWorkRow(
          date: logDate,
          timeLabel: '${formatClock(start)} – $endLabel',
          minutes: segment.minutes,
          kind: DayWorkRowKind.normal,
        ),
      );
    }
  }

  return DayWorkBreakdown(
    rows: rows,
    segmentCount: segmentCount,
    totalMinutes: totalMinutes,
    crossNightMinutes: crossNightMinutes,
    logCount: logCount,
    unsubmittedCount: unsubmittedCount,
  );
}

Map<int, List<WorkLogSegment>> groupSegmentsByLog(
  Iterable<WorkLogSegment> segments,
) {
  final result = <int, List<WorkLogSegment>>{};
  for (final segment in segments) {
    result.putIfAbsent(segment.workLogId, () => []).add(segment);
  }
  return result;
}
