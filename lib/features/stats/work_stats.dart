import '../../core/database/database.dart';
import '../../core/database/enums.dart';

enum WorkStatsSpaceFilter { all, work, personal }

class MonthlyWorkPoint {
  const MonthlyWorkPoint({required this.month, required this.minutes});

  /// 当月 1 日 00:00。
  final DateTime month;
  final int minutes;
}

class ProjectWorkSlice {
  const ProjectWorkSlice({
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

class WorkStatsData {
  const WorkStatsData({
    required this.selectedMonth,
    required this.monthlyTrend,
    required this.selectedMonthMinutes,
    required this.selectedMonthLogCount,
    required this.projectSlices,
  });

  final DateTime selectedMonth;
  final List<MonthlyWorkPoint> monthlyTrend;
  final int selectedMonthMinutes;
  final int selectedMonthLogCount;
  final List<ProjectWorkSlice> projectSlices;
}

/// 趋势固定展示截至所选月份的近 6 个月。
const workStatsTrendMonths = 6;

WorkStatsData buildWorkStats({
  required DateTime selectedMonth,
  required WorkStatsSpaceFilter filter,
  required List<WorkLog> logs,
  required List<Project> projects,
  required List<Space> spaces,
}) {
  final month = DateTime(selectedMonth.year, selectedMonth.month, 1);
  final projectById = {for (final project in projects) project.id: project};
  final spaceById = {for (final space in spaces) space.id: space};

  bool matches(WorkLog log) {
    if (filter == WorkStatsSpaceFilter.all) return true;
    final project = projectById[log.projectId];
    if (project == null) return false;
    final kind = spaceById[project.spaceId]?.kind;
    return switch (filter) {
      WorkStatsSpaceFilter.all => true,
      WorkStatsSpaceFilter.work => kind == SpaceKind.work,
      WorkStatsSpaceFilter.personal => kind == SpaceKind.personal,
    };
  }

  final filtered = logs.where(matches).toList();

  int sumMonth(int year, int monthValue) => filtered
      .where((log) => log.date.year == year && log.date.month == monthValue)
      .fold<int>(0, (sum, log) => sum + log.minutes);

  final trend = List<MonthlyWorkPoint>.generate(workStatsTrendMonths, (index) {
    final offset = workStatsTrendMonths - 1 - index;
    final pointMonth = DateTime(month.year, month.month - offset, 1);
    return MonthlyWorkPoint(
      month: pointMonth,
      minutes: sumMonth(pointMonth.year, pointMonth.month),
    );
  });

  final selectedLogs = filtered
      .where(
        (log) =>
            log.date.year == month.year && log.date.month == month.month,
      )
      .toList();
  final grouped = <int, ({int minutes, int count})>{};
  for (final log in selectedLogs) {
    final current = grouped[log.projectId];
    grouped[log.projectId] = (
      minutes: (current?.minutes ?? 0) + log.minutes,
      count: (current?.count ?? 0) + 1,
    );
  }
  final slices =
      grouped.entries.map((entry) {
        final project = projectById[entry.key];
        final kind = project == null
            ? SpaceKind.work
            : (spaceById[project.spaceId]?.kind ?? SpaceKind.work);
        return ProjectWorkSlice(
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

  return WorkStatsData(
    selectedMonth: month,
    monthlyTrend: trend,
    selectedMonthMinutes: selectedLogs.fold<int>(
      0,
      (sum, log) => sum + log.minutes,
    ),
    selectedMonthLogCount: selectedLogs.length,
    projectSlices: slices,
  );
}
