import 'package:flutter/material.dart';

import 'app_loading.dart';

/// 页面底部的主操作栏：固定底栏、满宽按钮、保存中显示 loading。
class AppSaveBar extends StatelessWidget {
  const AppSaveBar({
    super.key,
    required this.onPressed,
    required this.busy,
    this.label = '保存',
    this.saveKey,
  });

  final VoidCallback? onPressed;
  final bool busy;
  final String label;
  final Key? saveKey;

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      minimum: const EdgeInsets.fromLTRB(16, 8, 16, 16),
      child: FilledButton(
        key: saveKey,
        onPressed: busy ? null : onPressed,
        child: busy
            ? AppSpinner(
                size: 20,
                color: Theme.of(context).colorScheme.onPrimary,
              )
            : Text(label),
      ),
    );
  }
}
