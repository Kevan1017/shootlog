import 'package:flutter_test/flutter_test.dart';
import 'package:shootlog/core/lunar_label.dart';

void main() {
  test('农历节日高亮显示', () {
    final spring = lunarDayLabel(DateTime(2026, 2, 17));
    expect(spring.text, '春节');
    expect(spring.highlighted, isTrue);

    final midAutumn = lunarDayLabel(DateTime(2026, 9, 25));
    expect(midAutumn.text, '中秋节');
    expect(midAutumn.highlighted, isTrue);
  });

  test('公历节日与节气也能识别', () {
    final nationalDay = lunarDayLabel(DateTime(2026, 10, 1));
    expect(nationalDay.text, '国庆节');
    expect(nationalDay.highlighted, isTrue);

    final qingMing = lunarDayLabel(DateTime(2026, 4, 5));
    expect(qingMing.text, '清明');
    expect(qingMing.highlighted, isTrue);
  });

  test('普通日期显示农历日', () {
    final normal = lunarDayLabel(DateTime(2026, 10, 30));
    expect(normal.text, '廿一');
    expect(normal.highlighted, isFalse);
  });

  test('冷门国际日不显示', () {
    final halloween = lunarDayLabel(DateTime(2026, 10, 31));
    expect(halloween.text, '廿二');
    expect(halloween.highlighted, isFalse);
  });
}
