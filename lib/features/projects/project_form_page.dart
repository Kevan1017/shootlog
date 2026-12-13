import 'package:drift/drift.dart' show Value;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/database/database.dart';
import '../../core/format.dart';
import '../../core/labels.dart';
import '../../core/space_color.dart';
import '../../core/space_kind_icon.dart';
import '../../core/widgets/app_confirm_sheet.dart';
import '../../core/widgets/app_save_bar.dart';
import '../../core/widgets/app_section_label.dart';
import '../../core/widgets/choice_pill.dart';
import '../../core/widgets/date_picker_sheet.dart';
import '../../core/widgets/option_row.dart';
import '../../data/repositories/repository_providers.dart';
import '../spaces/space_management_page.dart';
import '../spaces/space_providers.dart';

class ProjectFormPage extends ConsumerStatefulWidget {
  const ProjectFormPage({
    super.key,
    this.project,
    this.initialSpaceId,
  });

  final Project? project;
  final int? initialSpaceId;

  @override
  ConsumerState<ProjectFormPage> createState() => _ProjectFormPageState();
}

class _ProjectFormPageState extends ConsumerState<ProjectFormPage> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _nameController;
  late final TextEditingController _clientController;
  late final TextEditingController _locationController;
  late final TextEditingController _amountController;
  late int? _spaceId;
  DateTime? _startDate;
  DateTime? _endDate;
  bool _saving = false;
  String? _error;

  bool get _editing => widget.project != null;

  @override
  void initState() {
    super.initState();
    final project = widget.project;
    _nameController = TextEditingController(text: project?.name ?? '');
    _clientController = TextEditingController(
      text: project?.clientName ?? '',
    );
    _locationController = TextEditingController(
      text: project?.location ?? '',
    );
    _amountController = TextEditingController(
      text: project?.contractAmount == null
          ? ''
          : (project!.contractAmount! / 100).toStringAsFixed(2),
    );
    _spaceId = project?.spaceId ?? widget.initialSpaceId;
    _startDate = project?.startDate;
    _endDate = project?.endDate;
  }

  @override
  void dispose() {
    _nameController.dispose();
    _clientController.dispose();
    _locationController.dispose();
    _amountController.dispose();
    super.dispose();
  }

  Future<DateTime?> _pickDate(
    DateTime initial, {
    DateTime? firstDate,
    required String title,
    String? invalidHint,
  }) => showDatePickerSheet(
    context,
    title: title,
    initial: initial,
    firstDate: firstDate ?? DateTime(2020),
    lastDate: DateTime.now().add(const Duration(days: 365 * 5)),
    invalidHint: invalidHint,
  );

  Future<void> _save() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    if (_spaceId == null) {
      setState(() => _error = '请选择空间');
      return;
    }

    final amountText = _amountController.text.trim();
    int? contractAmount;
    if (amountText.isNotEmpty) {
      contractAmount = parseYuanToCents(amountText);
      if (contractAmount == null) {
        setState(() => _error = '请输入正确的合同金额');
        return;
      }
    }

    if (_endDate != null) {
      if (_startDate == null) {
        setState(() => _error = '请先选择开始日期');
        return;
      }
      if (_endDate!.isBefore(_startDate!)) {
        setState(() => _error = '结束日期不能早于开始日期');
        return;
      }
    }

    if (_editing && _spaceId != widget.project!.spaceId) {
      final spaces = ref.read(spaceListProvider).value ?? const <Space>[];
      final original = _findSpace(spaces, widget.project!.spaceId);
      final target = _findSpace(spaces, _spaceId);
      if (original != null &&
          target != null &&
          original.kind != target.kind) {
        final confirmed = await showAppConfirmSheet(
          context,
          title: '切换空间归属',
          message: '项目会从「${spaceKindLabel(original.kind)}」空间移到'
              '「${spaceKindLabel(target.kind)}」空间。已有加班和收入记录不会删除，'
              '但项目详情只显示「${spaceKindLabel(target.kind)}」对应的记录。',
          confirmLabel: '继续保存',
          confirmKey: const Key('space_kind_confirm'),
          icon: Icons.swap_horiz,
        );
        if (!confirmed || !mounted) return;
      }
    }

    setState(() {
      _saving = true;
      _error = null;
    });
    final name = _nameController.text.trim();
    final clientName = _clientController.text.trim();
    final location = _locationController.text.trim();
    try {
      final repository = ref.read(projectRepositoryProvider);
      if (_editing) {
        await repository.update(
          widget.project!.copyWith(
            name: name,
            spaceId: _spaceId!,
            clientName: Value(clientName.isEmpty ? null : clientName),
            contractAmount: Value(contractAmount),
            startDate: Value(_startDate),
            endDate: Value(_endDate),
            location: Value(location.isEmpty ? null : location),
          ),
        );
      } else {
        await repository.create(
          name: name,
          spaceId: _spaceId!,
          clientName: clientName.isEmpty ? null : clientName,
          contractAmount: contractAmount,
          startDate: _startDate,
          endDate: _endDate,
          location: location.isEmpty ? null : location,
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

  Space? _findSpace(List<Space> spaces, int? id) {
    for (final space in spaces) {
      if (space.id == id) return space;
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final spaces = ref.watch(spaceListProvider).value ?? const <Space>[];

    return Scaffold(
      appBar: AppBar(title: Text(_editing ? '编辑项目' : '新建项目')),
      body: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
          children: [
            AppSectionLabel('基本信息'),
            const SizedBox(height: 10),
            TextFormField(
              key: const Key('project_name'),
              controller: _nameController,
              enabled: !_saving,
              textInputAction: TextInputAction.next,
              decoration: const InputDecoration(labelText: '项目名称'),
              validator: (value) => (value == null || value.trim().isEmpty)
                  ? '请输入项目名称'
                  : null,
            ),
            const SizedBox(height: 14),
            Text(
              '空间',
              style: TextStyle(fontSize: 12, color: scheme.onSurfaceVariant),
            ),
            const SizedBox(height: 8),
            if (spaces.isEmpty)
              _NoSpaceHint(
                onManage: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => const SpaceManagementPage(),
                  ),
                ),
              )
            else
              Wrap(
                key: const Key('project_space'),
                spacing: 8,
                runSpacing: 8,
                children: spaces
                    .map((space) => _spaceChip(space))
                    .toList(),
              ),
            const SizedBox(height: 14),
            TextFormField(
              key: const Key('project_client'),
              controller: _clientController,
              enabled: !_saving,
              textInputAction: TextInputAction.next,
              decoration: const InputDecoration(labelText: '客户名称（选填）'),
            ),
            const SizedBox(height: 24),
            AppSectionLabel('项目时间与地点'),
            const SizedBox(height: 10),
            OptionRow(
              key: const Key('project_start_date'),
              label: '开始日期',
              value: _startDate == null ? '未设置' : formatDate(_startDate!),
              placeholder: _startDate == null,
              trailingIcon: Icons.calendar_today_outlined,
              onTap: _saving
                  ? null
                  : () async {
                      final picked = await _pickDate(
                        _startDate ?? DateTime.now(),
                        title: '选择开始日期',
                      );
                      if (picked == null || !mounted) return;
                      setState(() {
                        _startDate = dayOf(picked);
                        if (_endDate != null &&
                            _endDate!.isBefore(_startDate!)) {
                          _endDate = null;
                        }
                      });
                    },
              onClear: _startDate == null || _saving
                  ? null
                  : () => setState(() {
                      _startDate = null;
                      _endDate = null;
                    }),
              clearKey: const Key('project_start_date_clear'),
            ),
            const SizedBox(height: 10),
            OptionRow(
              key: const Key('project_end_date'),
              label: '结束日期',
              value: _endDate != null
                  ? formatDate(_endDate!)
                  : _startDate == null
                      ? '先选择开始日期'
                      : '未设置',
              placeholder: _endDate == null,
              trailingIcon: Icons.calendar_today_outlined,
              onTap: _saving || _startDate == null
                  ? null
                  : () async {
                      final picked = await _pickDate(
                        _endDate ?? _startDate!,
                        firstDate: _startDate,
                        title: '选择结束日期',
                        invalidHint: '结束日期不能早于开始日期',
                      );
                      if (picked == null || !mounted) return;
                      setState(() => _endDate = dayOf(picked));
                    },
              onClear: _endDate == null || _saving
                  ? null
                  : () => setState(() => _endDate = null),
              clearKey: const Key('project_end_date_clear'),
            ),
            const SizedBox(height: 10),
            TextFormField(
              key: const Key('project_location'),
              controller: _locationController,
              enabled: !_saving,
              textInputAction: TextInputAction.next,
              decoration: const InputDecoration(labelText: '项目地点（选填）'),
            ),
            const SizedBox(height: 24),
            AppSectionLabel('合同'),
            const SizedBox(height: 10),
            TextFormField(
              key: const Key('project_amount'),
              controller: _amountController,
              enabled: !_saving,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              decoration: const InputDecoration(labelText: '合同金额（元，选填）'),
            ),
            if (_error != null) ...[
              const SizedBox(height: 16),
              Text(
                _error!,
                style: TextStyle(fontSize: 13, color: scheme.error),
              ),
            ],
          ],
        ),
      ),
      bottomNavigationBar: AppSaveBar(
        saveKey: const Key('project_save'),
        busy: _saving,
        onPressed: _save,
      ),
    );
  }

  Widget _spaceChip(Space space) {
    final selected = _spaceId == space.id;
    final accent = spaceColor(space.color, Theme.of(context).brightness);

    return ChoicePill(
      key: ValueKey('space_${space.id}'),
      label: space.name,
      selected: selected,
      accent: accent,
      leading: Icon(
        spaceKindIcon(space.kind),
        size: 13,
        color: selected ? onSpaceColor(accent) : accent,
      ),
      onTap: _saving ? null : () => setState(() => _spaceId = space.id),
    );
  }
}

class _NoSpaceHint extends StatelessWidget {
  const _NoSpaceHint({required this.onManage});

  final VoidCallback onManage;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;

    return Container(
      padding: const EdgeInsets.fromLTRB(14, 12, 8, 12),
      decoration: BoxDecoration(
        color: scheme.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: scheme.outline),
      ),
      child: Row(
        children: [
          Expanded(
            child: Text(
              '还没有空间，请先创建',
              style: TextStyle(fontSize: 13, color: scheme.onSurfaceVariant),
            ),
          ),
          TextButton(onPressed: onManage, child: const Text('去创建空间')),
        ],
      ),
    );
  }
}
