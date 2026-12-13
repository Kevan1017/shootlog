import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/database/database.dart';
import '../../core/format.dart';
import '../../core/theme.dart';
import '../../core/widgets/app_card.dart';
import '../../core/widgets/app_empty_state.dart';
import '../../core/widgets/app_loading.dart';
import '../../core/widgets/app_section_label.dart';
import '../../core/widgets/tap_card.dart';
import '../home/home_shortcuts.dart';
import '../projects/project_providers.dart';
import 'income_record_form_sheet.dart';
import 'income_record_providers.dart';

class IncomeRecordListView extends ConsumerWidget {
  const IncomeRecordListView({super.key});

  void _openRecord(BuildContext context, IncomeRecord record) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (_) => IncomeRecordFormSheet(
        projectId: record.projectId,
        record: record,
      ),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scheme = Theme.of(context).colorScheme;
    final incomesAsync = ref.watch(allIncomeRecordsProvider);
    final projects = ref.watch(projectListProvider).value ?? const <Project>[];
    final incomes = incomesAsync.value ?? const <IncomeRecord>[];
    final projectNames = {
      for (final project in projects) project.id: project.name,
    };
    final unreceivedOnly = ref.watch(incomeUnreceivedOnlyProvider);
    final visible = unreceivedOnly
        ? incomes.where((record) => !record.received).toList()
        : incomes;
    final total = incomes.fold(0, (sum, record) => sum + record.amount);
    final unreceived = incomes
        .where((record) => !record.received)
        .fold(0, (sum, record) => sum + record.amount);

    if (incomesAsync.isLoading && incomesAsync.value == null) {
      return const Center(child: AppSpinner(size: 22));
    }

    return ListView(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.lg,
        AppSpacing.xs,
        AppSpacing.lg,
        AppSpacing.xxl,
      ),
      children: [
        _OverviewCard(
          total: total,
          unreceived: unreceived,
        ),
        const SizedBox(height: 16),
        Row(
          children: [
            _FilterPill(
              key: const Key('income_filter_all'),
              label: '全部',
              selected: !unreceivedOnly,
              onTap: () => ref
                  .read(incomeUnreceivedOnlyProvider.notifier)
                  .setEnabled(false),
            ),
            const SizedBox(width: 8),
            _FilterPill(
              key: const Key('income_filter_unreceived'),
              label: '未结清',
              selected: unreceivedOnly,
              onTap: () => ref
                  .read(incomeUnreceivedOnlyProvider.notifier)
                  .setEnabled(true),
            ),
          ],
        ),
        const SizedBox(height: AppSpacing.md),
        if (incomesAsync.hasError && incomes.isEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 24),
            child: Center(
              child: Text(
                '收入记录加载失败',
                style: TextStyle(color: scheme.onSurfaceVariant),
              ),
            ),
          )
        else if (visible.isEmpty)
          AppEmptyState(
            topPadding: 48,
            icon: Icons.receipt_long_outlined,
            title: incomes.isEmpty ? '还没有收入记录' : '没有未结清的收入',
            hint: incomes.isEmpty ? '在个人项目的详情页记一笔收入' : null,
          )
        else
          ...visible.map(
            (record) => Padding(
              padding: const EdgeInsets.only(bottom: AppSpacing.md),
              child: _IncomeCard(
                record: record,
                projectName: projectNames[record.projectId] ?? '未知项目',
                onTap: () => _openRecord(context, record),
              ),
            ),
          ),
      ],
    );
  }
}

class _OverviewCard extends StatelessWidget {
  const _OverviewCard({
    required this.total,
    required this.unreceived,
  });

  final int total;
  final int unreceived;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;

    return AppCard(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.lg,
        AppSpacing.md,
        AppSpacing.lg,
        AppSpacing.md,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const AppSectionLabel('收入汇总'),
          const SizedBox(height: AppSpacing.md),
          Row(
            children: [
              Expanded(
                child: _SummaryValue(
                  key: const Key('income_summary_total'),
                  label: '累计收入',
                  value: formatYuan(total),
                ),
              ),
              Container(
                width: 1,
                height: 38,
                color: scheme.outline,
              ),
              const SizedBox(width: 16),
              Expanded(
                child: _SummaryValue(
                  key: const Key('income_summary_unreceived'),
                  label: '未结清',
                  value: formatYuan(unreceived),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _SummaryValue extends StatelessWidget {
  const _SummaryValue({
    super.key,
    required this.label,
    required this.value,
  });

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: TextStyle(
            fontSize: AppType.label,
            color: scheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          value,
          style: const TextStyle(
            fontSize: AppType.title,
            fontWeight: FontWeight.w600,
            letterSpacing: -0.4,
          ),
        ),
      ],
    );
  }
}

class _FilterPill extends StatelessWidget {
  const _FilterPill({
    super.key,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final accent = scheme.primary;

    return Material(
      color: selected ? accent : scheme.surface,
      shape: StadiumBorder(
        side: BorderSide(color: selected ? accent : scheme.outline),
      ),
      child: InkWell(
        customBorder: const StadiumBorder(),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
          child: Text(
            label,
            style: TextStyle(
              fontSize: AppType.caption,
              fontWeight: FontWeight.w500,
              color: selected ? scheme.onPrimary : scheme.onSurfaceVariant,
            ),
          ),
        ),
      ),
    );
  }
}

class _IncomeCard extends StatelessWidget {
  const _IncomeCard({
    required this.record,
    required this.projectName,
    required this.onTap,
  });

  final IncomeRecord record;
  final String projectName;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final meta = [
      formatDate(record.date),
      if (record.event != null && record.event!.isNotEmpty) record.event!,
      if (record.note != null && record.note!.isNotEmpty) record.note!,
    ].join(' · ');

    return TapCard(
      key: ValueKey('income_overview_${record.id}'),
      onTap: onTap,
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  projectName,
                  style: const TextStyle(
                    fontSize: AppType.body,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  meta,
                  style: TextStyle(
                    fontSize: 12,
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 10),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                formatYuan(record.amount),
                style: const TextStyle(
                  fontSize: AppType.body,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 3),
              Text(
                record.received ? '已结款' : '未结款',
                style: TextStyle(
                  fontSize: AppType.label,
                  color: record.received ? scheme.tertiary : scheme.error,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
