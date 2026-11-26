import 'package:flutter/material.dart';

import '../../../core/app_colors.dart';
import '../models/collection_task.dart';

class TaskPriorityBadge extends StatelessWidget {
  const TaskPriorityBadge({super.key, required this.level});

  final PriorityLevel level;

  @override
  Widget build(BuildContext context) {
    final (label, color, icon) = switch (level) {
      PriorityLevel.high => (
        'High',
        AppColors.high,
        Icons.priority_high_rounded,
      ),
      PriorityLevel.medium => (
        'Medium',
        AppColors.medium,
        Icons.remove_rounded,
      ),
      PriorityLevel.low => (
        'Low',
        AppColors.resolved,
        Icons.arrow_downward_rounded,
      ),
      PriorityLevel.unavailable => (
        'Priority unavailable',
        AppColors.textMuted,
        Icons.remove_circle_outline_rounded,
      ),
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: color.withValues(alpha: .10),
        borderRadius: BorderRadius.circular(30),
        border: Border.all(color: color.withValues(alpha: .24)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, color: color, size: 15),
          const SizedBox(width: 4),
          Text(
            label,
            style: TextStyle(
              color: color,
              fontSize: 12,
              fontWeight: FontWeight.w800,
            ),
          ),
        ],
      ),
    );
  }
}
