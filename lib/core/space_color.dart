import 'package:flutter/material.dart';

Color spaceColor(String hex, Brightness brightness) {
  final value = int.tryParse(hex.replaceFirst('#', ''), radix: 16);
  final base = value == null
      ? const Color(0xFF3B5BDB)
      : Color(0xFF000000 | value);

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
