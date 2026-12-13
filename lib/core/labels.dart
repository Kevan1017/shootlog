import 'database/enums.dart';

String projectStatusLabel(ProjectStatus status) => switch (status) {
  ProjectStatus.active => '进行中',
  ProjectStatus.completed => '已完成',
  ProjectStatus.archived => '已归档',
};

String spaceKindLabel(SpaceKind kind) => switch (kind) {
  SpaceKind.work => '工作',
  SpaceKind.personal => '个人',
};
