import 'package:flutter/material.dart';

import 'sheet_handle.dart';

class AppMenuItem<T> {
  const AppMenuItem({
    required this.value,
    required this.label,
    required this.icon,
    this.destructive = false,
    this.key,
  });

  final T value;
  final String label;
  final IconData icon;
  final bool destructive;
  final Key? key;
}

/// 底部操作菜单，替代系统 PopupMenu。
Future<T?> showAppMenuSheet<T>(
  BuildContext context, {
  required List<AppMenuItem<T>> items,
  String? title,
}) {
  return showModalBottomSheet<T>(
    context: context,
    builder: (_) => _AppMenuSheet<T>(items: items, title: title),
  );
}

class _AppMenuSheet<T> extends StatelessWidget {
  const _AppMenuSheet({required this.items, this.title});

  final List<AppMenuItem<T>> items;
  final String? title;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;

    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 10, 16, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const SheetHandle(),
            if (title != null) ...[
              const SizedBox(height: 16),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4),
                child: Text(
                  title!,
                  style: const TextStyle(
                    fontSize: 19,
                    fontWeight: FontWeight.w500,
                    letterSpacing: -0.2,
                  ),
                ),
              ),
            ],
            const SizedBox(height: 10),
            for (final item in items)
              Material(
                color: Colors.transparent,
                child: InkWell(
                  key: item.key,
                  borderRadius: BorderRadius.circular(12),
                  onTap: () => Navigator.of(context).pop(item.value),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 14,
                    ),
                    child: Row(
                      children: [
                        Icon(
                          item.icon,
                          size: 20,
                          color: item.destructive
                              ? scheme.error
                              : scheme.onSurfaceVariant,
                        ),
                        const SizedBox(width: 12),
                        Text(
                          item.label,
                          style: TextStyle(
                            fontSize: 15,
                            color: item.destructive
                                ? scheme.error
                                : scheme.onSurface,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
