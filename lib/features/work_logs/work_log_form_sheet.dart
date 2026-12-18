import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/database/database.dart';
import '../../core/format.dart';
import '../../core/theme.dart';
import '../../core/widgets/app_form_sheet.dart';
import '../../core/widgets/app_loading.dart';
import '../../core/widgets/date_picker_sheet.dart';
import '../../core/widgets/option_row.dart';
import '../../core/widgets/time_picker_sheet.dart';
import '../../data/repositories/repository_providers.dart';
import '../../data/repositories/work_log_repository.dart';

/// 跨夜时结束早于开始，按次日计算；结果按 0.5 小时步长向下取整。
int? segmentAutoMinutes(int? start, int? end) {
  if (start == null || end == null || start == end) return null;
  final raw = end > start ? end - start : end + 24 * 60 - start;
  return raw ~/ 30 * 30;
}

/// 当前时间向下取整到 5 分钟，作为时间选择器的默认起点。
int _nowRoundedMinutes() {
  final now = DateTime.now();
  return (now.hour * 60 + now.minute) ~/ 5 * 5;
}

class WorkLogFormSheet extends ConsumerStatefulWidget {
  const WorkLogFormSheet({super.key, required this.projectId, this.log});

  final int projectId;
  final WorkLog? log;

  @override
  ConsumerState<WorkLogFormSheet> createState() => _WorkLogFormSheetState();
}

class _SegmentDraft {
  int? start;
  int? end;
  int? autoMinutes;
  bool edited = false;
  final TextEditingController controller = TextEditingController();

  void dispose() => controller.dispose();
}

class _WorkLogFormSheetState extends ConsumerState<WorkLogFormSheet> {
  static const _maxSegments = 5;

  late DateTime _date;
  late final TextEditingController _noteController;
  final List<_SegmentDraft> _segments = [_SegmentDraft()];
  bool _saving = false;
  bool _loading = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _date = widget.log?.date ?? dayOf(DateTime.now());
    _noteController = TextEditingController(text: widget.log?.note ?? '');
    if (widget.log != null) {
      _loading = true;
      _loadExistingSegments();
    }
  }

  Future<void> _loadExistingSegments() async {
    final existing = await ref
        .read(workLogRepositoryProvider)
        .getSegments(widget.log!.id);
    if (!mounted) return;
    setState(() {
      for (final draft in _segments) {
        draft.dispose();
      }
      _segments.clear();
      if (existing.isEmpty) {
        _segments.add(_SegmentDraft());
      } else {
        for (final segment in existing) {
          final draft = _SegmentDraft()
            ..start = segment.startMinute
            ..end = segment.endMinute
            ..autoMinutes = segment.autoMinutes
            ..edited = segment.minutes != segment.autoMinutes;
          draft.controller.text = formatHoursValue(segment.minutes);
          _segments.add(draft);
        }
      }
      _loading = false;
    });
  }

  @override
  void dispose() {
    for (final segment in _segments) {
      segment.dispose();
    }
    _noteController.dispose();
    super.dispose();
  }

  int get _totalMinutes => _segments.fold(
    0,
    (sum, segment) => sum + (parseHoursToMinutes(segment.controller.text) ?? 0),
  );

  Future<void> _pickDate() async {
    final picked = await showDatePickerSheet(
      context,
      title: '选择日期',
      initial: _date,
      firstDate: DateTime(2020),
      lastDate: DateTime.now().add(const Duration(days: 365)),
    );
    if (picked != null) {
      setState(() => _date = dayOf(picked));
    }
  }

  Future<void> _pickTime(_SegmentDraft segment, {required bool start}) async {
    final now = _nowRoundedMinutes();
    final initial = start
        ? segment.start ?? now
        : segment.end ?? ((segment.start ?? now) + 60) % (24 * 60);
    final picked = await showTimePickerSheet(
      context,
      title: start ? '选择开始时间' : '选择结束时间',
      initialMinutes: initial,
    );
    if (picked == null || !mounted) return;

    setState(() {
      if (start) {
        segment.start = picked;
      } else {
        segment.end = picked;
      }
      segment.autoMinutes = segmentAutoMinutes(segment.start, segment.end);
      if (!segment.edited && segment.autoMinutes != null) {
        segment.controller.text = formatHoursValue(segment.autoMinutes!);
      }
    });
  }

  void _addSegment() {
    if (_segments.length >= _maxSegments) return;
    setState(() => _segments.add(_SegmentDraft()));
  }

  void _removeSegment(_SegmentDraft segment) {
    if (_segments.length == 1) return;
    setState(() => _segments.remove(segment));
    segment.dispose();
  }

  Future<void> _save() async {
    if (_loading) return;
    if (_segments.isEmpty) {
      setState(() => _error = '请至少添加一个时间段');
      return;
    }

    final inputs = <WorkLogSegmentInput>[];
    for (final segment in _segments) {
      final minutes = parseHoursToMinutes(segment.controller.text);
      if (minutes == null) {
        setState(() => _error = '请填写每段加班时长');
        return;
      }
      if ((segment.start == null) != (segment.end == null)) {
        setState(() => _error = '开始和结束时间需要同时选择');
        return;
      }
      if (segment.start != null && segment.start == segment.end) {
        setState(() => _error = '开始和结束时间不能相同');
        return;
      }
      inputs.add(
        WorkLogSegmentInput(
          startMinute: segment.start,
          endMinute: segment.end,
          autoMinutes: segment.autoMinutes ?? 0,
          minutes: minutes,
        ),
      );
    }

    final note = _noteController.text.trim().isEmpty
        ? null
        : _noteController.text.trim();

    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final repository = ref.read(workLogRepositoryProvider);
      final log = widget.log;
      if (log == null) {
        await repository.createWithSegments(
          projectId: widget.projectId,
          date: _date,
          segments: inputs,
          note: note,
        );
      } else {
        await repository.updateWithSegments(
          workLogId: log.id,
          date: _date,
          segments: inputs,
          note: note,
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

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;

    return AppFormSheet(
      title: widget.log == null ? '记加班' : '编辑加班',
      onSave: _loading ? null : _save,
      saving: _saving,
      error: _error,
      saveKey: const Key('worklog_save'),
      children: [
        if (_loading) ...[
          const SizedBox(height: 40),
          const Center(child: AppSpinner(size: 22)),
          const SizedBox(height: 40),
        ] else ...[
          OptionRow(
          key: const Key('worklog_date'),
          label: '日期',
          value: formatDate(_date),
          onTap: _saving ? null : _pickDate,
          trailingIcon: Icons.calendar_today_outlined,
        ),
        const SizedBox(height: 14),
        for (var index = 0; index < _segments.length; index++) ...[
          _segmentCard(context, index),
          const SizedBox(height: 10),
        ],
        OutlinedButton.icon(
          key: const Key('worklog_add_segment'),
          onPressed: _saving || _segments.length >= _maxSegments
              ? null
              : _addSegment,
          icon: const Icon(Icons.add, size: 18),
          label: Text(
            _segments.length >= _maxSegments
                ? '最多 $_maxSegments 段'
                : '添加时间段',
          ),
        ),
        const SizedBox(height: 14),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
          decoration: BoxDecoration(
            color: scheme.secondaryContainer.withValues(alpha: 0.5),
            borderRadius: BorderRadius.circular(AppRadius.field),
          ),
          child: Row(
            children: [
              Text(
                '合计加班',
                style: TextStyle(
                  fontSize: 13,
                  color: scheme.onSurfaceVariant,
                ),
              ),
              const Spacer(),
              Text(
                formatHours(_totalMinutes),
                key: const Key('worklog_total'),
                style: const TextStyle(
                  fontSize: 19,
                  fontWeight: FontWeight.w600,
                  letterSpacing: -0.3,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        TextField(
          key: const Key('worklog_note'),
          controller: _noteController,
          enabled: !_saving,
          maxLines: 2,
          decoration: const InputDecoration(labelText: '备注（选填）'),
        ),
        ],
      ],
    );
  }

  Widget _segmentCard(BuildContext context, int index) {
    final scheme = Theme.of(context).colorScheme;
    final segment = _segments[index];

    String timeLabel(int? minutes) => minutes == null
        ? '未设置'
        : formatTime(DateTime(2000, 1, 1, minutes ~/ 60, minutes % 60));

    return Container(
      padding: const EdgeInsets.fromLTRB(10, 6, 10, 10),
      decoration: BoxDecoration(
        color: scheme.surface,
        borderRadius: BorderRadius.circular(AppRadius.field),
        border: Border.all(color: scheme.outline),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Text(
                '时间段 ${index + 1}',
                style: TextStyle(
                  fontSize: 10.5,
                  letterSpacing: 0.6,
                  color: scheme.onSurfaceVariant,
                ),
              ),
              const Spacer(),
              if (segment.autoMinutes != null)
                Text(
                  '自动 ${formatHours(segment.autoMinutes!)}',
                  style: TextStyle(
                    fontSize: 11,
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              if (_segments.length > 1) ...[
                const SizedBox(width: 8),
                Tooltip(
                  message: '删除这段',
                  child: InkWell(
                    key: Key('worklog_segment_remove_$index'),
                    onTap: _saving ? null : () => _removeSegment(segment),
                    customBorder: const CircleBorder(),
                    child: SizedBox(
                      width: 20,
                      height: 20,
                      child: Icon(
                        Icons.close,
                        size: 15,
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                ),
              ],
            ],
          ),
          const SizedBox(height: 6),
          Row(
            children: [
              _timeField(
                context,
                fieldKey: Key('worklog_segment_start_$index'),
                label: '开始',
                value: timeLabel(segment.start),
                placeholder: segment.start == null,
                onTap: _saving
                    ? null
                    : () => _pickTime(segment, start: true),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4),
                child: Text(
                  '–',
                  style: TextStyle(
                    fontSize: 12,
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ),
              _timeField(
                context,
                fieldKey: Key('worklog_segment_end_$index'),
                label: '结束',
                value: timeLabel(segment.end),
                placeholder: segment.end == null,
                onTap: _saving
                    ? null
                    : () => _pickTime(segment, start: false),
              ),
              const SizedBox(width: 8),
              SizedBox(
                width: 88,
                child: TextField(
                  key: Key('worklog_segment_minutes_$index'),
                  controller: segment.controller,
                  enabled: !_saving,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  textAlign: TextAlign.center,
                  decoration: const InputDecoration(
                    labelText: '时长',
                    suffixText: '小时',
                    isDense: true,
                    contentPadding: EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 10,
                    ),
                  ),
                  onChanged: (_) {
                    segment.edited = true;
                    setState(() {});
                  },
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _timeField(
    BuildContext context, {
    required Key fieldKey,
    required String label,
    required String value,
    required bool placeholder,
    required VoidCallback? onTap,
  }) {
    final scheme = Theme.of(context).colorScheme;

    return Expanded(
      child: InkWell(
        key: fieldKey,
        onTap: onTap,
        borderRadius: BorderRadius.circular(10),
        child: Container(
          height: 42,
          padding: const EdgeInsets.symmetric(horizontal: 6),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: scheme.surface,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: scheme.outline),
          ),
          child: Text(
            '$label $value',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 12,
              color: placeholder
                  ? scheme.onSurfaceVariant
                  : scheme.onSurface,
            ),
          ),
        ),
      ),
    );
  }
}
