import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/app_colors.dart';
import '../../../core/date_format.dart';
import '../models/collection_task.dart';
import '../providers/collector_providers.dart';
import '../widgets/collector_task_photo.dart';
import 'collection_confirmation_page.dart';
import 'navigation_page.dart';
import '../widgets/task_priority_badge.dart';

/// Detailed, team-verified view for one Collector task.
class TaskDetailsPlaceholderPage extends ConsumerStatefulWidget {
  const TaskDetailsPlaceholderPage({super.key, required this.task});

  final CollectionTask task;

  @override
  ConsumerState<TaskDetailsPlaceholderPage> createState() =>
      _TaskDetailsPlaceholderPageState();
}

class _TaskDetailsPlaceholderPageState
    extends ConsumerState<TaskDetailsPlaceholderPage> {
  CollectionTask? _task;
  bool _loading = true;
  bool _starting = false;
  bool _verifying = false;
  bool _rejecting = false;
  String? _loadError;

  @override
  void initState() {
    super.initState();
    Future<void>.microtask(_loadTask);
  }

  Future<void> _loadTask() async {
    if (mounted) {
      setState(() {
        _loading = true;
        _loadError = null;
      });
    }
    try {
      final repository = ref.read(taskRepositoryProvider);
      final collector = await repository.getCurrentCollector();
      if (collector == null || collector.teamId != widget.task.assignedTeamId) {
        throw StateError('Task is unavailable to this team.');
      }
      final task = await repository.getTaskById(widget.task.id);
      if (task == null || task.assignedTeamId != collector.teamId) {
        throw StateError('Task is unavailable to this team.');
      }
      if (!mounted) return;
      setState(() => _task = task);
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _task = null;
        _loadError =
            'This task is unavailable to your team or could not be loaded.';
      });
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _startCollection() async {
    final current = _task;
    if (current == null || _starting || !_canStart(current)) return;

    setState(() => _starting = true);
    try {
      final updated = await ref
          .read(taskRepositoryProvider)
          .startTask(current.id);
      if (updated.assignedTeamId != current.assignedTeamId) {
        throw StateError('Task is unavailable to this team.');
      }
      if (!mounted) return;
      setState(() => _task = updated);
      ref.invalidate(myAssignedTasksProvider);
      ref.invalidate(mapTasksProvider);
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(const SnackBar(content: Text('Collection started.')));
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          const SnackBar(
            content: Text('Could not start this task. Refresh and try again.'),
          ),
        );
      await _loadTask();
    } finally {
      if (mounted) setState(() => _starting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final task = _task;
    return Scaffold(
      appBar: AppBar(title: Text(task?.referenceCode ?? 'Task Details')),
      body: _loading
          ? const Center(
              child: CircularProgressIndicator(color: AppColors.forest),
            )
          : task == null
          ? _LoadFailure(
              message: _loadError ?? 'Task unavailable.',
              onRetry: _loadTask,
            )
          : _buildDetails(task),
      bottomNavigationBar: !_loading && task != null
          ? _buildActionBar(task)
          : null,
    );
  }

  Widget _buildDetails(CollectionTask task) => ListView(
    physics: const BouncingScrollPhysics(),
    padding: const EdgeInsets.fromLTRB(18, 8, 18, 24),
    children: [
      _ReportPhoto(path: task.originalPhotoPath),
      const SizedBox(height: 16),
      _ReportIdentity(task: task),
      const SizedBox(height: 14),
      _LocationSection(task: task),
      const SizedBox(height: 14),
      _AccessNotice(blocked: task.blocksAccess),
      const SizedBox(height: 14),
      _AiAnalysisSection(task: task),
      const SizedBox(height: 14),
      _PrioritySection(task: task),
      const SizedBox(height: 14),
      _TimelineSection(task: task),
      if (_hasCollectionNote(task)) ...[
        const SizedBox(height: 14),
        _CollectionNoteSection(note: task.collectionNote!.trim()),
      ],
    ],
  );

  Widget _buildActionBar(CollectionTask task) {
    if (task.assignmentStatus == AssignmentStatus.assigned &&
        task.reportStatus == ReportStatus.assigned) {
      return _ActionBarContainer(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              task.requiresReview
                  ? 'AI flagged this report for field review'
                  : 'Field verification required',
              style: const TextStyle(
                color: AppColors.forest,
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              'Inspect the reported location. Start collection only after confirming the waste is present.',
              style: const TextStyle(color: AppColors.textMuted, fontSize: 11),
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: SizedBox(
                    height: 52,
                    child: OutlinedButton.icon(
                      onPressed: _verifying || _rejecting ? null : _verifyField,
                      icon: _verifying
                          ? const SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(Icons.fact_check_outlined),
                      label: Text(_verifying ? 'Saving…' : 'Verify waste'),
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: SizedBox(
                    height: 52,
                    child: TextButton.icon(
                      onPressed: _verifying || _rejecting ? null : _rejectField,
                      icon: const Icon(Icons.cancel_outlined),
                      label: Text(_rejecting ? 'Rejecting…' : 'Reject'),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      );
    }

    if (_canStart(task)) {
      return _ActionBarContainer(
        child: SizedBox(
          height: 54,
          width: double.infinity,
          child: ElevatedButton.icon(
            onPressed: _starting ? null : _startCollection,
            icon: _starting
                ? const SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(
                      color: Colors.white,
                      strokeWidth: 2.2,
                    ),
                  )
                : const Icon(Icons.play_arrow_rounded),
            label: Text(
              _starting ? 'Starting collection…' : 'Start Collection',
            ),
          ),
        ),
      );
    }

    if (task.reportStatus == ReportStatus.inProgress &&
        task.assignmentStatus == AssignmentStatus.inProgress) {
      return _ActionBarContainer(
        child: Row(
          children: [
            Expanded(
              child: SizedBox(
                height: 54,
                child: OutlinedButton.icon(
                  onPressed: () => _openNavigation(task),
                  icon: const Icon(Icons.directions_rounded),
                  label: const Text('Navigate'),
                ),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: SizedBox(
                height: 54,
                child: ElevatedButton.icon(
                  onPressed: () => _openConfirmation(task),
                  icon: const Icon(Icons.task_alt_rounded),
                  label: const Text('Mark as Collected'),
                ),
              ),
            ),
          ],
        ),
      );
    }

    if (task.reportStatus == ReportStatus.collected ||
        task.reportStatus == ReportStatus.resolved) {
      final isResolved = task.reportStatus == ReportStatus.resolved;
      return _ReadOnlyActionBar(
        title: isResolved ? 'Resolved' : 'Collection recorded',
        message: isResolved
            ? 'This task is read-only.'
            : 'This task is collected and awaits its next authorised action.',
        icon: isResolved
            ? Icons.check_circle_outline_rounded
            : Icons.inventory_2_outlined,
      );
    }

    return const _ReadOnlyActionBar(
      title: 'No collection action available',
      message: 'The task state does not allow a collection action.',
      icon: Icons.info_outline_rounded,
    );
  }

  bool _canStart(CollectionTask task) =>
      task.reportStatus == ReportStatus.verified &&
      task.assignmentStatus == AssignmentStatus.assigned;

  Future<void> _verifyField() async {
    final current = _task;
    if (current == null || _verifying || _rejecting) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Confirm field verification'),
        content: const Text(
          'Confirm that you inspected the reported location and the waste heap is present there.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Waste is present'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    setState(() => _verifying = true);
    try {
      final updated = await ref
          .read(taskRepositoryProvider)
          .verifyTask(current.id);
      if (updated.assignedTeamId != current.assignedTeamId) {
        throw StateError('Task is unavailable to this team.');
      }
      if (!mounted) return;
      setState(() => _task = updated);
      _refreshTaskLists();
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          const SnackBar(content: Text('Field verification recorded.')),
        );
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          const SnackBar(
            content: Text(
              'Could not record verification. Refresh and try again.',
            ),
          ),
        );
      await _loadTask();
    } finally {
      if (mounted) setState(() => _verifying = false);
    }
  }

  Future<void> _rejectField() async {
    final current = _task;
    if (current == null || _verifying || _rejecting) return;
    final reason = await showDialog<String>(
      context: context,
      builder: (_) => const _RejectReasonDialog(),
    );
    if (reason == null || !mounted) return;
    setState(() => _rejecting = true);
    try {
      final updated = await ref
          .read(taskRepositoryProvider)
          .rejectTask(current.id, reason: reason);
      if (updated.assignedTeamId != current.assignedTeamId) {
        throw StateError('Task is unavailable to this team.');
      }
      if (!mounted) return;
      setState(() => _task = updated);
      _refreshTaskLists();
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          const SnackBar(content: Text('Report rejection recorded.')),
        );
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          const SnackBar(
            content: Text(
              'Could not reject this report. Refresh and try again.',
            ),
          ),
        );
      await _loadTask();
    } finally {
      if (mounted) setState(() => _rejecting = false);
    }
  }

  void _refreshTaskLists() {
    ref.invalidate(availableReportsProvider);
    ref.invalidate(myAssignedTasksProvider);
    ref.invalidate(mapTasksProvider);
    ref.invalidate(collectionHistoryProvider);
  }

  bool _hasCollectionNote(CollectionTask task) =>
      task.collectionNote != null && task.collectionNote!.trim().isNotEmpty;

  Future<void> _openNavigation(CollectionTask task) async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute<void>(builder: (_) => NavigationPage(task: task)),
    );
  }

  Future<void> _openConfirmation(CollectionTask task) async {
    final updated = await Navigator.of(context).push<CollectionTask>(
      MaterialPageRoute<CollectionTask>(
        builder: (_) => CollectionConfirmationPage(task: task),
      ),
    );
    if (!mounted) return;
    if (updated != null && updated.assignedTeamId == task.assignedTeamId) {
      setState(() => _task = updated);
    } else {
      await _loadTask();
    }
  }
}

class _ReportPhoto extends StatelessWidget {
  const _ReportPhoto({this.path});

  final String? path;

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(22),
      child: SizedBox(
        height: 220,
        width: double.infinity,
        child: CollectorTaskPhoto(
          path: path,
          height: 220,
          width: double.infinity,
        ),
      ),
    );
  }
}

class _ReportIdentity extends StatelessWidget {
  const _ReportIdentity({required this.task});

  final CollectionTask task;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(17),
    decoration: _cardDecoration(),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                task.referenceCode,
                style: Theme.of(context).textTheme.titleLarge?.copyWith(
                  color: AppColors.textPrimary,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
            TaskPriorityBadge(level: task.priorityLevel),
          ],
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            const Icon(
              Icons.location_on_rounded,
              color: AppColors.forest,
              size: 20,
            ),
            const SizedBox(width: 6),
            Expanded(
              child: Text(
                task.placeName.trim().isEmpty
                    ? 'Location not provided'
                    : task.placeName,
                style: const TextStyle(
                  color: AppColors.textPrimary,
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            _ReportStatusBadge(status: task.reportStatus),
            Text(
              'Priority ${_priorityLabel(task.priorityLevel)}',
              style: const TextStyle(
                color: AppColors.textMuted,
                fontSize: 12,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ),
      ],
    ),
  );
}

class _ReportStatusBadge extends StatelessWidget {
  const _ReportStatusBadge({required this.status});

  final ReportStatus status;

  @override
  Widget build(BuildContext context) {
    final (label, icon, color) = switch (status) {
      ReportStatus.reported => (
        'Reported',
        Icons.assignment_outlined,
        AppColors.textMuted,
      ),
      ReportStatus.verified => (
        'Verified',
        Icons.verified_outlined,
        AppColors.forest,
      ),
      ReportStatus.assigned => (
        'Assigned',
        Icons.assignment_outlined,
        AppColors.forest,
      ),
      ReportStatus.inProgress => (
        'In progress',
        Icons.pending_actions_rounded,
        AppColors.medium,
      ),
      ReportStatus.collected => (
        'Collected',
        Icons.inventory_2_outlined,
        AppColors.resolved,
      ),
      ReportStatus.resolved => (
        'Resolved',
        Icons.check_circle_outline_rounded,
        AppColors.resolved,
      ),
      ReportStatus.rejected => (
        'Rejected',
        Icons.cancel_outlined,
        AppColors.high,
      ),
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
      decoration: BoxDecoration(
        color: color.withValues(alpha: .10),
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: color.withValues(alpha: .24)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 15, color: color),
          const SizedBox(width: 5),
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

class _LocationSection extends StatelessWidget {
  const _LocationSection({required this.task});

  final CollectionTask task;

  @override
  Widget build(BuildContext context) {
    final validCoordinates = _hasValidCoordinates(task);
    return _DetailCard(
      title: 'Location',
      icon: Icons.place_outlined,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _InfoLine(
            label: 'Place',
            value: task.placeName.trim().isEmpty
                ? 'Not provided'
                : task.placeName,
          ),
          if (task.landmark.trim().isNotEmpty) ...[
            const SizedBox(height: 10),
            _InfoLine(label: 'Landmark', value: task.landmark),
          ],
          const SizedBox(height: 10),
          _InfoLine(
            label: 'Division',
            value: task.division.trim().isEmpty
                ? 'Not provided'
                : task.division,
          ),
          const SizedBox(height: 10),
          if (validCoordinates)
            Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Expanded(
                  child: _InfoLine(
                    label: 'Coordinates',
                    value:
                        '${task.latitude.toStringAsFixed(5)}, ${task.longitude.toStringAsFixed(5)}',
                  ),
                ),
                IconButton(
                  tooltip: 'Copy coordinates',
                  onPressed: () => _copyCoordinates(context, task),
                  icon: const Icon(Icons.copy_rounded),
                  color: AppColors.forest,
                  constraints: const BoxConstraints.tightFor(
                    width: 48,
                    height: 48,
                  ),
                ),
              ],
            )
          else
            const _InfoLine(label: 'Coordinates', value: 'Unavailable'),
        ],
      ),
    );
  }

  Future<void> _copyCoordinates(
    BuildContext context,
    CollectionTask task,
  ) async {
    final value =
        '${task.latitude.toStringAsFixed(5)}, ${task.longitude.toStringAsFixed(5)}';
    await Clipboard.setData(ClipboardData(text: value));
    if (!context.mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(const SnackBar(content: Text('Coordinates copied.')));
  }
}

class _AccessNotice extends StatelessWidget {
  const _AccessNotice({required this.blocked});

  final bool blocked;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(15),
    decoration: BoxDecoration(
      color: blocked ? const Color(0xFFFFF3E0) : AppColors.mint,
      borderRadius: BorderRadius.circular(18),
      border: Border.all(
        color: blocked ? const Color(0xFFF5D5A8) : AppColors.sage,
      ),
    ),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(
          blocked ? Icons.warning_amber_rounded : Icons.check_circle_outline,
          color: blocked ? AppColors.medium : AppColors.forest,
        ),
        SizedBox(width: 10),
        Expanded(
          child: Text(
            blocked
                ? 'This report indicates an access obstruction.'
                : 'No access obstruction was reported.',
            style: TextStyle(
              color: AppColors.textPrimary,
              fontWeight: FontWeight.w700,
              height: 1.4,
            ),
          ),
        ),
      ],
    ),
  );
}

class _AiAnalysisSection extends StatelessWidget {
  const _AiAnalysisSection({required this.task});

  final CollectionTask task;

  @override
  Widget build(BuildContext context) {
    final fieldVerificationRecorded = switch (task.reportStatus) {
      ReportStatus.verified ||
      ReportStatus.inProgress ||
      ReportStatus.collected ||
      ReportStatus.resolved => true,
      _ => false,
    };
    final status = _aiStatusPresentation(
      task.aiStatus,
      fieldVerificationRecorded: fieldVerificationRecorded,
    );
    final confidence = _confidenceLabel(task.aiConfidence);
    final coverage = _coverageLabel(task.coverage);
    final detection = task.detectionClass == 'waste_heap'
        ? 'Waste heap detected'
        : task.detectionClass == null
        ? 'No detection label was supplied.'
        : 'No supported detection label is available.';

    return _DetailCard(
      title: 'AI analysis',
      icon: Icons.auto_awesome_outlined,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _StatusMessage(
            icon: status.icon,
            title: status.title,
            message: status.message,
            color: status.color,
          ),
          if (task.aiNeedsReview &&
              task.aiStatus != AiAnalysisStatus.needsReview) ...[
            const SizedBox(height: 10),
            const _InfoLine(label: 'Review required', value: 'Yes'),
          ],
          const SizedBox(height: 14),
          _InfoLine(label: 'Detection', value: detection),
          if (confidence != null) ...[
            const SizedBox(height: 10),
            _InfoLine(label: 'Detection confidence', value: confidence),
          ],
          if (coverage != null) ...[
            const SizedBox(height: 10),
            _InfoLine(label: 'Estimated photo coverage', value: coverage),
            const SizedBox(height: 7),
            const Text(
              'Coverage estimates how much of the photograph contains detected waste. It is not a measurement of the physical heap’s volume or area.',
              style: TextStyle(
                color: AppColors.textMuted,
                fontSize: 12,
                height: 1.45,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _PrioritySection extends StatelessWidget {
  const _PrioritySection({required this.task});

  final CollectionTask task;

  @override
  Widget build(BuildContext context) => _DetailCard(
    title: 'Why this priority?',
    icon: Icons.flag_outlined,
    trailing: TaskPriorityBadge(level: task.priorityLevel),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            const Expanded(
              child: Text(
                'Priority score',
                style: TextStyle(
                  color: AppColors.textMuted,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            Text(
              task.priorityScore?.toString() ?? 'Unavailable',
              style: const TextStyle(
                color: AppColors.textPrimary,
                fontWeight: FontWeight.w800,
                fontSize: 18,
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        const Divider(height: 1),
        const SizedBox(height: 8),
        if (task.priorityBreakdown.isEmpty)
          const Text(
            'No priority breakdown was supplied.',
            style: TextStyle(color: AppColors.textMuted),
          )
        else
          for (final factor in task.priorityBreakdown)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Icon(
                    Icons.check_circle_outline_rounded,
                    size: 18,
                    color: AppColors.forest,
                  ),
                  const SizedBox(width: 9),
                  Expanded(
                    child: Text(
                      factor.label,
                      style: const TextStyle(
                        color: AppColors.textPrimary,
                        height: 1.35,
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Text(
                    '${factor.points >= 0 ? '+' : ''}${factor.points}',
                    style: const TextStyle(
                      color: AppColors.forest,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ],
              ),
            ),
      ],
    ),
  );
}

class _TimelineSection extends StatelessWidget {
  const _TimelineSection({required this.task});

  final CollectionTask task;

  @override
  Widget build(BuildContext context) {
    final entries = <_TimelineEntry>[
      _TimelineEntry(label: 'Reported', at: task.reportedAt),
      _TimelineEntry(label: 'Assigned to team', at: task.assignedAt),
      if (task.startedAt != null)
        _TimelineEntry(label: 'In progress', at: task.startedAt!),
      if (task.collectedAt != null)
        _TimelineEntry(label: 'Collected', at: task.collectedAt!),
    ];
    final statusTimestampMissing =
        (task.reportStatus == ReportStatus.inProgress &&
            task.startedAt == null) ||
        (task.reportStatus == ReportStatus.collected &&
            task.collectedAt == null) ||
        task.reportStatus == ReportStatus.resolved;

    return _DetailCard(
      title: 'Timeline',
      icon: Icons.timeline_rounded,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (var index = 0; index < entries.length; index++)
            _TimelineRow(
              entry: entries[index],
              isLast: index == entries.length - 1,
            ),
          if (statusTimestampMissing) ...[
            const SizedBox(height: 8),
            Text(
              task.reportStatus == ReportStatus.resolved
                  ? 'Current status is Resolved; a resolution timestamp is not available in this record.'
                  : 'Current status is ${_reportStatusLabel(task.reportStatus)}; its timestamp is not available in this record.',
              style: const TextStyle(
                color: AppColors.textMuted,
                fontSize: 12,
                height: 1.4,
              ),
            ),
          ],
          const SizedBox(height: 4),
          const Text(
            'Showing timestamps available in this task record.',
            style: TextStyle(
              color: AppColors.textMuted,
              fontSize: 11,
              height: 1.4,
            ),
          ),
        ],
      ),
    );
  }
}

class _TimelineEntry {
  const _TimelineEntry({required this.label, required this.at});

  final String label;
  final DateTime at;
}

class _TimelineRow extends StatelessWidget {
  const _TimelineRow({required this.entry, required this.isLast});

  final _TimelineEntry entry;
  final bool isLast;

  @override
  Widget build(BuildContext context) => IntrinsicHeight(
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SizedBox(
          width: 24,
          child: Column(
            children: [
              const Icon(Icons.circle, size: 10, color: AppColors.forest),
              if (!isLast)
                Expanded(
                  child: Container(
                    width: 2,
                    margin: const EdgeInsets.symmetric(vertical: 3),
                    color: AppColors.sage.withValues(alpha: .6),
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Padding(
            padding: const EdgeInsets.only(bottom: 15),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  entry.label,
                  style: const TextStyle(
                    color: AppColors.textPrimary,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  formatReportDate(entry.at),
                  style: const TextStyle(
                    color: AppColors.textMuted,
                    fontSize: 12,
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    ),
  );
}

class _CollectionNoteSection extends StatelessWidget {
  const _CollectionNoteSection({required this.note});

  final String note;

  @override
  Widget build(BuildContext context) => _DetailCard(
    title: 'Collection note',
    icon: Icons.notes_rounded,
    child: Text(
      note,
      style: const TextStyle(color: AppColors.textPrimary, height: 1.45),
    ),
  );
}

class _DetailCard extends StatelessWidget {
  const _DetailCard({
    required this.title,
    required this.icon,
    required this.child,
    this.trailing,
  });

  final String title;
  final IconData icon;
  final Widget child;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(17),
    decoration: _cardDecoration(),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Icon(icon, color: AppColors.forest, size: 20),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                title,
                style: const TextStyle(
                  color: AppColors.textPrimary,
                  fontSize: 15,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
            trailing ?? const SizedBox.shrink(),
          ],
        ),
        const SizedBox(height: 15),
        child,
      ],
    ),
  );
}

class _InfoLine extends StatelessWidget {
  const _InfoLine({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(
        label,
        style: const TextStyle(
          color: AppColors.textMuted,
          fontSize: 11,
          fontWeight: FontWeight.w700,
        ),
      ),
      const SizedBox(height: 3),
      Text(
        value,
        style: const TextStyle(
          color: AppColors.textPrimary,
          fontWeight: FontWeight.w600,
          height: 1.35,
        ),
      ),
    ],
  );
}

class _StatusMessage extends StatelessWidget {
  const _StatusMessage({
    required this.icon,
    required this.title,
    required this.message,
    required this.color,
  });

  final IconData icon;
  final String title;
  final String message;
  final Color color;

  @override
  Widget build(BuildContext context) => Container(
    width: double.infinity,
    padding: const EdgeInsets.all(13),
    decoration: BoxDecoration(
      color: color.withValues(alpha: .09),
      borderRadius: BorderRadius.circular(14),
      border: Border.all(color: color.withValues(alpha: .22)),
    ),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: 20, color: color),
        const SizedBox(width: 9),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: TextStyle(color: color, fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 3),
              Text(
                message,
                style: const TextStyle(
                  color: AppColors.textPrimary,
                  fontSize: 12,
                  height: 1.4,
                ),
              ),
            ],
          ),
        ),
      ],
    ),
  );
}

class _ActionBarContainer extends StatelessWidget {
  const _ActionBarContainer({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => SafeArea(
    top: false,
    child: Container(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
      decoration: const BoxDecoration(
        color: Colors.white,
        border: Border(top: BorderSide(color: Color(0xFFE5EAE6))),
      ),
      child: child,
    ),
  );
}

class _RejectReasonDialog extends StatefulWidget {
  const _RejectReasonDialog();

  @override
  State<_RejectReasonDialog> createState() => _RejectReasonDialogState();
}

class _RejectReasonDialogState extends State<_RejectReasonDialog> {
  final TextEditingController _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Reject this report?'),
    content: TextField(
      controller: _controller,
      autofocus: true,
      maxLength: 900,
      maxLines: 4,
      decoration: const InputDecoration(
        labelText: 'Reason required',
        hintText: 'Explain what you found at the location',
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Cancel'),
      ),
      FilledButton(
        onPressed: () {
          final reason = _controller.text.trim();
          if (reason.isNotEmpty) Navigator.pop(context, reason);
        },
        child: const Text('Reject report'),
      ),
    ],
  );
}

class _ReadOnlyActionBar extends StatelessWidget {
  const _ReadOnlyActionBar({
    required this.title,
    required this.message,
    required this.icon,
  });

  final String title;
  final String message;
  final IconData icon;

  @override
  Widget build(BuildContext context) => _ActionBarContainer(
    child: Row(
      children: [
        Icon(icon, color: AppColors.forest),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                title,
                style: const TextStyle(
                  color: AppColors.forest,
                  fontWeight: FontWeight.w800,
                ),
              ),
              Text(
                message,
                style: const TextStyle(
                  color: AppColors.textMuted,
                  fontSize: 11,
                  height: 1.35,
                ),
              ),
            ],
          ),
        ),
      ],
    ),
  );
}

class _LoadFailure extends StatelessWidget {
  const _LoadFailure({required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) => Center(
    child: Padding(
      padding: const EdgeInsets.all(28),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(
            Icons.assignment_late_outlined,
            size: 46,
            color: AppColors.textMuted,
          ),
          const SizedBox(height: 12),
          Text(message, textAlign: TextAlign.center),
          const SizedBox(height: 14),
          OutlinedButton.icon(
            onPressed: onRetry,
            icon: const Icon(Icons.refresh_rounded),
            label: const Text('Try again'),
          ),
        ],
      ),
    ),
  );
}

class _AiStatusPresentation {
  const _AiStatusPresentation(this.title, this.message, this.icon, this.color);

  final String title;
  final String message;
  final IconData icon;
  final Color color;
}

_AiStatusPresentation _aiStatusPresentation(
  AiAnalysisStatus status, {
  bool fieldVerificationRecorded = false,
}) => switch (status) {
  AiAnalysisStatus.queued => const _AiStatusPresentation(
    'AI analysis queued',
    'AI analysis is waiting to run.',
    Icons.hourglass_top_rounded,
    AppColors.medium,
  ),
  AiAnalysisStatus.processing => const _AiStatusPresentation(
    'AI analysis processing',
    'AI analysis is running.',
    Icons.autorenew_rounded,
    AppColors.medium,
  ),
  AiAnalysisStatus.succeeded => const _AiStatusPresentation(
    'AI analysis complete',
    'The detector completed its analysis.',
    Icons.check_circle_outline_rounded,
    AppColors.resolved,
  ),
  AiAnalysisStatus.needsReview => _AiStatusPresentation(
    fieldVerificationRecorded
        ? 'AI review flag retained for audit'
        : 'AI result needs field verification',
    fieldVerificationRecorded
        ? 'The original AI review flag is preserved. Collector field verification is recorded separately.'
        : 'The AI review flag is preserved. The assigned Collector must inspect the reported location before collection.',
    Icons.fact_check_outlined,
    AppColors.medium,
  ),
  AiAnalysisStatus.failed => const _AiStatusPresentation(
    'AI analysis failed',
    'AI analysis could not be completed.',
    Icons.error_outline_rounded,
    AppColors.high,
  ),
  AiAnalysisStatus.unavailable => const _AiStatusPresentation(
    'AI analysis unavailable',
    'The API does not have an AI analysis result for this report.',
    Icons.help_outline_rounded,
    AppColors.textMuted,
  ),
};

String? _confidenceLabel(double? confidence) {
  if (confidence == null ||
      !confidence.isFinite ||
      confidence < 0 ||
      confidence > 1) {
    return null;
  }
  return '${(confidence * 100).round()}%';
}

String? _coverageLabel(PhotoCoverage? coverage) => switch (coverage) {
  PhotoCoverage.low => 'Low',
  PhotoCoverage.medium => 'Medium',
  PhotoCoverage.high => 'High',
  null => null,
};

String _priorityLabel(PriorityLevel level) => switch (level) {
  PriorityLevel.low => 'Low',
  PriorityLevel.medium => 'Medium',
  PriorityLevel.high => 'High',
  PriorityLevel.unavailable => 'Unavailable',
};

String _reportStatusLabel(ReportStatus status) => switch (status) {
  ReportStatus.reported => 'Reported',
  ReportStatus.verified => 'Verified',
  ReportStatus.assigned => 'Assigned',
  ReportStatus.inProgress => 'In progress',
  ReportStatus.collected => 'Collected',
  ReportStatus.resolved => 'Resolved',
  ReportStatus.rejected => 'Rejected',
};

bool _hasValidCoordinates(CollectionTask task) =>
    task.latitude.isFinite &&
    task.longitude.isFinite &&
    task.latitude >= -90 &&
    task.latitude <= 90 &&
    task.longitude >= -180 &&
    task.longitude <= 180;

BoxDecoration _cardDecoration() => BoxDecoration(
  color: Colors.white,
  borderRadius: BorderRadius.circular(20),
  border: Border.all(color: const Color(0xFFE7ECE8)),
  boxShadow: [
    BoxShadow(
      color: AppColors.forest.withValues(alpha: .04),
      blurRadius: 12,
      offset: const Offset(0, 4),
    ),
  ],
);
