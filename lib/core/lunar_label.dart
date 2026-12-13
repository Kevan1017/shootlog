import 'package:lunar/lunar.dart';

class LunarDayLabel {
  const LunarDayLabel(this.text, {this.highlighted = false});

  final String text;
  final bool highlighted;
}

LunarDayLabel lunarDayLabel(DateTime date) {
  final key = '${date.year}-${date.month}-${date.day}';
  return _cache.putIfAbsent(key, () => _compute(date));
}

final _cache = <String, LunarDayLabel>{};

const _importantFestivals = {
  '春节',
  '元宵节',
  '清明节',
  '端午节',
  '七夕节',
  '中秋节',
  '重阳节',
  '腊八节',
  '除夕',
  '元旦',
  '劳动节',
  '国庆节',
};

LunarDayLabel _compute(DateTime date) {
  final lunar = Lunar.fromDate(date);
  final solar = Solar.fromDate(date);
  final festivals = <String>[
    ...lunar.getFestivals(),
    ...solar.getFestivals(),
  ];
  for (final festival in festivals) {
    if (_importantFestivals.contains(festival)) {
      return LunarDayLabel(festival, highlighted: true);
    }
  }

  final jieQi = lunar.getJieQi();
  if (jieQi == '清明') {
    return LunarDayLabel(jieQi, highlighted: true);
  }
  if (jieQi.isNotEmpty) {
    return LunarDayLabel(jieQi);
  }

  if (lunar.getDayInChinese() == '初一') {
    return LunarDayLabel('${lunar.getMonthInChinese()}月');
  }
  return LunarDayLabel(lunar.getDayInChinese());
}