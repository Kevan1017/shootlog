import '../../core/database/database.dart';
import '../../core/format.dart';

/// 返回某天处于排期内的项目，按项目开始日期、项目 ID 排序。
List<Project> projectsOnDay(Iterable<Project> projects, DateTime day) {
  final target = dayOf(day);
  final result = <Project>[];
  for (final project in projects) {
    final start = project.startDate;
    if (start == null) continue;
    final startDay = dayOf(start);
    final endDay = _scheduleEnd(project, startDay);
    if (!target.isBefore(startDay) && !target.isAfter(endDay)) {
      result.add(project);
    }
  }
  result.sort((a, b) {
    final byStart = dayOf(a.startDate!).compareTo(dayOf(b.startDate!));
    return byStart != 0 ? byStart : a.id.compareTo(b.id);
  });
  return result;
}

/// 返回全部项目排期覆盖的日期，包含开始和结束当天。
Set<DateTime> projectScheduleDates(Iterable<Project> projects) {
  final dates = <DateTime>{};
  for (final project in projects) {
    final start = project.startDate;
    if (start == null) continue;
    var day = dayOf(start);
    final endDay = _scheduleEnd(project, day);
    while (!day.isAfter(endDay)) {
      dates.add(day);
      day = DateTime(day.year, day.month, day.day + 1);
    }
  }
  return dates;
}

DateTime _scheduleEnd(Project project, DateTime startDay) {
  final endDay = dayOf(project.endDate ?? startDay);
  return endDay.isBefore(startDay) ? startDay : endDay;
}
