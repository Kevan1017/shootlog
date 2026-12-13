import 'package:flutter/material.dart';

import '../database/database.dart';
import '../space_color.dart';
import '../space_kind_icon.dart';

class SpaceTag extends StatelessWidget {
  const SpaceTag({super.key, required this.space});

  final Space space;

  @override
  Widget build(BuildContext context) {
    final color = spaceColor(space.color, Theme.of(context).brightness);

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(spaceKindIcon(space.kind), size: 12, color: color),
          const SizedBox(width: 4),
          Text(
            space.name,
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w500,
              color: color,
            ),
          ),
        ],
      ),
    );
  }
}
