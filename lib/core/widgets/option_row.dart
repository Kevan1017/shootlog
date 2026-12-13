import 'package:flutter/material.dart';

import '../theme.dart';

/// 字段行：左侧灰标签、右侧值，整行可点；带 [onClear] 时右侧显示清除按钮。
class OptionRow extends StatelessWidget {
  const OptionRow({
    super.key,
    required this.label,
    required this.value,
    required this.onTap,
    this.placeholder = false,
    this.onClear,
    this.clearKey,
    this.trailingIcon = Icons.chevron_right,
  });

  final String label;
  final String value;
  final VoidCallback? onTap;
  final bool placeholder;
  final VoidCallback? onClear;
  final Key? clearKey;
  final IconData trailingIcon;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;

    return InkWell(
      borderRadius: BorderRadius.circular(AppRadius.field),
      onTap: onTap,
      child: Container(
        constraints: const BoxConstraints(minHeight: 48),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
        decoration: BoxDecoration(
          color: scheme.surface,
          borderRadius: BorderRadius.circular(AppRadius.field),
          border: Border.all(color: scheme.outline),
        ),
        child: Row(
          children: [
            Text(
              label,
              style: TextStyle(
                fontSize: 13,
                height: 1.3,
                color: scheme.onSurfaceVariant,
              ),
            ),
            const Spacer(),
            Text(
              value,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 14,
                height: 1.3,
                color: placeholder ? scheme.onSurfaceVariant : scheme.onSurface,
              ),
            ),
            if (onClear != null)
              Padding(
                padding: const EdgeInsets.only(left: 6),
                child: Tooltip(
                  message: '清除',
                  child: InkWell(
                    key: clearKey,
                    onTap: onClear,
                    customBorder: const CircleBorder(),
                    child: SizedBox(
                      width: 20,
                      height: 20,
                      child: Icon(
                        Icons.close,
                        size: 16,
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                ),
              )
            else ...[
              const SizedBox(width: 6),
              SizedBox(
                width: 20,
                height: 20,
                child: Center(
                  child: Icon(
                    trailingIcon,
                    size: 18,
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
