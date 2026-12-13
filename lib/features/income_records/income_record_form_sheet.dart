import 'package:drift/drift.dart' show Value;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/database/database.dart';
import '../../core/format.dart';
import '../../core/widgets/app_confirm_sheet.dart';
import '../../core/widgets/app_form_sheet.dart';
import '../../core/widgets/date_picker_sheet.dart';
import '../../core/widgets/option_row.dart';
import '../../data/repositories/repository_providers.dart';

class IncomeRecordFormSheet extends ConsumerStatefulWidget {
  const IncomeRecordFormSheet({
    super.key,
    required this.projectId,
    this.record,
  });

  final int projectId;
  final IncomeRecord? record;

  @override
  ConsumerState<IncomeRecordFormSheet> createState() =>
      _IncomeRecordFormSheetState();
}

class _IncomeRecordFormSheetState extends ConsumerState<IncomeRecordFormSheet> {
  late DateTime _date = widget.record?.date ?? dayOf(DateTime.now());
  late final _amountController = TextEditingController(
    text: widget.record == null
        ? ''
        : (widget.record!.amount / 100).toStringAsFixed(2),
  );
  late final _eventController = TextEditingController(
    text: widget.record?.event ?? '',
  );
  late final _noteController = TextEditingController(
    text: widget.record?.note ?? '',
  );
  late bool _received = widget.record?.received ?? false;
  late DateTime _receivedDate =
      widget.record?.receivedDate ?? dayOf(DateTime.now());
  bool _saving = false;
  String? _error;

  bool get _editing => widget.record != null;

  @override
  void dispose() {
    _amountController.dispose();
    _eventController.dispose();
    _noteController.dispose();
    super.dispose();
  }

  Future<DateTime?> _pickDate(DateTime initial) => showDatePickerSheet(
    context,
    title: '选择日期',
    initial: initial,
    firstDate: DateTime(2020),
    lastDate: DateTime.now().add(const Duration(days: 365)),
  );

  Future<void> _save() async {
    final amount = parseYuanToCents(_amountController.text);
    if (amount == null || amount <= 0) {
      setState(() => _error = '请输入正确的金额');
      return;
    }

    setState(() {
      _saving = true;
      _error = null;
    });
    final event = _eventController.text.trim();
    final note = _noteController.text.trim();
    try {
      final repo = ref.read(incomeRecordRepositoryProvider);
      if (_editing) {
        await repo.update(
          widget.record!.copyWith(
            date: _date,
            amount: amount,
            event: Value(event.isEmpty ? null : event),
            note: Value(note.isEmpty ? null : note),
            received: _received,
            receivedDate: Value(_received ? _receivedDate : null),
          ),
        );
      } else {
        await repo.create(
          projectId: widget.projectId,
          date: _date,
          amount: amount,
          event: event.isEmpty ? null : event,
          note: note.isEmpty ? null : note,
        );
      }
      if (mounted) Navigator.of(context).pop();
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _error = '保存失败，请稍后重试';
      });
    }
  }

  Future<void> _delete() async {
    final confirmed = await showAppConfirmSheet(
      context,
      title: '删除收入记录',
      message: '删除这条收入记录？删除后不可恢复。',
      confirmLabel: '删除',
      destructive: true,
      icon: Icons.delete_outline,
      confirmKey: const Key('confirm_delete_income'),
    );
    if (!confirmed || !mounted) return;
    await ref.read(incomeRecordRepositoryProvider).delete(widget.record!.id);
    if (mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;

    return AppFormSheet(
      title: _editing ? '编辑收入' : '记一笔收入',
      onSave: _save,
      saving: _saving,
      error: _error,
      saveKey: const Key('income_save'),
      footer: _editing
          ? Padding(
              padding: const EdgeInsets.only(top: 4),
              child: TextButton(
                key: const Key('income_delete'),
                onPressed: _saving ? null : _delete,
                child: Text(
                  '删除记录',
                  style: TextStyle(color: scheme.error),
                ),
              ),
            )
          : null,
      children: [
        OptionRow(
          key: const Key('income_date'),
          label: '日期',
          value: formatDate(_date),
          onTap: _saving
              ? null
              : () async {
                  final picked = await _pickDate(_date);
                  if (picked != null) setState(() => _date = dayOf(picked));
                },
          trailingIcon: Icons.calendar_today_outlined,
        ),
        const SizedBox(height: 14),
        TextField(
          key: const Key('income_amount'),
          controller: _amountController,
          enabled: !_saving,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: const InputDecoration(labelText: '金额（元）'),
        ),
        const SizedBox(height: 14),
        TextField(
          key: const Key('income_event'),
          controller: _eventController,
          enabled: !_saving,
          decoration: const InputDecoration(labelText: '事件（选填）'),
        ),
        const SizedBox(height: 14),
        TextField(
          key: const Key('income_note'),
          controller: _noteController,
          enabled: !_saving,
          maxLines: 2,
          decoration: const InputDecoration(labelText: '备注（选填）'),
        ),
        if (_editing) ...[
          const SizedBox(height: 4),
          _ReceivedToggle(
            key: const Key('income_received'),
            value: _received,
            onChanged: _saving
                ? null
                : (value) => setState(() => _received = value),
          ),
          if (_received)
            OptionRow(
              key: const Key('income_received_date'),
              label: '结款日期',
              value: formatDate(_receivedDate),
              onTap: _saving
                  ? null
                  : () async {
                      final picked = await _pickDate(_receivedDate);
                      if (picked != null) {
                        setState(() => _receivedDate = dayOf(picked));
                      }
                    },
              trailingIcon: Icons.calendar_today_outlined,
            ),
        ],
      ],
    );
  }
}

class _ReceivedToggle extends StatelessWidget {
  const _ReceivedToggle({
    super.key,
    required this.value,
    required this.onChanged,
  });

  final bool value;
  final ValueChanged<bool>? onChanged;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final enabled = onChanged != null;

    return InkWell(
      borderRadius: BorderRadius.circular(10),
      onTap: enabled ? () => onChanged!(!value) : null,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Row(
          children: [
            const Expanded(
              child: Text('已结款', style: TextStyle(fontSize: 14)),
            ),
            AnimatedContainer(
              duration: const Duration(milliseconds: 160),
              width: 42,
              height: 26,
              padding: const EdgeInsets.all(3),
              decoration: BoxDecoration(
                color: value ? scheme.secondary : scheme.outline,
                borderRadius: BorderRadius.circular(13),
              ),
              child: AnimatedAlign(
                duration: const Duration(milliseconds: 160),
                curve: Curves.easeOut,
                alignment: value ? Alignment.centerRight : Alignment.centerLeft,
                child: Container(
                  width: 20,
                  height: 20,
                  decoration: BoxDecoration(
                    color: scheme.surface,
                    shape: BoxShape.circle,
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
