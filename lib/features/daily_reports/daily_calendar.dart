import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../core/format.dart';
import '../../core/lunar_label.dart';
import '../../core/theme.dart';

const _weekdayLabels = ['一', '二', '三', '四', '五', '六', '日'];

Color _todoDotColor(Brightness brightness) => brightness == Brightness.dark
    ? const Color(0xFF6AD7C6)
    : const Color(0xFF168D7B);

class DailyCalendar extends StatefulWidget {
  const DailyCalendar({
    super.key,
    required this.initialMonth,
    required this.selected,
    required this.reportDates,
    required this.logDates,
    required this.todoDates,
    this.projectDates = const {},
    this.onMonthChanged,
    required this.summaryFor,
    required this.onSelect,
  });

  final DateTime initialMonth;
  final DateTime selected;
  final Set<DateTime> reportDates;
  final Set<DateTime> logDates;
  final Set<DateTime> todoDates;
  final Set<DateTime> projectDates;
  final ValueChanged<DateTime>? onMonthChanged;

  /// 按月份给出该月的摘要与工时分布。
  final ({String summary, String? detail}) Function(DateTime month) summaryFor;
  final ValueChanged<DateTime> onSelect;

  @override
  State<DailyCalendar> createState() => _DailyCalendarState();
}

class _DailyCalendarState extends State<DailyCalendar> {
  static const _anchorYear = 2000;
  static const _headerHeight = 78.0;

  late int _page;
  late final PageController _controller;

  @override
  void initState() {
    super.initState();
    _page = _pageOf(widget.initialMonth);
    _controller = PageController(initialPage: _page);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  int _pageOf(DateTime month) =>
      (month.year - _anchorYear) * 12 + month.month - 1;

  DateTime _monthOf(int page) =>
      DateTime(_anchorYear + page ~/ 12, page % 12 + 1, 1);

  DateTime _day(DateTime value) => DateTime(value.year, value.month, value.day);

  bool get _isCurrentMonth {
    final now = DateTime.now();
    final visible = _monthOf(_page);
    return visible.year == now.year && visible.month == now.month;
  }

  void _goToday() {
    final now = DateTime.now();
    _controller.animateToPage(
      _pageOf(DateTime(now.year, now.month, 1)),
      duration: const Duration(milliseconds: 260),
      curve: Curves.easeOutCubic,
    );
    widget.onSelect(_day(now));
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final visible = _monthOf(_page);
    final data = widget.summaryFor(visible);

    return LayoutBuilder(
      key: const Key('daily_calendar'),
      builder: (context, constraints) {
        final cell = constraints.maxWidth / 7;
        final rowHeight = math.max(cell, 58.0);
        return SizedBox(
          height: _headerHeight + rowHeight * 6,
          child: Column(
            children: [
              SizedBox(
                height: 24,
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        '${visible.year}年${visible.month}月',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.w600,
                          letterSpacing: -0.2,
                        ),
                      ),
                    ),
                    if (!_isCurrentMonth)
                      TextButton(
                        key: const Key('calendar_today'),
                        onPressed: _goToday,
                        style: TextButton.styleFrom(
                          minimumSize: Size.zero,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 2,
                          ),
                          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        ),
                        child: const Text('今天', style: TextStyle(fontSize: 12)),
                      ),
                  ],
                ),
              ),
              SizedBox(
                height: 21,
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        data.summary,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 12,
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    ),
                    _legendDot(context, scheme.secondary, '日志'),
                    const SizedBox(width: 6),
                    _legendDot(context, scheme.tertiary, '加班'),
                    const SizedBox(width: 6),
                    _legendDot(
                      context,
                      _todoDotColor(Theme.of(context).brightness),
                      '待办',
                    ),
                    const SizedBox(width: 6),
                    _legendBar(
                      context,
                      projectMarkColor(Theme.of(context).brightness),
                      '项目',
                    ),
                  ],
                ),
              ),
              SizedBox(
                height: 14,
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: Text(
                    data.detail ?? '',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 10,
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ),
              ),
              SizedBox(
                height: 14,
                child: Row(
                  children: [
                    for (final label in _weekdayLabels)
                      Expanded(
                        child: Center(
                          child: Text(
                            label,
                            style: TextStyle(
                              fontSize: 10,
                              letterSpacing: 1,
                              color: scheme.onSurfaceVariant,
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 2),
              Expanded(
                child: PageView.builder(
                  controller: _controller,
                  onPageChanged: (index) {
                    setState(() => _page = index);
                    widget.onMonthChanged?.call(_monthOf(index));
                  },
                  itemBuilder: (context, index) =>
                      _gridPage(context, _monthOf(index)),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _gridPage(BuildContext context, DateTime month) {
    final scheme = Theme.of(context).colorScheme;
    final today = _day(DateTime.now());
    final firstDay = DateTime(month.year, month.month, 1);
    final leading = firstDay.weekday - 1;
    final daysInMonth = DateTime(month.year, month.month + 1, 0).day;

    return ColoredBox(
      key: ValueKey('${month.year}-${month.month}'),
      color: scheme.surface,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final cell = constraints.maxWidth / 7;
          final rowHeight = math.max(cell, 58.0);
          return GridView.builder(
            padding: EdgeInsets.zero,
            physics: const NeverScrollableScrollPhysics(),
            itemCount: 42,
            gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 7,
              mainAxisExtent: rowHeight,
            ),
            itemBuilder: (context, index) {
              if (index < leading || index >= leading + daysInMonth) {
                return const SizedBox.shrink();
              }
              final day = DateTime(
                month.year,
                month.month,
                index - leading + 1,
              );
              return _dayCell(context, day, today);
            },
          );
        },
      ),
    );
  }

  Widget _dayCell(BuildContext context, DateTime day, DateTime today) {
    final scheme = Theme.of(context).colorScheme;
    final isSelected = day == _day(widget.selected);
    final isToday = day == today;
    final hasReport = widget.reportDates.contains(day);
    final hasHours = widget.logDates.contains(day);
    final hasTodo = widget.todoDates.contains(day);
    final hasProject = widget.projectDates.contains(day);
    final lunar = lunarDayLabel(day);
    final marks = <Widget>[
      if (hasReport)
        _dot(scheme.secondary, ValueKey('mark_report_${formatDate(day)}')),
      if (hasHours)
        _dot(scheme.tertiary, ValueKey('mark_hours_${formatDate(day)}')),
      if (hasTodo)
        _dot(
          _todoDotColor(Theme.of(context).brightness),
          ValueKey('mark_todo_${formatDate(day)}'),
        ),
      if (hasProject)
        _projectBar(
          ValueKey('mark_project_${formatDate(day)}'),
          projectMarkColor(Theme.of(context).brightness),
        ),
    ];

    return InkWell(
      key: ValueKey('day_${formatDate(day)}'),
      customBorder: const CircleBorder(),
      onTap: () => widget.onSelect(day),
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 28,
              height: 28,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: isSelected ? scheme.primary : Colors.transparent,
                shape: BoxShape.circle,
                border: isToday && !isSelected
                    ? Border.all(color: scheme.primary)
                    : null,
              ),
              child: Text(
                '${day.day}',
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: isToday || isSelected
                      ? FontWeight.w600
                      : FontWeight.w400,
                  color: isSelected ? scheme.onPrimary : scheme.onSurface,
                ),
              ),
            ),
            const SizedBox(height: 1),
            SizedBox(
              height: 11,
              child: Text(
                lunar.text,
                maxLines: 1,
                overflow: TextOverflow.clip,
                style: TextStyle(
                  fontSize: 8.5,
                  height: 1.2,
                  color: lunar.highlighted
                      ? scheme.error
                      : scheme.onSurfaceVariant,
                ),
              ),
            ),
            const SizedBox(height: 1),
            SizedBox(
              height: 16,
              child: Center(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      for (var i = 0; i < marks.length; i++) ...[
                        if (i > 0) const SizedBox(width: 2),
                        marks[i],
                      ],
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _dot(Color color, Key key) => Container(
    key: key,
    width: 4,
    height: 4,
    decoration: BoxDecoration(color: color, shape: BoxShape.circle),
  );

  Widget _projectBar(Key key, Color color) => Container(
    key: key,
    width: 8,
    height: 2.5,
    decoration: BoxDecoration(
      color: color,
      borderRadius: BorderRadius.circular(2),
    ),
  );

  Widget _legendDot(BuildContext context, Color color, String label) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Container(
        width: 5,
        height: 5,
        decoration: BoxDecoration(color: color, shape: BoxShape.circle),
      ),
      const SizedBox(width: 5),
      Text(
        label,
        style: TextStyle(
          fontSize: 10,
          color: Theme.of(context).colorScheme.onSurfaceVariant,
        ),
      ),
    ],
  );

  Widget _legendBar(BuildContext context, Color color, String label) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Container(
        width: 8,
        height: 2.5,
        decoration: BoxDecoration(
          color: color,
          borderRadius: BorderRadius.circular(2),
        ),
      ),
      const SizedBox(width: 5),
      Text(
        label,
        style: TextStyle(
          fontSize: 10,
          color: Theme.of(context).colorScheme.onSurfaceVariant,
        ),
      ),
    ],
  );
}
