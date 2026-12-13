import 'package:flutter/material.dart';

import 'app_loading.dart';
import 'sheet_handle.dart';

/// 底部表单弹层外壳：把手、标题、滚动区、错误提示、保存按钮。
class AppFormSheet extends StatelessWidget {
  const AppFormSheet({
    super.key,
    required this.title,
    required this.children,
    required this.onSave,
    required this.saving,
    this.error,
    this.saveKey,
    this.saveLabel = '保存',
    this.footer,
  });

  final String title;
  final List<Widget> children;
  final VoidCallback? onSave;
  final bool saving;
  final String? error;
  final Key? saveKey;
  final String saveLabel;

  /// 保存按钮下方的附加操作，例如删除。
  final Widget? footer;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;

    return Padding(
      padding: EdgeInsets.only(
        left: 16,
        right: 16,
        top: 10,
        bottom: MediaQuery.of(context).viewInsets.bottom + 16,
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const SheetHandle(),
            const SizedBox(height: 16),
            Text(
              title,
              style: const TextStyle(
                fontSize: 19,
                fontWeight: FontWeight.w500,
                letterSpacing: -0.2,
              ),
            ),
            const SizedBox(height: 16),
            ...children,
            if (error != null) ...[
              const SizedBox(height: 12),
              Text(
                error!,
                style: TextStyle(fontSize: 13, color: scheme.error),
              ),
            ],
            const SizedBox(height: 20),
            FilledButton(
              key: saveKey,
              onPressed: saving ? null : onSave,
              child: saving
                  ? AppSpinner(size: 20, color: scheme.onPrimary)
                  : Text(saveLabel),
            ),
            ?footer,
          ],
        ),
      ),
    );
  }
}
