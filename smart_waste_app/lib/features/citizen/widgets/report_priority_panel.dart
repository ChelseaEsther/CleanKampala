import 'package:flutter/material.dart';

import '../../../core/app_colors.dart';
import '../models/backend_report.dart';

class ReportPriorityPanel extends StatelessWidget {
  const ReportPriorityPanel({
    super.key,
    required this.report,
    required this.aiStatus,
    this.loading = false,
    this.loadError = false,
    this.onRetry,
  });

  final BackendReport? report;
  final String? aiStatus;
  final bool loading;
  final bool loadError;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    final severity = report?.severity;
    final level = report?.priorityLevel;
    final score = report?.priorityScore;
    final hasPriority = severity != null || level != null || score != null;
    final needsReview = aiStatus == 'needs_review';

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.mint.withValues(alpha: .58),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Collection priority',
            style: TextStyle(
              color: AppColors.forest,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 8),
          if (loading && !hasPriority)
            const Text(
              'Loading priority details…',
              style: TextStyle(color: AppColors.textMuted),
            )
          else if (hasPriority) ...[
            if (level != null)
              _PriorityValue(label: 'Priority level', value: level),
            if (severity != null)
              _PriorityValue(label: 'Severity', value: severity),
            if (score != null)
              _PriorityValue(label: 'Priority score', value: '$score'),
            if (needsReview) ...[
              const SizedBox(height: 7),
              const Text(
                'Human review is still required. AI analysis does not mean this report has been verified or assigned to a team.',
                style: TextStyle(color: AppColors.textMuted, height: 1.4),
              ),
            ],
          ] else
            Row(
              children: [
                Expanded(
                  child: Text(
                    loadError
                        ? 'Priority details could not be loaded. Check your connection and refresh.'
                        : needsReview
                        ? 'Priority is pending human review.'
                        : 'Priority details are not available yet.',
                    style: const TextStyle(
                      color: AppColors.textMuted,
                      height: 1.4,
                    ),
                  ),
                ),
                if (onRetry != null)
                  IconButton(
                    onPressed: onRetry,
                    tooltip: 'Refresh priority details',
                    icon: const Icon(Icons.refresh_rounded),
                  ),
              ],
            ),
        ],
      ),
    );
  }
}

class _PriorityValue extends StatelessWidget {
  const _PriorityValue({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 3),
    child: Row(
      children: [
        Expanded(
          child: Text(
            label,
            style: const TextStyle(color: AppColors.textMuted),
          ),
        ),
        Text(
          value,
          style: const TextStyle(
            color: AppColors.textPrimary,
            fontWeight: FontWeight.w800,
          ),
        ),
      ],
    ),
  );
}
