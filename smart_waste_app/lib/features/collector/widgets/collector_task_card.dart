import 'package:flutter/material.dart';

import '../../../core/app_colors.dart';
import '../../../core/date_format.dart';
import '../models/collection_task.dart';
import 'collector_task_photo.dart';
import 'task_priority_badge.dart';

class CollectorTaskCard extends StatelessWidget {
  const CollectorTaskCard({super.key, required this.task, required this.onTap});

  final CollectionTask task;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: EdgeInsets.zero,
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(20),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _TaskPhoto(path: task.originalPhotoPath),
              const SizedBox(width: 13),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: Text(
                            task.referenceCode,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: AppColors.textPrimary,
                              fontWeight: FontWeight.w800,
                              fontSize: 14,
                            ),
                          ),
                        ),
                        const SizedBox(width: 6),
                        TaskPriorityBadge(level: task.priorityLevel),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        const Icon(
                          Icons.location_on_outlined,
                          size: 16,
                          color: AppColors.forest,
                        ),
                        const SizedBox(width: 4),
                        Expanded(
                          child: Text(
                            task.placeName,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontWeight: FontWeight.w700,
                              color: AppColors.textPrimary,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Waste heap detected',
                      style: TextStyle(
                        color: AppColors.textMuted,
                        fontSize: 12,
                      ),
                    ),
                    const SizedBox(height: 9),
                    Wrap(
                      spacing: 10,
                      runSpacing: 5,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        _StatusLabel(status: task.reportStatus),
                        Text(
                          formatReportDate(task.reportedAt),
                          style: const TextStyle(
                            color: AppColors.textMuted,
                            fontSize: 11,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    const Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          'Open task',
                          style: TextStyle(
                            color: AppColors.forest,
                            fontSize: 12,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        SizedBox(width: 4),
                        Icon(
                          Icons.arrow_forward_rounded,
                          size: 15,
                          color: AppColors.forest,
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _TaskPhoto extends StatelessWidget {
  const _TaskPhoto({this.path});

  final String? path;

  @override
  Widget build(BuildContext context) => ClipRRect(
    borderRadius: BorderRadius.circular(13),
    child: CollectorTaskPhoto(path: path, width: 76, height: 76),
  );
}

class _StatusLabel extends StatelessWidget {
  const _StatusLabel({required this.status});

  final ReportStatus status;

  @override
  Widget build(BuildContext context) {
    final (label, icon) = switch (status) {
      ReportStatus.reported => ('Reported', Icons.assignment_outlined),
      ReportStatus.verified => ('Verified', Icons.verified_outlined),
      ReportStatus.assigned => ('Assigned', Icons.assignment_outlined),
      ReportStatus.inProgress => ('In progress', Icons.pending_actions_rounded),
      ReportStatus.collected => ('Collected', Icons.inventory_2_outlined),
      ReportStatus.resolved => ('Resolved', Icons.check_circle_outline_rounded),
      ReportStatus.rejected => ('Rejected', Icons.cancel_outlined),
    };
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 14, color: AppColors.forest),
        const SizedBox(width: 4),
        Text(
          label,
          style: const TextStyle(
            color: AppColors.forest,
            fontSize: 11,
            fontWeight: FontWeight.w700,
          ),
        ),
      ],
    );
  }
}
