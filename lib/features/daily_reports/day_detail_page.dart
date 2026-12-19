import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/database/database.dart';
import '../../core/format.dart';
import '../../core/widgets/app_confirm_sheet.dart';
import '../../core/widgets/app_loading.dart';
import '../../core/widgets/app_save_bar.dart';
import '../../core/widgets/app_toast.dart';
import '../../data/repositories/repository_providers.dart';
import '../ai/ai_providers.dart';
import '../ai/ai_report_service.dart';
import '../ai/ai_settings_page.dart';
import '../auth/auth_controller.dart';
import 'daily_report_providers.dart';

class DayDetailPage extends ConsumerStatefulWidget {
  const DayDetailPage({super.key, required this.date, this.readOnly = false});

  final DateTime date;
  final bool readOnly;

  @override
  ConsumerState<DayDetailPage> createState() => _DayDetailPageState();
}

class _DayDetailPageState extends ConsumerState<DayDetailPage> {
  late final DateTime _date = DateTime(
    widget.date.year,
    widget.date.month,
    widget.date.day,
  );
  final _title = TextEditingController();
  final _content = TextEditingController();
  final _keywords = TextEditingController();
  late bool _editing;
  bool _initialized = false;
  bool _saving = false;
  bool _generating = false;
  bool _aiExpanded = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _editing = !widget.readOnly;
  }

  @override
  void dispose() {
    _title.dispose();
    _content.dispose();
    _keywords.dispose();
    super.dispose();
  }

  Future<void> _generate() async {
    final service = ref.read(aiReportServiceProvider);
    if (service == null) {
      setState(() => _error = '请先在账户 → AI 设置里配置 API Key');
      return;
    }
    final keywords = _keywords.text.trim();
    if (keywords.isEmpty) {
      setState(() => _error = '请先填写关键词');
      return;
    }

    setState(() {
      _generating = true;
      _error = null;
    });
    try {
      final text = await service.generate(date: _date, keywords: keywords);
      if (!mounted) return;
      setState(() {
        _content.text = text;
        _generating = false;
      });
    } on AiException catch (e) {
      if (!mounted) return;
      setState(() {
        _generating = false;
        _error = e.message;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _generating = false;
        _error = '生成失败，请稍后重试';
      });
    }
  }

  Future<void> _delete() async {
    final confirmed = await showAppConfirmSheet(
      context,
      title: '删除当天日志',
      message: '删除这天的标题与内容？加班记录不受影响，5 秒内可在底部点击撤销恢复。',
      confirmLabel: '删除',
      destructive: true,
      icon: Icons.delete_outline,
      confirmKey: const Key('confirm_delete_daily'),
    );
    if (!confirmed || !mounted) return;
    final repository = ref.read(dailyReportRepositoryProvider);
    final report = await repository.findByDate(_date);
    if (report == null) {
      if (mounted) Navigator.of(context).pop();
      return;
    }
    await repository.deleteByDate(_date);
    if (!mounted) return;
    showAppToast(
      context,
      '已删除当天日志',
      actionLabel: '撤销',
      onAction: () => repository.restore(report),
    );
    Navigator.of(context).pop();
  }

  Future<void> _save() async {
    final title = _title.text.trim();
    if (title.isEmpty) {
      setState(() => _error = '请输入标题');
      return;
    }

    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await ref
          .read(dailyReportRepositoryProvider)
          .save(date: _date, title: title, content: _content.text);
      if (mounted) Navigator.of(context).pop();
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _error = '保存失败，请稍后重试';
      });
    }
  }

  Widget _readBody(ColorScheme scheme, DailyReport? report) {
    final title = report?.title.trim() ?? '';
    final content = report?.content?.trim() ?? '';

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
      children: [
        Text(
          title.isEmpty ? '未填写' : title,
          style: TextStyle(
            fontSize: 21,
            fontWeight: FontWeight.w500,
            letterSpacing: -0.3,
            color: title.isEmpty ? scheme.onSurfaceVariant : scheme.onSurface,
          ),
        ),
        const SizedBox(height: 12),
        Text(
          content.isEmpty ? '（无内容）' : content,
          style: TextStyle(
            fontSize: 14,
            height: 1.6,
            color: content.isEmpty ? scheme.onSurfaceVariant : scheme.onSurface,
          ),
        ),
        const SizedBox(height: 6),
        Align(
          alignment: Alignment.centerRight,
          child: Text(
            '共 ${_charCount(content)} 字',
            key: const Key('daily_char_count'),
            style: TextStyle(fontSize: 11, color: scheme.onSurfaceVariant),
          ),
        ),
      ],
    );
  }

  static int _charCount(String text) =>
      text.replaceAll(RegExp(r'\s'), '').characters.length;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final reportsAsync = ref.watch(dailyReportsProvider);
    final aiConfigured = ref.watch(aiReportServiceProvider) != null;
    final loggedIn =
        ref.watch(authControllerProvider).value?.authenticated ?? false;

    final reports = reportsAsync.value ?? const <DailyReport>[];
    DailyReport? report;
    for (final item in reports) {
      if (item.date.year == _date.year &&
          item.date.month == _date.month &&
          item.date.day == _date.day) {
        report = item;
        break;
      }
    }

    if (!_initialized && !reportsAsync.isLoading) {
      _initialized = true;
      _title.text = report?.title ?? '';
      _content.text = report?.content ?? '';
    }

    if (!_editing) {
      return Scaffold(
        appBar: AppBar(
          title: Text('${formatMonthDay(_date)} · ${weekdayLabel(_date)}'),
          actions: [
            IconButton(
              key: const Key('edit_daily'),
              tooltip: '编辑',
              onPressed: () => setState(() => _editing = true),
              icon: const Icon(Icons.edit_outlined),
            ),
            if (report != null)
              IconButton(
                key: const Key('delete_daily'),
                tooltip: '删除',
                onPressed: _delete,
                icon: const Icon(Icons.delete_outline),
              ),
          ],
        ),
        body: _readBody(scheme, report),
      );
    }

    return Scaffold(
      appBar: AppBar(
        title: Text('${formatMonthDay(_date)} · ${weekdayLabel(_date)}'),
        actions: [
          if (report != null)
            IconButton(
              key: const Key('delete_daily'),
              tooltip: '删除',
              onPressed: _saving ? null : _delete,
              icon: const Icon(Icons.delete_outline),
            ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
        children: [
          TextField(
            key: const Key('daily_title'),
            controller: _title,
            enabled: !_saving,
            textInputAction: TextInputAction.next,
            style: const TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.w500,
              letterSpacing: -0.2,
            ),
            decoration: const InputDecoration(labelText: '标题'),
          ),
          const SizedBox(height: 14),
          Container(
            padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
            decoration: BoxDecoration(
              color: scheme.surface,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: scheme.outline),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Text(
                      '正文',
                      style: TextStyle(
                        fontSize: 11,
                        letterSpacing: 1.2,
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                    const Spacer(),
                    InkWell(
                      key: const Key('daily_ai_toggle'),
                      borderRadius: BorderRadius.circular(8),
                      onTap: _saving
                          ? null
                          : () => setState(() => _aiExpanded = !_aiExpanded),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 5,
                        ),
                        decoration: BoxDecoration(
                          color: scheme.primaryContainer,
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              'AI 生成',
                              style: TextStyle(
                                fontSize: 11.5,
                                color: scheme.onPrimaryContainer,
                              ),
                            ),
                            const SizedBox(width: 3),
                            Icon(
                              _aiExpanded
                                  ? Icons.expand_less
                                  : Icons.expand_more,
                              size: 14,
                              color: scheme.onPrimaryContainer,
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
                if (_aiExpanded) ...[
                  const SizedBox(height: 12),
                  TextField(
                    key: const Key('daily_keywords'),
                    controller: _keywords,
                    enabled: !_saving && !_generating,
                    decoration: const InputDecoration(
                      labelText: '关键词',
                      hintText: '例如：外景、补拍两个镜头、收音有问题',
                    ),
                  ),
                  const SizedBox(height: 10),
                  if (!aiConfigured)
                    if (!loggedIn)
                      Text(
                        '登录后可配置 AI，也可以先手写日志',
                        style: TextStyle(
                          fontSize: 12,
                          color: scheme.onSurfaceVariant,
                        ),
                      )
                    else
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              '还没有配置 AI，可先手写日志',
                              style: TextStyle(
                                fontSize: 12,
                                color: scheme.onSurfaceVariant,
                              ),
                            ),
                          ),
                          TextButton(
                            key: const Key('daily_ai_settings'),
                            onPressed: () => Navigator.of(context).push(
                              MaterialPageRoute<void>(
                                builder: (_) => const AiSettingsPage(),
                              ),
                            ),
                            child: const Text('去配置'),
                          ),
                        ],
                      )
                  else
                    Align(
                      alignment: Alignment.centerRight,
                      child: FilledButton.tonal(
                        key: const Key('daily_generate'),
                        onPressed: _generating ? null : _generate,
                        child: _generating
                            ? const AppSpinner(size: 18)
                            : const Text('根据关键词生成'),
                      ),
                    ),
                ],
                const SizedBox(height: 8),
                TextField(
                  key: const Key('daily_content'),
                  controller: _content,
                  enabled: !_saving,
                  minLines: 12,
                  maxLines: null,
                  keyboardType: TextInputType.multiline,
                  style: const TextStyle(fontSize: 14.5, height: 1.7),
                  decoration: InputDecoration(
                    hintText: '内容（选填）',
                    hintStyle: TextStyle(
                      fontSize: 14.5,
                      color: scheme.onSurfaceVariant.withValues(alpha: 0.6),
                    ),
                    filled: false,
                    border: InputBorder.none,
                    enabledBorder: InputBorder.none,
                    focusedBorder: InputBorder.none,
                    contentPadding: EdgeInsets.zero,
                  ),
                ),
                Align(
                  alignment: Alignment.centerRight,
                  child: ValueListenableBuilder<TextEditingValue>(
                    valueListenable: _content,
                    builder: (context, value, _) => Text(
                      '共 ${_charCount(value.text)} 字',
                      key: const Key('daily_char_count'),
                      style: TextStyle(
                        fontSize: 11,
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
          if (_error != null) ...[
            const SizedBox(height: 14),
            Text(_error!, style: TextStyle(fontSize: 13, color: scheme.error)),
          ],
        ],
      ),
      bottomNavigationBar: AppSaveBar(
        saveKey: const Key('daily_save'),
        busy: _saving,
        onPressed: _save,
      ),
    );
  }
}
