import 'package:flutter_test/flutter_test.dart';
import 'package:shootlog/core/database/database.dart';
import 'package:shootlog/data/repositories/daily_report_repository.dart';

import '../helpers/test_database.dart';

void main() {
  late AppDatabase db;
  late DailyReportRepository reports;

  setUp(() {
    db = openTestDatabase();
    reports = DailyReportRepository(db);
  });

  test('按天保存标题与内容，日期归一化', () async {
    await reports.save(
      date: DateTime(2026, 10, 31, 18, 20),
      title: '  外景补拍  ',
      content: '  两个镜头  ',
    );

    final all = await reports.getAll();
    expect(all, hasLength(1));
    expect(all.first.date, DateTime(2026, 10, 31));
    expect(all.first.title, '外景补拍');
    expect(all.first.content, '两个镜头');
  });

  test('同一天再次保存是更新而不是新增', () async {
    await reports.save(
      date: DateTime(2026, 10, 31),
      title: '第一版',
      content: '内容一',
    );
    await reports.save(
      date: DateTime(2026, 10, 31, 22),
      title: '第二版',
      content: '内容二',
    );

    final all = await reports.getAll();
    expect(all, hasLength(1));
    expect(all.first.title, '第二版');
    expect(all.first.content, '内容二');
  });

  test('内容为空时存 null', () async {
    await reports.save(date: DateTime(2026, 10, 31), title: '只有标题');

    expect((await reports.getAll()).first.content, isNull);
  });

  test('watchAll 在保存后推送', () async {
    final counts = <int>[];
    final sub = reports.watchAll().listen((list) => counts.add(list.length));
    await pumpEventQueue();

    await reports.save(date: DateTime(2026, 10, 31), title: '日报');
    await pumpEventQueue();

    expect(counts.first, 0);
    expect(counts.last, 1);
    await sub.cancel();
  });

  test('删除日报', () async {
    final id = await reports.save(
      date: DateTime(2026, 10, 31),
      title: '日报',
    );

    expect(await reports.deleteById(id), 1);
    expect(await reports.getAll(), isEmpty);
  });
}
