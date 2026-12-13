String twoDigits(int value) => value.toString().padLeft(2, '0');

DateTime dayOf(DateTime value) =>
    DateTime(value.year, value.month, value.day);

String formatDate(DateTime date) =>
    '${date.year}-${twoDigits(date.month)}-${twoDigits(date.day)}';

String formatDateRange(DateTime start, DateTime? end) {
  if (end == null || end.isAtSameMomentAs(start)) return formatDate(start);
  return '${formatDate(start)} 至 ${formatDate(end)}';
}

String formatMonthDay(DateTime date) => '${date.month}月${date.day}日';

String formatDateTimeMinute(DateTime date) =>
    '${formatDate(date)} ${formatTime(date)}';

String formatMonthDayTime(DateTime date) =>
    '${formatMonthDay(date)} ${formatTime(date)}';

const _weekdayLabels = ['周一', '周二', '周三', '周四', '周五', '周六', '周日'];

String weekdayLabel(DateTime date) => _weekdayLabels[date.weekday - 1];

String formatTime(DateTime date) =>
    '${twoDigits(date.hour)}:${twoDigits(date.minute)}';

String formatHoursValue(int minutes) {
  if (minutes % 60 == 0) return '${minutes ~/ 60}';
  return (minutes / 60)
      .toStringAsFixed(2)
      .replaceFirst(RegExp(r'0+$'), '')
      .replaceFirst(RegExp(r'\.$'), '');
}

String formatHours(int minutes) => '${formatHoursValue(minutes)} 小时';

String formatYuan(int cents) => '${(cents / 100).toStringAsFixed(2)} 元';

/// 概览条用金额：整元不显示小数，带千位分隔。
String formatYuanCompact(int cents) {
  final yuan = cents ~/ 100;
  final rest = cents % 100;
  final whole = _groupThousands('$yuan');
  return rest == 0 ? '$whole 元' : '$whole.${twoDigits(rest)} 元';
}

String _groupThousands(String digits) {
  final buffer = StringBuffer();
  for (var i = 0; i < digits.length; i++) {
    if (i > 0 && (digits.length - i) % 3 == 0) buffer.write(',');
    buffer.write(digits[i]);
  }
  return buffer.toString();
}

int? parseYuanToCents(String input) {
  final value = double.tryParse(input.trim().replaceAll(',', '.'));
  if (value == null || value < 0) return null;
  return (value * 100).round();
}

int? parseHoursToMinutes(String input) {
  final value = double.tryParse(input.trim().replaceAll(',', '.'));
  if (value == null || value <= 0) return null;
  return (value * 60).round();
}
