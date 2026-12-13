import 'dart:convert';

import 'package:archive/archive.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shootlog/core/database/database.dart';
import 'package:shootlog/features/daily_reports/log_docx.dart';

DailyReport _report(int id, DateTime date, String title, String? content) =>
    DailyReport(
      id: id,
      date: date,
      title: title,
      content: content,
      createdAt: date,
    );

void main() {
  test('文档只有日期和内容，不带大标题、星期与日报标题', () {
    final bytes = buildDailyLogDocx(
      reports: [
        _report(2, DateTime(2026, 11, 2), '外景补拍', '上午外景\n下午婚礼'),
        _report(1, DateTime(2026, 11, 1), '婚礼跟拍', 'A&B <测试>'),
      ],
    );

    final archive = ZipDecoder().decodeBytes(bytes);
    expect(archive.findFile('[Content_Types].xml'), isNotNull);
    expect(archive.findFile('word/styles.xml'), isNotNull);

    final document = archive.findFile('word/document.xml');
    expect(document, isNotNull);
    final xml = utf8.decode(document!.content);

    expect(xml, contains('2026-11-01'));
    expect(xml, contains('2026-11-02'));
    expect(xml, contains('A&amp;B &lt;测试&gt;'));
    expect(xml, contains('上午外景'));
    expect(xml, contains('下午婚礼'));

    expect(xml, isNot(contains('周日')));
    expect(xml, isNot(contains('周一')));
    expect(xml, isNot(contains('外景补拍')));
    expect(xml, isNot(contains('婚礼跟拍')));
    expect(xml, isNot(contains('共 ')));

    expect(xml.indexOf('2026-11-01') < xml.indexOf('2026-11-02'), isTrue);
  });

  test('每天之间有一个空行', () {
    final bytes = buildDailyLogDocx(
      reports: [
        _report(1, DateTime(2026, 11, 1), '一', '第一天的内容'),
        _report(2, DateTime(2026, 11, 2), '二', '第二天的内容'),
      ],
    );

    final xml = utf8.decode(
      ZipDecoder().decodeBytes(bytes).findFile('word/document.xml')!.content,
    );
    final between = xml.substring(
      xml.indexOf('2026-11-01'),
      xml.indexOf('2026-11-02'),
    );
    expect(
      between,
      contains('<w:p><w:pPr><w:spacing w:after="0"/></w:pPr></w:p>'),
    );
  });

  test('没有内容时只输出日期', () {
    final bytes = buildDailyLogDocx(
      reports: [_report(1, DateTime(2026, 11, 1), '只有标题', null)],
    );

    final xml = utf8.decode(
      ZipDecoder().decodeBytes(bytes).findFile('word/document.xml')!.content,
    );
    expect(xml, contains('2026-11-01'));
    expect(xml, isNot(contains('（无内容）')));
    expect(xml, isNot(contains('只有标题')));
  });
}
