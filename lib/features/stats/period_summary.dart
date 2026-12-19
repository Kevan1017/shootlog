import '../../core/database/database.dart';
import '../../core/database/enums.dart';
import '../../core/format.dart';
import '../../core/labels.dart';

enum PeriodKind { week, month }

class PeriodBounds {
  const PeriodBounds({
    required this.kind,
    required this.start,
    required this.end,
  });

  final PeriodKind kind;

  /// 周期第一天 00:00。
  final DateTime start;

  /// 周期最后一天 00:00。
  final DateTime end;

  factory PeriodBounds.week(DateTime day) {
    final normalized = dayOf(day);
    final start = DateTime(
      normalized.year,
      normalized.month,
      normalized.day - (normalized.weekday - 1),
    );
    return PeriodBounds(
      kind: PeriodKind.week,
      start: start,
      end: DateTime(start.year, start.month, start.day + 6),
    );
  }

  factory PeriodBounds.month(DateTime day) => PeriodBounds(
    kind: PeriodKind.month,
    start: DateTime(day.year, day.month, 1),
    end: DateTime(day.year, day.month + 1, 0),
  );

  factory PeriodBounds.of(PeriodKind kind, DateTime day) => switch (kind) {
    PeriodKind.week => PeriodBounds.week(day),
    PeriodKind.month => PeriodBounds.month(day),
  };

  String get key => '${kind.name}_${formatDate(start)}';

  String get label {
    if (kind == PeriodKind.month) return '${start.year}年${start.month}月';
    if (start.year == end.year) {
      return '${start.year}年${start.month}月${start.day}日–'
          '${end.month}月${end.day}日';
    }
    return '${formatDate(start)}–${formatDate(end)}';
  }

  String get reportTitle => '$label ${kind == PeriodKind.week ? '周报' : '月报'}';

  String get fileLabel => kind == PeriodKind.week
      ? '${start.year}年${start.month}月${start.day}日周报'
      : '${start.year}年${start.month}月月报';

  bool contains(DateTime value) {
    final day = dayOf(value);
    return !day.isBefore(start) && !day.isAfter(end);
  }

  PeriodBounds shift(int steps) {
    if (kind == PeriodKind.week) {
      return PeriodBounds.week(
        DateTime(start.year, start.month, start.day + steps * 7),
      );
    }
    return PeriodBounds.month(DateTime(start.year, start.month + steps, 1));
  }
}

class ProjectWorkTotal {
  const ProjectWorkTotal({
    required this.projectId,
    required this.projectName,
    required this.spaceKind,
    required this.minutes,
    required this.logCount,
  });

  final int projectId;
  final String projectName;
  final SpaceKind spaceKind;
  final int minutes;
  final int logCount;
}

class PeriodAggregate {
  const PeriodAggregate({
    required this.bounds,
    required this.reports,
    required this.workLogCount,
    required this.totalMinutes,
    required this.projectWork,
    required this.completedTodoCount,
    required this.incomeRecordCount,
    required this.incomeTotalCents,
    required this.incomeReceivedCents,
  });

  final PeriodBounds bounds;
  final List<DailyReport> reports;
  final int workLogCount;
  final int totalMinutes;
  final List<ProjectWorkTotal> projectWork;
  final int completedTodoCount;
  final int incomeRecordCount;
  final int incomeTotalCents;
  final int incomeReceivedCents;

  int get incomeUnreceivedCents => incomeTotalCents - incomeReceivedCents;
}

PeriodAggregate buildPeriodAggregate({
  required PeriodBounds bounds,
  required List<DailyReport> reports,
  required List<WorkLog> logs,
  required List<Project> projects,
  required List<Space> spaces,
  required List<IncomeRecord> incomes,
  required List<Todo> todos,
}) {
  final periodReports = reports.where((r) => bounds.contains(r.date)).toList()
    ..sort((a, b) => a.date.compareTo(b.date));
  final periodLogs = logs.where((l) => bounds.contains(l.date)).toList();
  final projectById = {for (final project in projects) project.id: project};
  final spaceById = {for (final space in spaces) space.id: space};

  final grouped = <int, ({int minutes, int count})>{};
  for (final log in periodLogs) {
    final current = grouped[log.projectId];
    grouped[log.projectId] = (
      minutes: (current?.minutes ?? 0) + log.minutes,
      count: (current?.count ?? 0) + 1,
    );
  }
  final projectWork =
      grouped.entries.map((entry) {
        final project = projectById[entry.key];
        final kind = project == null
            ? SpaceKind.work
            : (spaceById[project.spaceId]?.kind ?? SpaceKind.work);
        return ProjectWorkTotal(
          projectId: entry.key,
          projectName: project?.name ?? '未知项目',
          spaceKind: kind,
          minutes: entry.value.minutes,
          logCount: entry.value.count,
        );
      }).toList()..sort((a, b) {
        final byMinutes = b.minutes.compareTo(a.minutes);
        if (byMinutes != 0) return byMinutes;
        return a.projectName.compareTo(b.projectName);
      });

  final completedTodos = todos
      .where(
        (todo) =>
            todo.done &&
            todo.doneAt != null &&
            bounds.contains(todo.doneAt!),
      )
      .length;
  final periodIncomes = incomes
      .where((income) => bounds.contains(income.date))
      .toList();
  final incomeTotal = periodIncomes.fold<int>(
    0,
    (sum, income) => sum + income.amount,
  );
  final incomeReceived = periodIncomes
      .where((income) => income.received)
      .fold<int>(0, (sum, income) => sum + income.amount);

  return PeriodAggregate(
    bounds: bounds,
    reports: periodReports,
    workLogCount: periodLogs.length,
    totalMinutes: periodLogs.fold<int>(0, (sum, log) => sum + log.minutes),
    projectWork: projectWork,
    completedTodoCount: completedTodos,
    incomeRecordCount: periodIncomes.length,
    incomeTotalCents: incomeTotal,
    incomeReceivedCents: incomeReceived,
  );
}

String buildPeriodSummaryText(PeriodAggregate data) {
  final buffer = StringBuffer()
    ..writeln(data.bounds.reportTitle)
    ..writeln()
    ..writeln('【日报】共 ${data.reports.length} 篇');
  if (data.reports.isNotEmpty) {
    buffer.writeln(
      data.reports
          .map((report) => '${formatMonthDay(report.date)} ${report.title}')
          .join('；'),
    );
  }
  buffer
    ..writeln()
    ..writeln('【加班】共 ${formatHours(data.totalMinutes)}，${data.workLogCount} 条');
  if (data.projectWork.isEmpty) {
    buffer.writeln('本周期暂无加班记录');
  } else {
    for (final item in data.projectWork) {
      buffer.writeln(
        '- ${item.projectName}（${spaceKindLabel(item.spaceKind)}）：'
        '${formatHours(item.minutes)}，${item.logCount} 条',
      );
    }
  }
  buffer
    ..writeln()
    ..writeln('【待办】完成 ${data.completedTodoCount} 项')
    ..writeln()
    ..writeln(
      '【收入】共 ${data.incomeRecordCount} 笔，合计 '
      '${formatYuan(data.incomeTotalCents)}；已收 '
      '${formatYuan(data.incomeReceivedCents)}，未收 '
      '${formatYuan(data.incomeUnreceivedCents)}',
    );
  return buffer.toString().trimRight();
}
