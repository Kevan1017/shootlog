import '../../core/database/database.dart';
import '../../core/database/enums.dart';
import '../../core/format.dart';

class SearchFilters {
  const SearchFilters({
    this.from,
    this.to,
    this.spaceId,
    this.projectStatus,
  });

  final DateTime? from;
  final DateTime? to;
  final int? spaceId;
  final ProjectStatus? projectStatus;

  bool get isEmpty =>
      from == null &&
      to == null &&
      spaceId == null &&
      projectStatus == null;

  bool get isActive => !isEmpty;
}

class SearchResults {
  const SearchResults({
    required this.reports,
    required this.todos,
    required this.workLogs,
    required this.projects,
    required this.incomes,
  });

  final List<DailyReport> reports;
  final List<Todo> todos;
  final List<WorkLog> workLogs;
  final List<Project> projects;
  final List<IncomeRecord> incomes;

  int get total =>
      reports.length +
      todos.length +
      workLogs.length +
      projects.length +
      incomes.length;
}

bool _hit(String? value, String query) =>
    value != null && value.toLowerCase().contains(query);

bool _inDateRange(DateTime? date, DateTime? from, DateTime? to) {
  if (from == null && to == null) return true;
  if (date == null) return false;
  final day = dayOf(date);
  if (from != null && day.isBefore(dayOf(from))) return false;
  if (to != null && day.isAfter(dayOf(to))) return false;
  return true;
}

bool _projectMatches(Project? project, SearchFilters filters) {
  if (filters.spaceId != null && project?.spaceId != filters.spaceId) {
    return false;
  }
  if (filters.projectStatus != null &&
      project?.status != filters.projectStatus) {
    return false;
  }
  return true;
}

SearchResults searchRecords({
  required String query,
  required SearchFilters filters,
  required List<DailyReport> reports,
  required List<Todo> todos,
  required List<WorkLog> workLogs,
  required List<Project> projects,
  required List<IncomeRecord> incomes,
}) {
  final q = query.trim().toLowerCase();
  final projectById = {for (final project in projects) project.id: project};
  final filtersRequireProject =
      filters.spaceId != null || filters.projectStatus != null;

  final matchedReports = q.isEmpty
      ? const <DailyReport>[]
      : reports.where((report) {
          if (filtersRequireProject) return false;
          if (!_inDateRange(report.date, filters.from, filters.to)) {
            return false;
          }
          return _hit(report.title, q) || _hit(report.content, q);
        }).toList();

  final matchedTodos = q.isEmpty
      ? const <Todo>[]
      : todos.where((todo) {
          final project = projectById[todo.projectId];
          if (!_projectMatches(project, filters)) return false;
          if (filtersRequireProject && project == null) return false;
          if (!_inDateRange(todo.dueDate, filters.from, filters.to)) {
            return false;
          }
          return _hit(todo.title, q) || _hit(project?.name, q);
        }).toList();

  final matchedWorkLogs = q.isEmpty
      ? const <WorkLog>[]
      : workLogs.where((log) {
          final project = projectById[log.projectId];
          if (!_projectMatches(project, filters)) return false;
          if (filtersRequireProject && project == null) return false;
          if (!_inDateRange(log.date, filters.from, filters.to)) {
            return false;
          }
          return _hit(log.note, q) || _hit(project?.name, q);
        }).toList();

  final matchedProjects = q.isEmpty
      ? const <Project>[]
      : projects.where((project) {
          if (!_projectMatches(project, filters)) return false;
          final date = project.startDate ?? project.createdAt;
          if (!_inDateRange(date, filters.from, filters.to)) return false;
          return _hit(project.name, q) || _hit(project.clientName, q);
        }).toList();

  final matchedIncomes = q.isEmpty
      ? const <IncomeRecord>[]
      : incomes.where((record) {
          final project = projectById[record.projectId];
          if (!_projectMatches(project, filters)) return false;
          if (filtersRequireProject && project == null) return false;
          if (!_inDateRange(record.date, filters.from, filters.to)) {
            return false;
          }
          return _hit(record.event, q) ||
              _hit(record.note, q) ||
              _hit(project?.name, q);
        }).toList();

  return SearchResults(
    reports: matchedReports,
    todos: matchedTodos,
    workLogs: matchedWorkLogs,
    projects: matchedProjects,
    incomes: matchedIncomes,
  );
}
