import 'package:flutter/material.dart';

import 'app_card.dart';

/// 可点击的卡片外壳：卡片造型 + 点击反馈，内容由调用方提供。
class TapCard extends StatelessWidget {
  const TapCard({
    super.key,
    required this.onTap,
    required this.child,
    this.padding = const EdgeInsets.fromLTRB(14, 12, 14, 12),
  });

  final VoidCallback onTap;
  final Widget child;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    return AppCard(onTap: onTap, padding: padding, child: child);
  }
}
