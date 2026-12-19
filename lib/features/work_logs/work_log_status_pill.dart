import 'package:flutter/material.dart';

/// 加班记录的钉钉提交状态胶囊：未提交为琥珀色，已提交为绿色。
class WorkLogStatusPill extends StatelessWidget {
  const WorkLogStatusPill({
    super.key,
    required this.submitted,
    this.onTap,
  });

  final bool submitted;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final face = _face(Theme.of(context).brightness);
    if (onTap == null) return face;

    final label = submitted ? '已提交' : '未提交';
    return Semantics(
      button: true,
      toggled: submitted,
      label: '钉钉提交状态：$label',
      hint: submitted ? '点击改为未提交' : '点击改为已提交',
      excludeSemantics: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 3, vertical: 5),
          child: face,
        ),
      ),
    );
  }

  Widget _face(Brightness brightness) {
    final palette = _palette(brightness);
    final label = submitted ? '已提交' : '未提交';

    return Container(
      height: 22,
      padding: const EdgeInsets.symmetric(horizontal: 8),
      decoration: BoxDecoration(
        color: palette.bg,
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: palette.border),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (submitted)
            Icon(Icons.check_rounded, size: 12, color: palette.fg)
          else
            Container(
              width: 6,
              height: 6,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: Border.all(color: palette.fg, width: 1.5),
              ),
            ),
          const SizedBox(width: 4),
          Text(
            label,
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w500,
              height: 1,
              color: palette.fg,
            ),
          ),
        ],
      ),
    );
  }

  _StatusPalette _palette(Brightness brightness) {
    if (brightness == Brightness.dark) {
      return submitted
          ? const _StatusPalette(
              bg: Color(0xFF16301F),
              border: Color(0xFF255A3B),
              fg: Color(0xFF6EE7A0),
            )
          : const _StatusPalette(
              bg: Color(0xFF3A2C12),
              border: Color(0xFF5C4619),
              fg: Color(0xFFF5C563),
            );
    }
    return submitted
        ? const _StatusPalette(
            bg: Color(0xFFDCFCE7),
            border: Color(0xFFB5E3C6),
            fg: Color(0xFF15803D),
          )
        : const _StatusPalette(
            bg: Color(0xFFFEF3C7),
            border: Color(0xFFF2D287),
            fg: Color(0xFF9A5808),
          );
  }
}

class _StatusPalette {
  const _StatusPalette({
    required this.bg,
    required this.border,
    required this.fg,
  });

  final Color bg;
  final Color border;
  final Color fg;
}
