import 'package:flutter/material.dart';

const _fallbackSpaceColor = Color(0xFF168D7B);

/// 库里已保存的旧色板值不改动，只在显示时映射到雾蓝晨光配色。
const _legacySpaceColors = <int, Color>{
  0x3B5BDB: _fallbackSpaceColor,
  0xB45309: Color(0xFFD9624A),
  0x0F766E: Color(0xFF1D3E4E),
  0xBE123C: Color(0xFFC65D77),
  0x475569: Color(0xFF58727C),
  0x6D28D9: Color(0xFF8D7BCB),
};

Color spaceColor(String hex, Brightness brightness) {
  final value = int.tryParse(hex.replaceFirst('#', ''), radix: 16);
  final base = value == null
      ? _fallbackSpaceColor
      : (_legacySpaceColors[value] ?? Color(0xFF000000 | value));

  if (brightness == Brightness.dark) {
    final hsl = HSLColor.fromColor(base);
    return hsl.withLightness(hsl.lightness.clamp(0.55, 0.72)).toColor();
  }
  return base;
}

Color onSpaceColor(Color color) =>
    ThemeData.estimateBrightnessForColor(color) == Brightness.dark
    ? Colors.white
    : Colors.black87;
