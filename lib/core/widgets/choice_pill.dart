import 'package:flutter/material.dart';

import '../space_color.dart';

/// 胶囊选择项：选中填充强调色，未选中描边留白。
class ChoicePill extends StatelessWidget {
  const ChoicePill({
    super.key,
    required this.label,
    required this.selected,
    required this.onTap,
    this.leading,
    this.accent,
  });

  final String label;
  final bool selected;
  final VoidCallback? onTap;

  /// 图标等前置内容，颜色由调用方决定。
  final Widget? leading;

  /// 不传时使用主题主色。
  final Color? accent;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final color = accent ?? scheme.primary;
    final selectedText = accent == null ? scheme.onPrimary : onSpaceColor(color);

    return Material(
      color: selected ? color : scheme.surface,
      shape: StadiumBorder(
        side: BorderSide(color: selected ? color : scheme.outline),
      ),
      child: InkWell(
        customBorder: const StadiumBorder(),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (leading != null) ...[leading!, const SizedBox(width: 5)],
              Text(
                label,
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w500,
                  color: selected ? selectedText : scheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
