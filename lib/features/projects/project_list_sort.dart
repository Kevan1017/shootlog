import '../../core/database/database.dart';

enum ProjectSort { recentActivity, startDate, contractAmount }

extension ProjectSortLabel on ProjectSort {
  String get label => switch (this) {
    ProjectSort.recentActivity => '最近有记录',
    ProjectSort.startDate => '开始日期',
    ProjectSort.contractAmount => '合同金额',
  };

  String get key => switch (this) {
    ProjectSort.recentActivity => 'recent',
    ProjectSort.startDate => 'start_date',
    ProjectSort.contractAmount => 'contract_amount',
  };
}

Map<int, DateTime> projectLastActivity(
  Iterable<Project> projects,
  Iterable<WorkLog> logs,
  Iterable<IncomeRecord> incomes,
) {
  final latest = <int, DateTime>{};
  void consider(int projectId, DateTime date) {
    final current = latest[projectId];
    if (current == null || date.isAfter(current)) latest[projectId] = date;
  }

  for (final log in logs) {
    consider(log.projectId, log.date);
  }
  for (final income in incomes) {
    consider(income.projectId, income.date);
  }
  return {
    for (final project in projects)
      project.id: latest[project.id] ?? project.createdAt,
  };
}

int compareByStartDate(Project a, Project b) {
  final aStart = a.startDate;
  final bStart = b.startDate;
  if (aStart != null && bStart != null) {
    final byStart = bStart.compareTo(aStart);
    if (byStart != 0) return byStart;
  } else if (aStart != null) {
    return -1;
  } else if (bStart != null) {
    return 1;
  }
  final byCreated = b.createdAt.compareTo(a.createdAt);
  return byCreated != 0 ? byCreated : b.id.compareTo(a.id);
}

int compareProjects(
  Project a,
  Project b, {
  required ProjectSort sort,
  required Map<int, DateTime> lastActivity,
}) {
  switch (sort) {
    case ProjectSort.recentActivity:
      final aTime = lastActivity[a.id] ?? a.createdAt;
      final bTime = lastActivity[b.id] ?? b.createdAt;
      final byActivity = bTime.compareTo(aTime);
      return byActivity != 0 ? byActivity : compareByStartDate(a, b);
    case ProjectSort.startDate:
      return compareByStartDate(a, b);
    case ProjectSort.contractAmount:
      final aAmount = a.contractAmount;
      final bAmount = b.contractAmount;
      if (aAmount != null && bAmount != null) {
        final byAmount = bAmount.compareTo(aAmount);
        if (byAmount != 0) return byAmount;
      } else if (aAmount != null) {
        return -1;
      } else if (bAmount != null) {
        return 1;
      }
      return compareByStartDate(a, b);
  }
}
