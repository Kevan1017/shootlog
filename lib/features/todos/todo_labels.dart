import '../../core/format.dart';

/// 待办时间的相对写法：今天 / 明天 / 今年内的月日 / 跨年带年份。
String todoTimeLabel(DateTime due, DateTime now) {
  final day = dayOf(due);
  final today = dayOf(now);
  final tomorrow = DateTime(today.year, today.month, today.day + 1);
  final time = formatTime(due);
  if (day == today) return '今天 $time';
  if (day == tomorrow) return '明天 $time';
  if (due.year == now.year) return '${due.month}月${due.day}日 $time';
  return '${due.year}年${due.month}月${due.day}日 $time';
}

String todoPayload(int id) => 'todo:$id';

int? todoIdFromPayload(String? payload) {
  if (payload == null || !payload.startsWith('todo:')) return null;
  return int.tryParse(payload.substring(5));
}
