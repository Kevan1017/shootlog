import '../../core/database/database.dart';
import '../../core/format.dart';

/// 一组日报的纯文本，供复制到剪贴板：日期 + 内容，天与天之间空一行。
String buildDailyLogText(List<DailyReport> reports) {
  final ordered = [...reports]..sort((a, b) => a.date.compareTo(b.date));
  final buffer = StringBuffer();
  for (var index = 0; index < ordered.length; index++) {
    final report = ordered[index];
    buffer.writeln(formatDate(report.date));
    final content = (report.content ?? '').trim();
    if (content.isNotEmpty) buffer.writeln(content);
    if (index != ordered.length - 1) buffer.writeln();
  }
  return buffer.toString().trimRight();
}
