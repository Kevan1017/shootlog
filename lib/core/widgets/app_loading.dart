import 'package:flutter/material.dart';

/// 统一规格的小转圈，用于按钮内或区块加载。
class AppSpinner extends StatelessWidget {
  const AppSpinner({super.key, this.size = 16, this.color});

  final double size;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: size,
      height: size,
      child: CircularProgressIndicator(strokeWidth: 2, color: color),
    );
  }
}

/// 整页阻塞遮罩，需放在 Stack 里使用。
class AppBlockingOverlay extends StatelessWidget {
  const AppBlockingOverlay({super.key, required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;

    return Positioned.fill(
      child: ColoredBox(
        color: scheme.surface.withValues(alpha: 0.72),
        child: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const AppSpinner(size: 22),
              const SizedBox(height: 12),
              Text(message, style: const TextStyle(fontSize: 13)),
            ],
          ),
        ),
      ),
    );
  }
}
