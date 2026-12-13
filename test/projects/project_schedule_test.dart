import 'package:flutter_test/flutter_test.dart';
import 'package:shootlog/core/database/database.dart';
import 'package:shootlog/core/database/enums.dart';
import 'package:shootlog/features/projects/project_schedule.dart';

Project _project({
  required int id,
  DateTime? startDate,
  DateTime? endDate,
}) => Project(
  id: id,
  name: '项目$id',
  spaceId: 1,
  startDate: startDate,
  endDate: endDate,
  status: ProjectStatus.active,
  createdAt: DateTime(2026, 1, 1),
);

void main() {
  test('projectsOnDay 只返回排期内项目，并包含首尾日期', () {
    final projects = [
      _project(
        id: 1,
        startDate: DateTime(2026, 11, 1, 18, 30),
        endDate: DateTime(2026, 11, 3, 9),
      ),
      _project(id: 2),
      _project(
        id: 3,
        startDate: DateTime(2026, 11, 2),
        endDate: DateTime(2026, 11, 2),
      ),
    ];

    expect(
      projectsOnDay(projects, DateTime(2026, 10, 31, 23, 59)).map((p) => p.id),
      isEmpty,
    );
    expect(
      projectsOnDay(projects, DateTime(2026, 11, 1, 23, 59)).map((p) => p.id),
      [1],
    );
    expect(
      projectsOnDay(projects, DateTime(2026, 11, 2)).map((p) => p.id),
      [1, 3],
    );
    expect(
      projectsOnDay(projects, DateTime(2026, 11, 3, 20)).map((p) => p.id),
      [1],
    );
    expect(projectsOnDay(projects, DateTime(2026, 11, 4)), isEmpty);
  });

  test('projectScheduleDates 展开完整排期并忽略无开始日期项目', () {
    final projects = [
      _project(
        id: 1,
        startDate: DateTime(2026, 11, 1, 18),
        endDate: DateTime(2026, 11, 3, 9),
      ),
      _project(id: 2, startDate: DateTime(2026, 11, 5)),
      _project(id: 3),
    ];

    final dates = projectScheduleDates(projects);

    expect(dates, hasLength(4));
    expect(dates, contains(DateTime(2026, 11, 1)));
    expect(dates, contains(DateTime(2026, 11, 2)));
    expect(dates, contains(DateTime(2026, 11, 3)));
    expect(dates, contains(DateTime(2026, 11, 5)));
  });

  test('结束日期早于开始日期时按开始当天处理', () {
    final project = _project(
      id: 1,
      startDate: DateTime(2026, 11, 5),
      endDate: DateTime(2026, 11, 3),
    );

    expect(projectScheduleDates([project]), {DateTime(2026, 11, 5)});
    expect(projectsOnDay([project], DateTime(2026, 11, 5)), hasLength(1));
    expect(projectsOnDay([project], DateTime(2026, 11, 4)), isEmpty);
  });
}
