import 'package:flutter/material.dart';

import '../format.dart';
import 'sheet_handle.dart';

Future<DateTime?> showDateTimePickerSheet(
  BuildContext context, {
  required DateTime initial,
}) {
  return showModalBottomSheet<DateTime>(
    context: context,
    isScrollControlled: true,
    builder: (_) => DateTimePickerSheet(
      key: const Key('date_time_picker'),
      initial: initial,
    ),
  );
}

/// 提醒时间选择：日期 / 时 / 分 三列平铺滚动，无透视、无放大。
class DateTimePickerSheet extends StatefulWidget {
  const DateTimePickerSheet({super.key, required this.initial});

  final DateTime initial;

  @override
  State<DateTimePickerSheet> createState() => _DateTimePickerSheetState();
}

class _DateTimePickerSheetState extends State<DateTimePickerSheet> {
  static const _rowHeight = 40.0;
  static const _columnHeight = 200.0;
  static const _viewportFraction = 0.2;

  late final DateTime _dayStart;
  late final int _dayCount;
  late int _dayIndex;
  late int _hour;
  late int _minute;
  late final PageController _dayController;
  late final PageController _hourController;
  late final PageController _minuteController;

  @override
  void initState() {
    super.initState();
    final today = dayOf(DateTime.now());
    final initialDay = dayOf(widget.initial);
    final windowEnd = today.add(const Duration(days: 366 * 5));
    final end = initialDay.isAfter(windowEnd)
        ? initialDay.add(const Duration(days: 30))
        : windowEnd;
    _dayStart = today;
    _dayCount = end.difference(today).inDays + 1;
    _dayIndex = initialDay.isBefore(today)
        ? 0
        : initialDay.difference(today).inDays;
    _hour = widget.initial.hour;
    _minute = widget.initial.minute;
    _dayController = PageController(
      viewportFraction: _viewportFraction,
      initialPage: _dayIndex,
    );
    _hourController = PageController(
      viewportFraction: _viewportFraction,
      initialPage: _hour,
    );
    _minuteController = PageController(
      viewportFraction: _viewportFraction,
      initialPage: _minute,
    );
  }

  @override
  void dispose() {
    _dayController.dispose();
    _hourController.dispose();
    _minuteController.dispose();
    super.dispose();
  }

  DateTime get _selectedDay => DateTime(
    _dayStart.year,
    _dayStart.month,
    _dayStart.day + _dayIndex,
  );

  void _jump(PageController controller, int page) {
    if (!controller.hasClients) return;
    controller.animateToPage(
      page,
      duration: const Duration(milliseconds: 220),
      curve: Curves.easeOut,
    );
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
            const Text(
              '设置提醒时间',
              style: TextStyle(
                fontSize: 19,
                fontWeight: FontWeight.w500,
                letterSpacing: -0.2,
              ),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(flex: 6, child: _header('日期', scheme)),
                const SizedBox(width: 6),
                Expanded(flex: 2, child: _header('时', scheme)),
                const SizedBox(width: 6),
                Expanded(flex: 2, child: _header('分', scheme)),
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
                      Expanded(flex: 6, child: _dayColumn()),
                      const SizedBox(width: 6),
                      Expanded(
                        flex: 2,
                        child: _numberColumn(
                          controller: _hourController,
                          count: 24,
                          active: _hour,
                          onChanged: (value) => setState(() => _hour = value),
                          onTap: (value) =>
                              _jump(_hourController, value),
                        ),
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        flex: 2,
                        child: _numberColumn(
                          controller: _minuteController,
                          count: 60,
                          active: _minute,
                          onChanged: (value) =>
                              setState(() => _minute = value),
                          onTap: (value) =>
                              _jump(_minuteController, value),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    key: const Key('picker_cancel'),
                    onPressed: () => Navigator.of(context).pop(),
                    child: const Text('取消'),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: FilledButton(
                    key: const Key('picker_confirm'),
                    onPressed: () => Navigator.of(context).pop(
                      DateTime(
                        _selectedDay.year,
                        _selectedDay.month,
                        _selectedDay.day,
                        _hour,
                        _minute,
                      ),
                    ),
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

  Widget _dayColumn() {
    return PageView.builder(
      scrollDirection: Axis.vertical,
      controller: _dayController,
      itemCount: _dayCount,
      onPageChanged: (index) => setState(() => _dayIndex = index),
      itemBuilder: (context, index) {
        final date = DateTime(
          _dayStart.year,
          _dayStart.month,
          _dayStart.day + index,
        );
        return _item(
          label:
              '${date.year}年${date.month}月${date.day}日 ${weekdayLabel(date)}',
          selected: index == _dayIndex,
          onTap: () => _jump(_dayController, index),
        );
      },
    );
  }

  Widget _numberColumn({
    required PageController controller,
    required int count,
    required int active,
    required ValueChanged<int> onChanged,
    required ValueChanged<int> onTap,
  }) {
    return PageView.builder(
      scrollDirection: Axis.vertical,
      controller: controller,
      itemCount: count,
      onPageChanged: onChanged,
      itemBuilder: (context, index) => _item(
        label: twoDigits(index),
        selected: index == active,
        onTap: () => onTap(index),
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
