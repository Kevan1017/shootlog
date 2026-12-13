import 'package:flutter_test/flutter_test.dart';
import 'package:shootlog/features/todos/todo_labels.dart';

void main() {
  final now = DateTime(2026, 11, 2, 10);

  test('时间按远近显示：今天、明天、今年、跨年', () {
    expect(todoTimeLabel(DateTime(2026, 11, 2, 14, 30), now), '今天 14:30');
    expect(todoTimeLabel(DateTime(2026, 11, 3, 9), now), '明天 09:00');
    expect(todoTimeLabel(DateTime(2026, 11, 5, 14, 30), now), '11月5日 14:30');
    expect(
      todoTimeLabel(DateTime(2027, 1, 3, 9), now),
      '2027年1月3日 09:00',
    );
  });

  test('通知 payload 能解析出待办 id', () {
    expect(todoIdFromPayload(todoPayload(12)), 12);
    expect(todoIdFromPayload('other'), isNull);
    expect(todoIdFromPayload('todo:abc'), isNull);
    expect(todoIdFromPayload(null), isNull);
  });
}
