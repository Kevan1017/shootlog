import 'package:flutter_test/flutter_test.dart';
import 'package:shootlog/core/database/database.dart';
import 'package:shootlog/features/daily_reports/log_text.dart';

DailyReport _report(int id, DateTime date, String title, String? content) =>
    DailyReport(
      id: id,
      date: date,
      title: title,
      content: content,
      createdAt: date,
    );

void main() {
  test('复制文本按日期升序，只有日期与内容，天之间空行', () {
    final text = buildDailyLogText([
      _report(2, DateTime(2026, 11, 2), '外景补拍', '上午外景\n下午婚礼'),
      _report(1, DateTime(2026, 11, 1), '婚礼跟拍', '只有内容'),
    ]);

    expect(text, '2026-11-01\n只有内容\n\n2026-11-02\n上午外景\n下午婚礼');
    expect(text, isNot(contains('周一')));
    expect(text, isNot(contains('外景补拍')));
  });

  test('内容为空时只留日期', () {
    final text = buildDailyLogText([
      _report(1, DateTime(2026, 11, 1), '标题', null),
    ]);

    expect(text, '2026-11-01');
  });
}
