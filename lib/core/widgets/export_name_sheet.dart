import 'package:flutter/material.dart';

import 'app_form_sheet.dart';

/// 导出文档前填写名称的统一底部弹层。
class ExportNameSheet extends StatefulWidget {
  const ExportNameSheet({super.key, required this.initial});

  final String initial;

  @override
  State<ExportNameSheet> createState() => _ExportNameSheetState();
}

class _ExportNameSheetState extends State<ExportNameSheet> {
  late final _controller = TextEditingController(text: widget.initial);
  String? _error;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _submit() {
    final value = _controller.text.trim();
    if (value.isEmpty) {
      setState(() => _error = '请输入文档名称');
      return;
    }
    Navigator.of(context).pop(value);
  }

  @override
  Widget build(BuildContext context) {
    return AppFormSheet(
      title: '导出 Word',
      onSave: _submit,
      saving: false,
      error: _error,
      saveKey: const Key('export_confirm'),
      saveLabel: '导出',
      children: [
        TextField(
          key: const Key('export_name'),
          controller: _controller,
          autofocus: true,
          decoration: const InputDecoration(
            labelText: '文档名称',
            suffixText: '.docx',
          ),
          onSubmitted: (_) => _submit(),
        ),
      ],
    );
  }
}
