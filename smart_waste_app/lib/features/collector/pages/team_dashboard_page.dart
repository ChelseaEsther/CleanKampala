import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/app_colors.dart';
import '../../../core/date_format.dart';
import '../../../shared/widgets/recycle_badge.dart';
import '../models/collection_task.dart';
import '../models/collector.dart';
import '../models/task_list_filter.dart';
import '../providers/collector_providers.dart';
import '../widgets/available_reports_section.dart';
import '../widgets/task_priority_badge.dart';

class TeamDashboardPage extends ConsumerWidget {
  const TeamDashboardPage({
    super.key,
    required this.collector,
    required this.onOpenTasks,
    required this.onOpenMap,
    required this.onOpenTask,
  });

  final Collector collector;
  final ValueChanged<TaskListFilter> onOpenTasks;
  final VoidCallback onOpenMap;
  final ValueChanged<CollectionTask> onOpenTask;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tasksAsync = ref.watch(myAssignedTasksProvider);
    final historyAsync = ref.watch(collectionHistoryProvider);

    return Scaffold(
      body: SafeArea(
        child: tasksAsync.when(
          loading: () => const Center(
            child: CircularProgressIndicator(color: AppColors.forest),
          ),
          error: (error, stack) => _LoadError(
            message: 'We couldn’t load your team’s tasks.',
            onRetry: () => ref.invalidate(myAssignedTasksProvider),
          ),
          data: (tasks) => RefreshIndicator(
            color: AppColors.forest,
            onRefresh: () => _refresh(ref),
            child: ListView(
              primary: false,
              physics: const AlwaysScrollableScrollPhysics(
                parent: BouncingScrollPhysics(),
              ),
              padding: const EdgeInsets.fromLTRB(20, 14, 20, 26),
              children: [
                _DashboardHeader(
                  collector: collector,
                  onSignOut: () => _signOut(context, ref),
                ),
                const SizedBox(height: 25),
                _Greeting(collector: collector),
                const SizedBox(height: 20),
                _TeamSummaryCard(
                  tasks: tasks,
                  onTap: () => onOpenTasks(TaskListFilter.all),
                ),
                const SizedBox(height: 18),
                Text(
                  'Team overview',
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    color: AppColors.textPrimary,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 12),
                _StatisticsGrid(
                  tasks: tasks,
                  historyAsync: historyAsync,
                  onOpenTasks: onOpenTasks,
                ),
                const SizedBox(height: 24),
                AvailableReportsSection(
                  onClaimed: (_) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                        content: Text(
                          'Report claimed. It is now in your team tasks.',
                        ),
                      ),
                    );
                    onOpenTasks(TaskListFilter.all);
                  },
                ),
                const SizedBox(height: 24),
                _NeedsAttention(
                  tasks: tasks,
                  onOpenTask: onOpenTask,
                  onOpenTasks: onOpenTasks,
                ),
                const SizedBox(height: 20),
                _MapShortcut(onTap: onOpenMap),
                const SizedBox(height: 12),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _refresh(WidgetRef ref) async {
    ref.invalidate(myAssignedTasksProvider);
    ref.invalidate(availableReportsProvider);
    ref.invalidate(collectionHistoryProvider);
    try {
      await Future.wait([
        ref.read(myAssignedTasksProvider.future),
        ref.read(availableReportsProvider.future),
        ref.read(collectionHistoryProvider.future),
      ]);
    } catch (_) {
      // The refreshed provider values render the appropriate error state.
    }
  }

  Future<void> _signOut(BuildContext context, WidgetRef ref) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        icon: const Icon(Icons.logout_rounded, color: AppColors.forest),
        title: const Text('Sign out?'),
        content: const Text(
          'You will need to sign in again to view your team’s tasks.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Sign out'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;

    try {
      await ref.read(taskRepositoryProvider).signOut();
    } catch (_) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Signed out on this device. The server session could not be revoked because the API was unavailable.',
            ),
          ),
        );
      }
    } finally {
      ref.invalidate(currentCollectorProvider);
      ref.invalidate(myAssignedTasksProvider);
      ref.invalidate(availableReportsProvider);
      ref.invalidate(mapTasksProvider);
      ref.invalidate(collectionHistoryProvider);
    }
  }
}

class _DashboardHeader extends StatelessWidget {
  const _DashboardHeader({required this.collector, required this.onSignOut});

  final Collector collector;
  final VoidCallback onSignOut;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      const RecycleBadge(size: 42),
      const SizedBox(width: 11),
      Expanded(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'CleanKampala Team',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.w800,
                color: AppColors.forest,
              ),
            ),
            Text(
              collector.teamName,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(color: AppColors.textMuted, fontSize: 12),
            ),
          ],
        ),
      ),
      IconButton.filledTonal(
        tooltip: 'Sign out',
        onPressed: onSignOut,
        style: IconButton.styleFrom(
          backgroundColor: AppColors.mint,
          foregroundColor: AppColors.forest,
          minimumSize: const Size(48, 48),
        ),
        icon: const Icon(Icons.person_outline_rounded),
      ),
    ],
  );
}

class _Greeting extends StatelessWidget {
  const _Greeting({required this.collector});

  final Collector collector;

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final greeting = switch (now.hour) {
      < 12 => 'Good morning',
      < 17 => 'Good afternoon',
      _ => 'Good evening',
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          '$greeting, ${collector.name.split(' ').first}.',
          style: Theme.of(context).textTheme.headlineSmall?.copyWith(
            color: AppColors.textPrimary,
            fontWeight: FontWeight.w800,
            height: 1.2,
          ),
        ),
        const SizedBox(height: 6),
        Text(
          '${collector.teamName} · ${formatReportDate(now).split(',').first}',
          style: const TextStyle(color: AppColors.textMuted, fontSize: 13),
        ),
      ],
    );
  }
}

class _TeamSummaryCard extends StatelessWidget {
  const _TeamSummaryCard({required this.tasks, required this.onTap});

  final List<CollectionTask> tasks;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final awaitingStart = tasks
        .where((task) => task.assignmentStatus == AssignmentStatus.assigned)
        .length;
    final inProgress = tasks
        .where((task) => task.assignmentStatus == AssignmentStatus.inProgress)
        .length;
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: AppColors.forest,
        borderRadius: BorderRadius.circular(24),
        boxShadow: [
          BoxShadow(
            color: AppColors.forest.withValues(alpha: .20),
            blurRadius: 18,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Expanded(
                child: Text(
                  'Your team’s workload',
                  style: TextStyle(
                    color: Color(0xFFE3EFE6),
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              Icon(
                Icons.groups_rounded,
                color: Colors.white.withValues(alpha: .8),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                '${tasks.length}',
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 42,
                  height: 1,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(width: 10),
              const Padding(
                padding: EdgeInsets.only(bottom: 4),
                child: Text(
                  'active team tasks',
                  style: TextStyle(color: Colors.white, fontSize: 15),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            '$awaitingStart awaiting start · $inProgress in progress',
            style: const TextStyle(color: Color(0xFFE3EFE6), fontSize: 12),
          ),
          const SizedBox(height: 18),
          SizedBox(
            width: double.infinity,
            height: 52,
            child: FilledButton.tonalIcon(
              onPressed: onTap,
              style: FilledButton.styleFrom(
                backgroundColor: Colors.white,
                foregroundColor: AppColors.forest,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(15),
                ),
              ),
              icon: const Icon(Icons.list_alt_rounded),
              label: const Text('View My Tasks'),
            ),
          ),
        ],
      ),
    );
  }
}

class _StatisticsGrid extends StatelessWidget {
  const _StatisticsGrid({
    required this.tasks,
    required this.historyAsync,
    required this.onOpenTasks,
  });

  final List<CollectionTask> tasks;
  final AsyncValue<List<CollectionTask>> historyAsync;
  final ValueChanged<TaskListFilter> onOpenTasks;

  @override
  Widget build(BuildContext context) {
    final awaitingStart = tasks
        .where((task) => task.assignmentStatus == AssignmentStatus.assigned)
        .length;
    final highPriority = tasks
        .where((task) => task.priorityLevel == PriorityLevel.high)
        .length;
    final completedThisWeek = historyAsync.whenOrNull(
      data: (history) {
        final now = DateTime.now();
        final today = DateTime(now.year, now.month, now.day);
        final weekStart = today.subtract(Duration(days: now.weekday - 1));
        return history
            .where(
              (task) =>
                  task.collectedAt != null &&
                  !task.collectedAt!.isBefore(weekStart) &&
                  !task.collectedAt!.isAfter(now),
            )
            .length;
      },
    );

    return LayoutBuilder(
      builder: (context, constraints) {
        final cardWidth = (constraints.maxWidth - 12) / 2;
        return Wrap(
          spacing: 12,
          runSpacing: 12,
          children: [
            _StatisticCard(
              width: cardWidth,
              label: 'Assigned tasks',
              value: '${tasks.length}',
              detail: 'Active team workload',
              icon: Icons.assignment_outlined,
              tint: AppColors.mint,
              onTap: () => onOpenTasks(TaskListFilter.all),
            ),
            _StatisticCard(
              width: cardWidth,
              label: 'New tasks',
              value: '$awaitingStart',
              detail: 'Awaiting a start',
              icon: Icons.fiber_new_rounded,
              tint: const Color(0xFFEAF0FA),
              onTap: () => onOpenTasks(TaskListFilter.assigned),
            ),
            _StatisticCard(
              width: cardWidth,
              label: 'High priority',
              value: '$highPriority',
              detail: 'Active assignments',
              icon: Icons.priority_high_rounded,
              tint: const Color(0xFFFFE8E6),
              onTap: () => onOpenTasks(TaskListFilter.highPriority),
            ),
            _StatisticCard(
              width: cardWidth,
              label: 'Completed this week',
              value: completedThisWeek?.toString() ?? '—',
              detail: 'Collected by your team',
              icon: Icons.task_alt_rounded,
              tint: const Color(0xFFE8F4E9),
              onTap: () => onOpenTasks(TaskListFilter.all),
            ),
          ],
        );
      },
    );
  }
}

class _StatisticCard extends StatelessWidget {
  const _StatisticCard({
    required this.width,
    required this.label,
    required this.value,
    required this.detail,
    required this.icon,
    required this.tint,
    required this.onTap,
  });

  final double width;
  final String label;
  final String value;
  final String detail;
  final IconData icon;
  final Color tint;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => SizedBox(
    width: width,
    child: Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(19),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(19),
        child: Container(
          constraints: const BoxConstraints(minHeight: 132),
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(19),
            border: Border.all(color: const Color(0xFFE8ECE8)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    width: 34,
                    height: 34,
                    decoration: BoxDecoration(
                      color: tint,
                      borderRadius: BorderRadius.circular(11),
                    ),
                    child: Icon(icon, size: 19, color: AppColors.forest),
                  ),
                  const Spacer(),
                  const Icon(
                    Icons.arrow_outward_rounded,
                    size: 16,
                    color: AppColors.textMuted,
                  ),
                ],
              ),
              const SizedBox(height: 9),
              Text(
                value,
                style: const TextStyle(
                  fontSize: 24,
                  height: 1,
                  fontWeight: FontWeight.w800,
                  color: AppColors.textPrimary,
                ),
              ),
              const SizedBox(height: 5),
              Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontWeight: FontWeight.w700,
                  fontSize: 12,
                  color: AppColors.textPrimary,
                ),
              ),
              Text(
                detail,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: AppColors.textMuted,
                  fontSize: 10.5,
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

class _NeedsAttention extends StatelessWidget {
  const _NeedsAttention({
    required this.tasks,
    required this.onOpenTask,
    required this.onOpenTasks,
  });

  final List<CollectionTask> tasks;
  final ValueChanged<CollectionTask> onOpenTask;
  final ValueChanged<TaskListFilter> onOpenTasks;

  @override
  Widget build(BuildContext context) {
    final unstarted =
        tasks
            .where(
              (task) =>
                  task.assignmentStatus == AssignmentStatus.assigned &&
                  task.reportStatus == ReportStatus.assigned,
            )
            .toList()
          ..sort((a, b) {
            final level = _priorityRank(b.priorityLevel)
                .compareTo(_priorityRank(a.priorityLevel));
            if (level != 0) return level;
            return a.reportedAt.compareTo(b.reportedAt);
          });

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            const Icon(
              Icons.priority_high_rounded,
              color: AppColors.high,
              size: 21,
            ),
            const SizedBox(width: 7),
            Text(
              'Needs attention',
              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                color: AppColors.textPrimary,
                fontWeight: FontWeight.w800,
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        if (unstarted.isEmpty && tasks.isEmpty)
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              color: AppColors.mint,
              borderRadius: BorderRadius.circular(20),
            ),
            child: const Row(
              children: [
                Icon(
                  Icons.check_circle_outline_rounded,
                  color: AppColors.forest,
                ),
                SizedBox(width: 11),
                Expanded(
                  child: Text(
                    'All clear! No tasks are currently assigned to your team.',
                    style: TextStyle(
                      color: AppColors.forest,
                      fontWeight: FontWeight.w700,
                      height: 1.4,
                    ),
                  ),
                ),
              ],
            ),
          )
        else if (unstarted.isEmpty)
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(17),
            decoration: BoxDecoration(
              color: AppColors.mint,
              borderRadius: BorderRadius.circular(20),
            ),
            child: const Row(
              children: [
                Icon(
                  Icons.check_circle_outline_rounded,
                  color: AppColors.forest,
                ),
                SizedBox(width: 11),
                Expanded(
                  child: Text(
                    'No unstarted tasks need attention right now.',
                    style: TextStyle(
                      color: AppColors.forest,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
            ),
          )
        else
          _AttentionCard(
            task: unstarted.first,
            onTap: () => onOpenTask(unstarted.first),
          ),
        if (tasks.isEmpty) ...[
          const SizedBox(height: 8),
          Align(
            alignment: Alignment.centerRight,
            child: TextButton.icon(
              onPressed: () => onOpenTasks(TaskListFilter.all),
              icon: const Icon(Icons.refresh_rounded),
              label: const Text('Refresh tasks'),
            ),
          ),
        ],
      ],
    );
  }
}

class _AttentionCard extends StatelessWidget {
  const _AttentionCard({required this.task, required this.onTap});

  final CollectionTask task;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Container(
    width: double.infinity,
    padding: const EdgeInsets.all(17),
    decoration: BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(20),
      border: Border.all(color: const Color(0xFFF1D5D2)),
      boxShadow: [
        BoxShadow(
          color: AppColors.high.withValues(alpha: .06),
          blurRadius: 15,
          offset: const Offset(0, 5),
        ),
      ],
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                task.referenceCode,
                style: const TextStyle(
                  color: AppColors.textPrimary,
                  fontWeight: FontWeight.w800,
                  fontSize: 14,
                ),
              ),
            ),
            TaskPriorityBadge(level: task.priorityLevel),
          ],
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            const Icon(
              Icons.location_on_outlined,
              color: AppColors.forest,
              size: 19,
            ),
            const SizedBox(width: 6),
            Expanded(
              child: Text(
                '${task.placeName} · ${task.landmark}',
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: AppColors.textPrimary,
                  fontWeight: FontWeight.w600,
                  height: 1.35,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Text(
          'Reported ${_ageLabel(DateTime.now().difference(task.reportedAt))}',
          style: const TextStyle(color: AppColors.textMuted, fontSize: 12),
        ),
        const SizedBox(height: 11),
        SizedBox(
          height: 48,
          child: OutlinedButton.icon(
            onPressed: onTap,
            icon: const Icon(Icons.open_in_new_rounded, size: 18),
            label: const Text('Open Task'),
          ),
        ),
      ],
    ),
  );
}

class _MapShortcut extends StatelessWidget {
  const _MapShortcut({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Material(
    color: AppColors.mint,
    borderRadius: BorderRadius.circular(20),
    child: InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(20),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
          children: [
            Container(
              width: 46,
              height: 46,
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(14),
              ),
              child: const Icon(Icons.map_outlined, color: AppColors.forest),
            ),
            const SizedBox(width: 13),
            const Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Task locations',
                    style: TextStyle(
                      color: AppColors.forest,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  SizedBox(height: 3),
                  Text(
                    'View your team’s assigned locations',
                    style: TextStyle(color: AppColors.textMuted, fontSize: 12),
                  ),
                ],
              ),
            ),
            const Icon(
              Icons.arrow_forward_ios_rounded,
              size: 16,
              color: AppColors.forest,
            ),
          ],
        ),
      ),
    ),
  );
}

class _LoadError extends StatelessWidget {
  const _LoadError({required this.message, required this.onRetry});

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
            Icons.cloud_off_rounded,
            size: 42,
            color: AppColors.textMuted,
          ),
          const SizedBox(height: 12),
          Text(message, textAlign: TextAlign.center),
          const SizedBox(height: 12),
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

int _priorityRank(PriorityLevel level) => switch (level) {
  PriorityLevel.high => 3,
  PriorityLevel.medium => 2,
  PriorityLevel.low => 1,
  PriorityLevel.unavailable => 0,
};

String _ageLabel(Duration age) {
  if (age.inDays >= 1) {
    return '${age.inDays} ${age.inDays == 1 ? 'day' : 'days'} ago';
  }
  if (age.inHours >= 1) {
    return '${age.inHours} ${age.inHours == 1 ? 'hour' : 'hours'} ago';
  }
  final minutes = age.inMinutes.clamp(1, 59);
  return '$minutes ${minutes == 1 ? 'minute' : 'minutes'} ago';
}
