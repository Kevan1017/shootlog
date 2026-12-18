import 'package:flutter/material.dart';

import '../format.dart';
import 'sheet_handle.dart';

Future<int?> showTimePickerSheet(
  BuildContext context, {
  required String title,
  required int initialMinutes,
}) {
  return showModalBottomSheet<int>(
    context: context,
    isScrollControlled: true,
    builder: (_) => TimePickerSheet(
      key: const Key('time_picker_sheet'),
      title: title,
      initialMinutes: initialMinutes,
    ),
  );
}

/// 时间选择：时 / 分两列无限循环滚轮，无曲面、无放大，可一直滑动。
/// 返回当天分钟数（0–1439）。
class TimePickerSheet extends StatefulWidget {
  const TimePickerSheet({
    super.key,
    required this.title,
    required this.initialMinutes,
  });

  final String title;
  final int initialMinutes;

  @override
  State<TimePickerSheet> createState() => _TimePickerSheetState();
}

class _TimePickerSheetState extends State<TimePickerSheet> {
  static const _rowHeight = 42.0;
  static const _columnHeight = 200.0;

  // 大直径 + 弱透视：接近平面滚动，只保留轻微滚轮层次。
  static const _diameterRatio = 40.0;
  static const _perspective = 0.001;

  late final FixedExtentScrollController _hourController;
  late final FixedExtentScrollController _minuteController;
  late int _hour;
  late int _minute;

  @override
  void initState() {
    super.initState();
    final initial = widget.initialMinutes.clamp(0, 24 * 60 - 1);
    _hour = initial ~/ 60;
    _minute = initial % 60;
    _hourController = FixedExtentScrollController(initialItem: _hour);
    _minuteController = FixedExtentScrollController(initialItem: _minute);
  }

  @override
  void dispose() {
    _hourController.dispose();
    _minuteController.dispose();
    super.dispose();
  }

  int get _selected => _hour * 60 + _minute;

  void _jump(FixedExtentScrollController controller, int item) {
    if (!controller.hasClients) return;
    controller.animateToItem(
      item,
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
            Text(
              widget.title,
              style: const TextStyle(
                fontSize: 19,
                fontWeight: FontWeight.w500,
                letterSpacing: -0.2,
              ),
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
                    Icons.schedule_outlined,
                    size: 18,
                    color: scheme.secondary,
                  ),
                  const SizedBox(width: 10),
                  Text(
                    '${twoDigits(_hour)}:${twoDigits(_minute)}',
                    key: const Key('time_picker_value'),
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w500,
                      fontFeatures: [FontFeature.tabularFigures()],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(child: _header('时', scheme)),
                const SizedBox(width: 6),
                Expanded(child: _header('分', scheme)),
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
                      Expanded(
                        child: _numberColumn(
                          key: const Key('time_picker_hour_wheel'),
                          controller: _hourController,
                          count: 24,
                          active: _hour,
                          onChanged: (value) =>
                              setState(() => _hour = value),
                        ),
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: _numberColumn(
                          key: const Key('time_picker_minute_wheel'),
                          controller: _minuteController,
                          count: 60,
                          active: _minute,
                          onChanged: (value) =>
                              setState(() => _minute = value),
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
                    key: const Key('time_picker_cancel'),
                    onPressed: () => Navigator.of(context).pop(),
                    child: const Text('取消'),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: FilledButton(
                    key: const Key('time_picker_confirm'),
                    onPressed: () => Navigator.of(context).pop(_selected),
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

  Widget _numberColumn({
    required Key key,
    required FixedExtentScrollController controller,
    required int count,
    required int active,
    required ValueChanged<int> onChanged,
  }) {
    return ListWheelScrollView.useDelegate(
      key: key,
      controller: controller,
      physics: const FixedExtentScrollPhysics(),
      itemExtent: _rowHeight,
      diameterRatio: _diameterRatio,
      perspective: _perspective,
      squeeze: 1,
      useMagnifier: false,
      overAndUnderCenterOpacity: 1,
      onSelectedItemChanged: (index) => onChanged(index % count),
      childDelegate: ListWheelChildBuilderDelegate(
        builder: (context, index) {
          final value = index % count;
          return _item(
            label: twoDigits(value),
            selected: value == active,
            onTap: () => _jump(controller, index),
          );
        },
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
