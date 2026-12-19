import 'package:flutter/material.dart';

import '../format.dart';
import 'sheet_handle.dart';

Future<DateTime?> showDatePickerSheet(
  BuildContext context, {
  required String title,
  required DateTime initial,
  required DateTime firstDate,
  required DateTime lastDate,
  String? invalidHint,
}) {
  return showModalBottomSheet<DateTime>(
    context: context,
    isScrollControlled: true,
    builder: (_) => DatePickerSheet(
      key: const Key('date_picker_sheet'),
      title: title,
      initial: initial,
      firstDate: firstDate,
      lastDate: lastDate,
      invalidHint: invalidHint,
    ),
  );
}

/// 日期选择：年 / 月 / 日三列滚轮，与时间选择器一致的手感。
class DatePickerSheet extends StatefulWidget {
  const DatePickerSheet({
    super.key,
    required this.title,
    required this.initial,
    required this.firstDate,
    required this.lastDate,
    this.invalidHint,
  });

  final String title;
  final DateTime initial;
  final DateTime firstDate;
  final DateTime lastDate;
  final String? invalidHint;

  @override
  State<DatePickerSheet> createState() => _DatePickerSheetState();
}

class _DatePickerSheetState extends State<DatePickerSheet> {
  static const _rowHeight = 42.0;
  static const _columnHeight = 200.0;

  // 与时间滚轮保持一致：大直径 + 弱透视，接近平面滚动。
  static const _diameterRatio = 40.0;
  static const _perspective = 0.001;

  late final DateTime _firstDate;
  late final DateTime _lastDate;
  late final FixedExtentScrollController _yearController;
  late final FixedExtentScrollController _monthController;
  late final FixedExtentScrollController _dayController;
  late int _year;
  late int _month;
  late int _day;

  @override
  void initState() {
    super.initState();
    _firstDate = dayOf(widget.firstDate);
    _lastDate = dayOf(widget.lastDate);
    var selected = dayOf(widget.initial);
    if (selected.isBefore(_firstDate)) selected = _firstDate;
    if (selected.isAfter(_lastDate)) selected = _lastDate;
    _year = selected.year;
    _month = selected.month;
    _day = selected.day;
    _yearController = FixedExtentScrollController(
      initialItem: _year - _firstDate.year,
    );
    _monthController = FixedExtentScrollController(initialItem: _month - 1);
    _dayController = FixedExtentScrollController(initialItem: _day - 1);
  }

  @override
  void dispose() {
    _yearController.dispose();
    _monthController.dispose();
    _dayController.dispose();
    super.dispose();
  }

  DateTime get _selected => DateTime(_year, _month, _day);

  int get _dayCount => DateTime(_year, _month + 1, 0).day;

  int get _yearCount => _lastDate.year - _firstDate.year + 1;

  bool get _isValid =>
      !_selected.isBefore(_firstDate) && !_selected.isAfter(_lastDate);

  bool get _canPickToday {
    final today = dayOf(DateTime.now());
    return !today.isBefore(_firstDate) && !today.isAfter(_lastDate);
  }

  void _jump(FixedExtentScrollController controller, int item) {
    if (!controller.hasClients) return;
    controller.animateToItem(
      item,
      duration: const Duration(milliseconds: 220),
      curve: Curves.easeOut,
    );
  }

  void _syncDayPage() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_dayController.hasClients) return;
      final page = _day - 1;
      if (_dayController.selectedItem != page) {
        _dayController.jumpToItem(page);
      }
    });
  }

  void _changeYear(int index) {
    if (index < 0 || index >= _yearCount) return;
    setState(() {
      _year = _firstDate.year + index;
      _day = _day.clamp(1, _dayCount);
    });
    _syncDayPage();
  }

  void _changeMonth(int index) {
    if (index < 0 || index >= 12) return;
    setState(() {
      _month = index + 1;
      _day = _day.clamp(1, _dayCount);
    });
    _syncDayPage();
  }

  void _pickToday() {
    final today = dayOf(DateTime.now());
    if (today.isBefore(_firstDate) || today.isAfter(_lastDate)) return;
    setState(() {
      _year = today.year;
      _month = today.month;
      _day = today.day;
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _jump(_yearController, _year - _firstDate.year);
      _jump(_monthController, _month - 1);
      _jump(_dayController, _day - 1);
    });
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;

    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 10, 20, 18),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const SheetHandle(),
            const SizedBox(height: 14),
            Row(
              children: [
                Expanded(
                  child: Text(
                    widget.title,
                    style: const TextStyle(
                      fontSize: 19,
                      fontWeight: FontWeight.w500,
                      letterSpacing: -0.2,
                    ),
                  ),
                ),
                if (_canPickToday)
                  TextButton(
                    key: const Key('date_picker_today'),
                    onPressed: _pickToday,
                    child: const Text('今天'),
                  ),
              ],
            ),
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              decoration: BoxDecoration(
                color: scheme.surface,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: scheme.outline),
              ),
              child: Row(
                children: [
                  Icon(
                    Icons.event_outlined,
                    size: 18,
                    color: scheme.secondary,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      '$_year年$_month月$_day日',
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ),
                  Text(
                    weekdayLabel(_selected),
                    style: TextStyle(
                      fontSize: 12,
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(flex: 4, child: _header('年', scheme)),
                const SizedBox(width: 6),
                Expanded(flex: 3, child: _header('月', scheme)),
                const SizedBox(width: 6),
                Expanded(flex: 3, child: _header('日', scheme)),
              ],
            ),
            const SizedBox(height: 2),
            SizedBox(
              height: _columnHeight,
              child: Stack(
                alignment: Alignment.center,
                children: [
                  Container(
                    height: _rowHeight,
                    decoration: BoxDecoration(
                      color: scheme.primary.withValues(alpha: 0.05),
                      borderRadius: BorderRadius.circular(10),
                    ),
                  ),
                  Row(
                    children: [
                      Expanded(flex: 4, child: _yearColumn()),
                      const SizedBox(width: 6),
                      Expanded(flex: 3, child: _monthColumn()),
                      const SizedBox(width: 6),
                      Expanded(flex: 3, child: _dayColumn()),
                    ],
                  ),
                ],
              ),
            ),
            if (!_isValid) ...[
              const SizedBox(height: 10),
              Text(
                widget.invalidHint ?? '请选择可选范围内的日期',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 12, color: scheme.error),
              ),
            ],
            const SizedBox(height: 14),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    key: const Key('date_picker_cancel'),
                    onPressed: () => Navigator.of(context).pop(),
                    child: const Text('取消'),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: FilledButton(
                    key: const Key('date_picker_confirm'),
                    onPressed: _isValid
                        ? () => Navigator.of(context).pop(_selected)
                        : null,
                    child: const Text('确定'),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _header(String text, ColorScheme scheme) {
    return Center(
      child: Text(
        text,
        style: TextStyle(
          fontSize: 11,
          letterSpacing: 0.8,
          color: scheme.onSurfaceVariant,
        ),
      ),
    );
  }

  Widget _yearColumn() {
    return ListWheelScrollView.useDelegate(
      key: const Key('date_picker_year_wheel'),
      controller: _yearController,
      physics: const FixedExtentScrollPhysics(),
      itemExtent: _rowHeight,
      diameterRatio: _diameterRatio,
      perspective: _perspective,
      squeeze: 1,
      useMagnifier: false,
      overAndUnderCenterOpacity: 1,
      onSelectedItemChanged: _changeYear,
      childDelegate: ListWheelChildBuilderDelegate(
        childCount: _yearCount,
        builder: (context, index) => _item(
          label: '${_firstDate.year + index}',
          selected: _firstDate.year + index == _year,
          onTap: () => _jump(_yearController, index),
        ),
      ),
    );
  }

  Widget _monthColumn() {
    return ListWheelScrollView.useDelegate(
      key: const Key('date_picker_month_wheel'),
      controller: _monthController,
      physics: const FixedExtentScrollPhysics(),
      itemExtent: _rowHeight,
      diameterRatio: _diameterRatio,
      perspective: _perspective,
      squeeze: 1,
      useMagnifier: false,
      overAndUnderCenterOpacity: 1,
      onSelectedItemChanged: _changeMonth,
      childDelegate: ListWheelChildBuilderDelegate(
        childCount: 12,
        builder: (context, index) => _item(
          label: twoDigits(index + 1),
          selected: index + 1 == _month,
          onTap: () => _jump(_monthController, index),
        ),
      ),
    );
  }

  Widget _dayColumn() {
    return ListWheelScrollView.useDelegate(
      key: const Key('date_picker_day_wheel'),
      controller: _dayController,
      physics: const FixedExtentScrollPhysics(),
      itemExtent: _rowHeight,
      diameterRatio: _diameterRatio,
      perspective: _perspective,
      squeeze: 1,
      useMagnifier: false,
      overAndUnderCenterOpacity: 1,
      onSelectedItemChanged: (index) {
        if (index < 0 || index >= _dayCount) return;
        setState(() => _day = index + 1);
      },
      childDelegate: ListWheelChildBuilderDelegate(
        childCount: _dayCount,
        builder: (context, index) => _item(
          label: twoDigits(index + 1),
          selected: index + 1 == _day,
          onTap: () => _jump(_dayController, index),
        ),
      ),
    );
  }

  Widget _item({
    required String label,
    required bool selected,
    required VoidCallback onTap,
  }) {
    final scheme = Theme.of(context).colorScheme;

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: SizedBox(
        height: _rowHeight,
        child: Center(
          child: Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: selected ? 15 : 13.5,
              fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
              color: selected
                  ? scheme.onSurface
                  : scheme.onSurfaceVariant.withValues(alpha: 0.6),
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ),
      ),
    );
  }
}
