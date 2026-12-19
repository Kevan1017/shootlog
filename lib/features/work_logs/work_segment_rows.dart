import 'package:flutter/material.dart';

import '../../core/format.dart';
import 'cross_night.dart';
import 'work_log_status_pill.dart';

/// 当天工时区：合计标题与逐段一行清单。
class WorkSegmentSection extends StatelessWidget {
  const WorkSegmentSection({super.key, required this.breakdown});

  final DayWorkBreakdown breakdown;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final tabular = const [FontFeature.tabularFigures()];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                '加班：共 ${formatHours(breakdown.totalMinutes)}',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w500,
                  color: scheme.onSurfaceVariant,
                  fontFeatures: tabular,
                ),
              ),
            ),
            if (breakdown.hasLogs)
              WorkLogStatusPill(
                key: const Key('work_segment_status'),
                submitted: breakdown.allSubmitted,
              ),
          ],
        ),
        if (breakdown.rows.isNotEmpty) ...[
          const SizedBox(height: 6),
          WorkSegmentRows(breakdown: breakdown),
        ],
      ],
    );
  }
}

/// 逐段一行清单，带圆点与日期。
class WorkSegmentRows extends StatelessWidget {
  const WorkSegmentRows({super.key, required this.breakdown});

  final DayWorkBreakdown breakdown;

  @override
  Widget build(BuildContext context) {
    if (breakdown.rows.isEmpty) return const SizedBox.shrink();
    final scheme = Theme.of(context).colorScheme;

    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: scheme.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: scheme.outlineVariant),
      ),
      child: Column(
        children: [
          for (var index = 0; index < breakdown.rows.length; index++)
            _SegmentRow(
              row: breakdown.rows[index],
              isLast: index == breakdown.rows.length - 1,
            ),
        ],
      ),
    );
  }
}

class _SegmentRow extends StatelessWidget {
  const _SegmentRow({required this.row, required this.isLast});

  final DayWorkRow row;
  final bool isLast;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final tabular = const [FontFeature.tabularFigures()];
    final dotColor = switch (row.kind) {
      DayWorkRowKind.normal => scheme.onSurfaceVariant.withValues(alpha: 0.45),
      DayWorkRowKind.crossNightStart => scheme.tertiary,
      DayWorkRowKind.crossNightEnd => scheme.secondary,
    };

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 9),
      decoration: BoxDecoration(
        border: isLast
            ? null
            : Border(bottom: BorderSide(color: scheme.outlineVariant)),
      ),
      child: Row(
        children: [
          Container(
            width: 7,
            height: 7,
            decoration: BoxDecoration(color: dotColor, shape: BoxShape.circle),
          ),
          const SizedBox(width: 8),
          SizedBox(
            width: 36,
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(
                '${row.date.month}/${row.date.day}',
                maxLines: 1,
                style: TextStyle(
                  fontSize: 11,
                  color: scheme.onSurfaceVariant,
                  fontFeatures: tabular,
                ),
              ),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              row.timeLabel,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w500,
                color: scheme.onSurface,
                fontFeatures: tabular,
              ),
            ),
          ),
          const SizedBox(width: 8),
          Text(
            formatHours(row.minutes),
            maxLines: 1,
            style: TextStyle(
              fontSize: 11.5,
              color: scheme.onSurfaceVariant,
              fontFeatures: tabular,
            ),
          ),
        ],
      ),
    );
  }
}
