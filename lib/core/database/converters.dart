import 'package:drift/drift.dart';

import 'enums.dart';

class ProjectStatusConverter extends TypeConverter<ProjectStatus, String> {
  const ProjectStatusConverter();

  @override
  ProjectStatus fromSql(String fromDb) => switch (fromDb) {
    'active' => ProjectStatus.active,
    'completed' => ProjectStatus.completed,
    'archived' => ProjectStatus.archived,
    _ => throw ArgumentError.value(fromDb, 'fromDb', '未知项目状态'),
  };

  @override
  String toSql(ProjectStatus value) => switch (value) {
    ProjectStatus.active => 'active',
    ProjectStatus.completed => 'completed',
    ProjectStatus.archived => 'archived',
  };
}

class SpaceKindConverter extends TypeConverter<SpaceKind, String> {
  const SpaceKindConverter();

  @override
  SpaceKind fromSql(String fromDb) => switch (fromDb) {
    'work' => SpaceKind.work,
    'personal' => SpaceKind.personal,
    _ => throw ArgumentError.value(fromDb, 'fromDb', '未知空间归属'),
  };

  @override
  String toSql(SpaceKind value) => switch (value) {
    SpaceKind.work => 'work',
    SpaceKind.personal => 'personal',
  };
}
