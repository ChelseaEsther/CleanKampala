import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/app_colors.dart';
import '../../../core/date_format.dart';
import '../models/available_report.dart';
import '../models/collection_task.dart';
import '../providers/collector_providers.dart';
import 'collector_task_photo.dart';
import 'task_priority_badge.dart';

class AvailableReportsSection extends ConsumerWidget {
  const AvailableReportsSection({super.key, required this.onClaimed});

  final ValueChanged<CollectionTask> onClaimed;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final reportsAsync = ref.watch(availableReportsProvider);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            const Expanded(
              child: Text(
                'Unassigned Citizen reports',
                style: TextStyle(
                  color: AppColors.textPrimary,
                  fontSize: 17,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
            IconButton(
              tooltip: 'Refresh available reports',
              onPressed: () => ref.invalidate(availableReportsProvider),
              icon: const Icon(Icons.refresh_rounded),
            ),
          ],
        ),
        const SizedBox(height: 4),
        const Text(
          'Terminal AI reports are shared with active Collection Teams. Claiming accepts responsibility for field inspection; it does not verify the report.',
          style: TextStyle(color: AppColors.textMuted, height: 1.4),
        ),
        const SizedBox(height: 12),
        reportsAsync.when(
          loading: () => const Center(
            child: Padding(
              padding: EdgeInsets.all(18),
              child: CircularProgressIndicator(color: AppColors.forest),
            ),
          ),
          error: (error, stack) => _QueueMessage(
            icon: Icons.cloud_off_outlined,
            message: 'Available reports could not be loaded.',
            action: TextButton.icon(
              onPressed: () => ref.invalidate(availableReportsProvider),
              icon: const Icon(Icons.refresh_rounded),
              label: const Text('Try again'),
            ),
          ),
          data: (reports) {
            if (reports.isEmpty) {
              return const _QueueMessage(
                icon: Icons.inbox_outlined,
                message: 'There are no unassigned reports right now.',
              );
            }
            final preview = reports.take(5).toList(growable: false);
            return Column(
              children: [
                for (final report in preview) ...[
                  _AvailableReportCard(
                    report: report,
                    onTap: () => _openDetails(context, report),
                  ),
                  const SizedBox(height: 10),
                ],
                if (reports.length > preview.length)
                  Align(
                    alignment: Alignment.centerRight,
                    child: TextButton.icon(
                      onPressed: () => _openQueue(context, reports),
                      icon: const Icon(Icons.list_alt_rounded),
                      label: Text('View all ${reports.length} reports'),
                    ),
                  ),
              ],
            );
          },
        ),
      ],
    );
  }

  Future<void> _openQueue(
    BuildContext context,
    List<AvailableReport> reports,
  ) async {
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => Dialog(
        child: SizedBox(
          width: 520,
          height: MediaQuery.sizeOf(context).height * .78,
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 16, 8, 8),
                child: Row(
                  children: [
                    const Expanded(
                      child: Text(
                        'Unassigned reports',
                        style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                    IconButton(
                      tooltip: 'Close',
                      onPressed: () => Navigator.pop(dialogContext),
                      icon: const Icon(Icons.close_rounded),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: ListView.separated(
                  padding: const EdgeInsets.all(16),
                  itemCount: reports.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 10),
                  itemBuilder: (context, index) => _AvailableReportCard(
                    report: reports[index],
                    onTap: () => _openDetails(
                      context,
                      reports[index],
                      closeQueueOnClaim: true,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _openDetails(
    BuildContext context,
    AvailableReport report, {
    bool closeQueueOnClaim = false,
  }) async {
    final claimed = await showDialog<CollectionTask>(
      context: context,
      builder: (_) => _AvailableReportDetails(report: report),
    );
    if (claimed != null) {
      if (closeQueueOnClaim && context.mounted) Navigator.of(context).pop();
      onClaimed(claimed);
    }
  }
}

class _AvailableReportCard extends StatelessWidget {
  const _AvailableReportCard({required this.report, required this.onTap});

  final AvailableReport report;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Card(
    margin: EdgeInsets.zero,
    clipBehavior: Clip.antiAlias,
    child: InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(12),
              child: CollectorTaskPhoto(
                path: report.originalPhotoPath,
                width: 68,
                height: 68,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          report.referenceCode,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: AppColors.forest,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                      const SizedBox(width: 5),
                      TaskPriorityBadge(level: report.priorityLevel),
                    ],
                  ),
                  const SizedBox(height: 5),
                  Text(
                    report.locationLabel,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 12.5),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    '${formatReportDate(report.reportedAt)} · ${report.fieldVerificationRequired ? 'Field verification required' : 'Field verification status unavailable'}',
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: AppColors.textMuted,
                      fontSize: 11,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    report.claimable
                        ? 'Unassigned · Ready to claim'
                        : 'Unassigned · ${_claimBlockLabel(report.claimBlockReason)}',
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: report.claimable
                          ? AppColors.forest
                          : AppColors.textMuted,
                      fontWeight: FontWeight.w700,
                      fontSize: 11,
                    ),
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

class _AvailableReportDetails extends ConsumerStatefulWidget {
  const _AvailableReportDetails({required this.report});

  final AvailableReport report;

  @override
  ConsumerState<_AvailableReportDetails> createState() =>
      _AvailableReportDetailsState();
}

class _AvailableReportDetailsState
    extends ConsumerState<_AvailableReportDetails> {
  bool _claiming = false;
  String? _claimError;

  Future<void> _claim() async {
    if (_claiming || !widget.report.claimable) return;
    setState(() {
      _claiming = true;
      _claimError = null;
    });
    try {
      final task = await ref
          .read(taskRepositoryProvider)
          .claimReport(widget.report.id);
      ref.invalidate(availableReportsProvider);
      ref.invalidate(myAssignedTasksProvider);
      ref.invalidate(mapTasksProvider);
      ref.invalidate(collectionHistoryProvider);
      if (mounted) Navigator.of(context).pop(task);
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _claiming = false;
        _claimError = error.toString();
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final report = widget.report;
    return AlertDialog(
      title: Text(report.referenceCode),
      content: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * .62,
        ),
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(14),
                child: CollectorTaskPhoto(
                  path: report.originalPhotoPath,
                  width: double.infinity,
                  height: 190,
                ),
              ),
              const SizedBox(height: 14),
              _Detail(label: 'Location', value: report.locationLabel),
              _Detail(
                label: 'Coordinates',
                value:
                    '${report.latitude.toStringAsFixed(6)}, ${report.longitude.toStringAsFixed(6)}',
              ),
              _Detail(
                label: 'Submitted',
                value: formatReportDate(report.reportedAt),
              ),
              _Detail(label: 'AI analysis', value: _aiLabel(report.aiStatus)),
              _Detail(
                label: 'Field verification',
                value: report.fieldVerificationRequired
                    ? 'Required after claim, for every report'
                    : 'Unavailable',
              ),
              _Detail(
                label: 'Severity',
                value: report.severity ?? 'Not available',
              ),
              _Detail(
                label: 'Priority score',
                value: report.priorityScore?.toString() ?? 'Not available',
              ),
              _Detail(
                label: 'Priority level',
                value: _priorityLabel(report.priorityLevel),
              ),
              _Detail(label: 'Assignment', value: 'Unassigned'),
              if (report.description?.isNotEmpty == true)
                _Detail(label: 'Description', value: report.description!),
              if (report.claimable)
                const Padding(
                  padding: EdgeInsets.only(top: 10),
                  child: Text(
                    'Claiming assigns this report to your authenticated team. Confirm the waste is present at the reported location before starting collection.',
                    style: TextStyle(color: AppColors.textMuted, height: 1.4),
                  ),
                )
              else
                Padding(
                  padding: const EdgeInsets.only(top: 10),
                  child: Text(
                    _claimBlockLabel(report.claimBlockReason),
                    style: const TextStyle(
                      color: AppColors.textMuted,
                      height: 1.4,
                    ),
                  ),
                ),
              if (_claimError != null)
                Padding(
                  padding: const EdgeInsets.only(top: 10),
                  child: Text(
                    _claimError!,
                    style: const TextStyle(color: AppColors.high),
                  ),
                ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: _claiming ? null : () => Navigator.pop(context),
          child: const Text('Close'),
        ),
        FilledButton.icon(
          onPressed: report.claimable && !_claiming ? _claim : null,
          icon: _claiming
              ? const SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Icon(Icons.assignment_turned_in_outlined),
          label: Text(_claiming ? 'Claiming…' : 'Claim report'),
        ),
      ],
    );
  }
}

class _Detail extends StatelessWidget {
  const _Detail({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 4),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: 116,
          child: Text(
            label,
            style: const TextStyle(color: AppColors.textMuted, fontSize: 12),
          ),
        ),
        Expanded(child: Text(value, style: const TextStyle(fontSize: 12.5))),
      ],
    ),
  );
}

class _QueueMessage extends StatelessWidget {
  const _QueueMessage({required this.icon, required this.message, this.action});

  final IconData icon;
  final String message;
  final Widget? action;

  @override
  Widget build(BuildContext context) => Container(
    width: double.infinity,
    padding: const EdgeInsets.all(18),
    decoration: BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(18),
    ),
    child: Column(
      children: [
        Icon(icon, color: AppColors.forest, size: 28),
        const SizedBox(height: 8),
        Text(
          message,
          textAlign: TextAlign.center,
          style: const TextStyle(color: AppColors.textMuted),
        ),
        ?action,
      ],
    ),
  );
}

String _aiLabel(AiAnalysisStatus status) => switch (status) {
  AiAnalysisStatus.queued => 'Queued',
  AiAnalysisStatus.processing => 'Processing',
  AiAnalysisStatus.succeeded => 'Analysis complete',
  AiAnalysisStatus.needsReview => 'AI flagged for field review',
  AiAnalysisStatus.failed => 'Failed',
  AiAnalysisStatus.unavailable => 'Unavailable',
};

String _priorityLabel(PriorityLevel level) => switch (level) {
  PriorityLevel.low => 'Low',
  PriorityLevel.medium => 'Medium',
  PriorityLevel.high => 'High',
  PriorityLevel.unavailable => 'Not available',
};

String _claimBlockLabel(String? reason) => switch (reason) {
  'ai_analysis_not_complete' =>
    'AI analysis must complete before this report can be claimed.',
  _ => 'This report is not currently claimable.',
};
