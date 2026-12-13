import 'package:flutter/material.dart';

import 'database/enums.dart';

IconData spaceKindIcon(SpaceKind kind) => switch (kind) {
  SpaceKind.work => Icons.work_outline,
  SpaceKind.personal => Icons.person_outline,
};
