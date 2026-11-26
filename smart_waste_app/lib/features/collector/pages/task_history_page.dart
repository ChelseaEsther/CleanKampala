import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/app_colors.dart';
import '../../../core/date_format.dart';
import '../models/collection_task.dart';
import '../models/collector.dart';
import '../providers/collector_providers.dart';
import '../widgets/task_priority_badge.dart';
import '../widgets/collector_task_photo.dart';

class TaskHistoryPage extends ConsumerStatefulWidget {
  const TaskHistoryPage({
    super.key,
    required this.collector,
    required this.onOpenTask,
  });

  final Collector collector;
  final ValueChanged<CollectionTask> onOpenTask;

  @override
  ConsumerState<TaskHistoryPage> createState() => _TaskHistoryPageState();
}

class _TaskHistoryPageState extends ConsumerState<TaskHistoryPage> {
  final _searchController = TextEditingController();
  String _search = '';
  _HistoryRange _range = _HistoryRange.all;

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _refresh() async {
    ref.invalidate(collectionHistoryProvider);
    try {
      await ref.read(collectionHistoryProvider.future);
    } catch (_) {
      // The provider error state below gives the collector a retry action.
    }
  }

  @override
  Widget build(BuildContext context) {
    final historyAsync = ref.watch(collectionHistoryProvider);
    return Scaffold(
      appBar: AppBar(
        title: const Text('Task History'),
        actions: [
          IconButton(
            tooltip: 'Refresh history',
            onPressed: _refresh,
            icon: const Icon(Icons.refresh_rounded),
          ),
        ],
      ),
      body: SafeArea(
        top: false,
        child: historyAsync.when(
          loading: () => const Center(
            child: CircularProgressIndicator(color: AppColors.forest),
          ),
          error: (error, stackTrace) => _HistoryError(onRetry: _refresh),
          data: (tasks) => _buildHistory(tasks),
        ),
      ),
    );
  }

  Widget _buildHistory(List<CollectionTask> repositoryTasks) {
    final teamHistory = repositoryTasks.where(_isTeamHistoryRecord).toList()
      ..sort(_newestFirst);
    final visibleTasks = teamHistory
        .where(_matchesDateRange)
        .where(_matchesSearch)
        .toList();
    final groups = _groupTasks(visibleTasks);
    final noHistory = teamHistory.isEmpty;

    return RefreshIndicator(
      color: AppColors.forest,
      onRefresh: _refresh,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(
          parent: BouncingScrollPhysics(),
        ),
        padding: const EdgeInsets.fromLTRB(18, 4, 18, 24),
        children: [
          _HistorySummary(tasks: visibleTasks),
          const SizedBox(height: 14),
          TextField(
            controller: _searchController,
            textInputAction: TextInputAction.search,
            onChanged: (value) => setState(() => _search = value.trim()),
            decoration: InputDecoration(
              hintText: 'Search reference or location',
              prefixIcon: const Icon(Icons.search_rounded),
              suffixIcon: _search.isEmpty
                  ? null
                  : IconButton(
                      tooltip: 'Clear search',
                      onPressed: () {
                        _searchController.clear();
                        setState(() => _search = '');
                      },
                      icon: const Icon(Icons.close_rounded),
                    ),
              filled: true,
              fillColor: Colors.white,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(15),
                borderSide: BorderSide.none,
              ),
              contentPadding: const EdgeInsets.symmetric(vertical: 13),
            ),
          ),
          const SizedBox(height: 11),
          _buildFilters(),
          const SizedBox(height: 12),
          if (visibleTasks.isEmpty)
            _HistoryEmpty(
              noHistory: noHistory,
              searching: _search.isNotEmpty,
              range: _range,
            )
          else ...[
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Text(
                '${visibleTasks.length} ${visibleTasks.length == 1 ? 'record' : 'records'} · counts reflect these filters',
                style: const TextStyle(
                  color: AppColors.textMuted,
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            for (final entry in groups.entries) ...[
              Padding(
                padding: const EdgeInsets.fromLTRB(2, 10, 2, 8),
                child: Text(
                  entry.key,
                  style: const TextStyle(
                    color: AppColors.forest,
                    fontSize: 15,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              for (final task in entry.value)
                Padding(
                  padding: const EdgeInsets.only(bottom: 11),
                  child: _HistoryRecordCard(
                    task: task,
                    onOpen: () => widget.onOpenTask(task),
                  ),
                ),
            ],
          ],
        ],
      ),
    );
  }

  Widget _buildFilters() => SizedBox(
    height: 46,
    child: ListView(
      scrollDirection: Axis.horizontal,
      children: [
        for (final range in _HistoryRange.values)
          Padding(
            padding: const EdgeInsets.only(right: 8),
            child: ChoiceChip(
              label: Text(range.label),
              selected: _range == range,
              onSelected: (_) => setState(() => _range = range),
              selectedColor: AppColors.mint,
              labelStyle: TextStyle(
                color: _range == range ? AppColors.forest : AppColors.textMuted,
                fontWeight: FontWeight.w700,
              ),
              side: BorderSide(
                color: _range == range
                    ? AppColors.sage
                    : const Color(0xFFE0E5E1),
              ),
              showCheckmark: false,
            ),
          ),
      ],
    ),
  );

  bool _isTeamHistoryRecord(CollectionTask task) =>
      task.assignedTeamId == widget.collector.teamId &&
      task.assignmentStatus == AssignmentStatus.collected &&
      !task.requiresReview &&
      (task.reportStatus == ReportStatus.collected ||
          task.reportStatus == ReportStatus.resolved);

  bool _matchesDateRange(CollectionTask task) {
    if (_range == _HistoryRange.all) return true;
    final timestamp = task.collectedAt;
    if (timestamp == null) return false;

    final now = DateTime.now();
    final local = timestamp.toLocal();
    final today = DateTime(now.year, now.month, now.day);
    final collectionDay = DateTime(local.year, local.month, local.day);
    final daysAgo = today.difference(collectionDay).inDays;
    return switch (_range) {
      _HistoryRange.today => daysAgo == 0,
      _HistoryRange.last7Days => daysAgo >= 0 && daysAgo < 7,
      _HistoryRange.last30Days => daysAgo >= 0 && daysAgo < 30,
      _HistoryRange.all => true,
    };
  }

  bool _matchesSearch(CollectionTask task) {
    if (_search.isEmpty) return true;
    final query = _search.toLowerCase();
    return task.referenceCode.toLowerCase().contains(query) ||
        task.placeName.toLowerCase().contains(query) ||
        task.landmark.toLowerCase().contains(query);
  }

  int _newestFirst(CollectionTask a, CollectionTask b) {
    final aTime = a.collectedAt;
    final bTime = b.collectedAt;
    if (aTime == null && bTime == null) return 0;
    if (aTime == null) return 1;
    if (bTime == null) return -1;
    return bTime.compareTo(aTime);
  }

  Map<String, List<CollectionTask>> _groupTasks(List<CollectionTask> tasks) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final yesterday = today.subtract(const Duration(days: 1));
    final groups = <String, List<CollectionTask>>{};
    for (final task in tasks) {
      final timestamp = task.collectedAt?.toLocal();
      final key = timestamp == null
          ? 'Collection date unavailable'
          : _sameDay(timestamp, today)
          ? 'Today'
          : _sameDay(timestamp, yesterday)
          ? 'Yesterday'
          : _formatGroupDate(timestamp);
      groups.putIfAbsent(key, () => <CollectionTask>[]).add(task);
    }
    return groups;
  }
}

enum _HistoryRange { today, last7Days, last30Days, all }

extension on _HistoryRange {
  String get label => switch (this) {
    _HistoryRange.today => 'Today',
    _HistoryRange.last7Days => 'Last 7 days',
    _HistoryRange.last30Days => 'Last 30 days',
    _HistoryRange.all => 'All',
  };
}

class _HistorySummary extends StatelessWidget {
  const _HistorySummary({required this.tasks});

  final List<CollectionTask> tasks;

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final weekStart = today.subtract(Duration(days: today.weekday - 1));
    final collectedOnly = tasks
        .where((task) => task.reportStatus == ReportStatus.collected)
        .length;
    final completedToday = tasks.where((task) {
      final time = task.collectedAt?.toLocal();
      return time != null && _sameDay(time, today);
    }).length;
    final completedThisWeek = tasks.where((task) {
      final time = task.collectedAt?.toLocal();
      if (time == null) return false;
      final day = DateTime(time.year, time.month, time.day);
      return !day.isBefore(weekStart) && !day.isAfter(today);
    }).length;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Padding(
          padding: EdgeInsets.only(bottom: 9, left: 2),
          child: Text(
            'Collection summary',
            style: TextStyle(
              color: AppColors.forest,
              fontSize: 15,
              fontWeight: FontWeight.w800,
            ),
          ),
        ),
        Row(
          children: [
            Expanded(
              child: _SummaryTile(
                value: collectedOnly,
                label: 'Collected tasks',
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: _SummaryTile(value: completedToday, label: 'Today'),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: _SummaryTile(value: completedThisWeek, label: 'This week'),
            ),
          ],
        ),
      ],
    );
  }
}

class _SummaryTile extends StatelessWidget {
  const _SummaryTile({required this.value, required this.label});

  final int value;
  final String label;

  @override
  Widget build(BuildContext context) => Container(
    constraints: const BoxConstraints(minHeight: 82),
    padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 11),
    decoration: BoxDecoration(
      color: AppColors.mint,
      borderRadius: BorderRadius.circular(16),
      border: Border.all(color: AppColors.sage.withValues(alpha: .7)),
    ),
    child: Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Text(
          '$value',
          style: const TextStyle(
            color: AppColors.forest,
            fontWeight: FontWeight.w800,
            fontSize: 21,
          ),
        ),
        const SizedBox(height: 3),
        Text(
          label,
          textAlign: TextAlign.center,
          style: const TextStyle(
            color: AppColors.textMuted,
            fontWeight: FontWeight.w600,
            fontSize: 11,
            height: 1.15,
          ),
        ),
      ],
    ),
  );
}

class _HistoryRecordCard extends StatelessWidget {
  const _HistoryRecordCard({required this.task, required this.onOpen});

  final CollectionTask task;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    final location = [
      if (task.placeName.trim().isNotEmpty) task.placeName.trim(),
      if (task.landmark.trim().isNotEmpty) task.landmark.trim(),
    ].join(' · ');
    final note = task.collectionNote?.trim();
    final hasPhoto =
        (task.originalPhotoPath?.trim().isNotEmpty ?? false) ||
        (task.afterPhotoPath?.trim().isNotEmpty ?? false);

    return Card(
      margin: EdgeInsets.zero,
      color: Colors.white,
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(19),
        side: const BorderSide(color: Color(0xFFE5EAE6)),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(15, 13, 15, 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            InkWell(
              onTap: onOpen,
              borderRadius: BorderRadius.circular(12),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 3),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        task.referenceCode,
                        style: const TextStyle(
                          color: AppColors.forest,
                          fontWeight: FontWeight.w800,
                          fontSize: 15,
                        ),
                      ),
                    ),
                    _StatusBadge(status: task.reportStatus),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 9),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Text(
                    location.isEmpty ? 'Location unavailable' : location,
                    style: const TextStyle(
                      color: AppColors.textPrimary,
                      fontWeight: FontWeight.w700,
                      height: 1.35,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                TaskPriorityBadge(level: task.priorityLevel),
              ],
            ),
            const SizedBox(height: 10),
            _DateLine(
              label: 'Reported',
              value: formatReportDate(task.reportedAt),
              icon: Icons.outbox_outlined,
            ),
            const SizedBox(height: 5),
            _DateLine(
              label: 'Collected',
              value: task.collectedAt == null
                  ? 'Collection time unavailable'
                  : formatReportDate(task.collectedAt!.toLocal()),
              icon: Icons.task_alt_rounded,
            ),
            if (note != null && note.isNotEmpty) ...[
              const SizedBox(height: 10),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(11),
                decoration: BoxDecoration(
                  color: AppColors.ivory,
                  borderRadius: BorderRadius.circular(13),
                ),
                child: Text(
                  note,
                  style: const TextStyle(
                    color: AppColors.textPrimary,
                    height: 1.35,
                  ),
                ),
              ),
            ],
            if (hasPhoto) ...[
              const SizedBox(height: 7),
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton.icon(
                  onPressed: () => _showPhotos(context),
                  icon: const Icon(Icons.photo_library_outlined),
                  label: const Text('View available photos'),
                  style: TextButton.styleFrom(minimumSize: const Size(48, 48)),
                ),
              ),
            ],
            Align(
              alignment: Alignment.centerRight,
              child: TextButton.icon(
                onPressed: onOpen,
                icon: const Icon(Icons.open_in_new_rounded, size: 17),
                label: const Text('View task details'),
                style: TextButton.styleFrom(minimumSize: const Size(48, 48)),
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _showPhotos(BuildContext context) {
    showDialog<void>(
      context: context,
      builder: (context) => _HistoryPhotosDialog(task: task),
    );
  }
}

class _HistoryPhotosDialog extends StatelessWidget {
  const _HistoryPhotosDialog({required this.task});

  final CollectionTask task;

  @override
  Widget build(BuildContext context) {
    final before = task.originalPhotoPath?.trim();
    final after = task.afterPhotoPath?.trim();
    return AlertDialog(
      title: const Text('Task photos'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (before != null && before.isNotEmpty) ...[
              const _PhotoLabel('Before collection'),
              const SizedBox(height: 7),
              _PhotoPreview(path: before),
            ],
            if (after != null && after.isNotEmpty) ...[
              if (before != null && before.isNotEmpty)
                const SizedBox(height: 14),
              const _PhotoLabel('After collection'),
              const SizedBox(height: 7),
              _PhotoPreview(path: after),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Close'),
        ),
      ],
    );
  }
}

class _PhotoLabel extends StatelessWidget {
  const _PhotoLabel(this.label);

  final String label;

  @override
  Widget build(BuildContext context) => Text(
    label,
    style: const TextStyle(
      color: AppColors.forest,
      fontWeight: FontWeight.w800,
    ),
  );
}

class _PhotoPreview extends StatelessWidget {
  const _PhotoPreview({required this.path});

  final String path;

  @override
  Widget build(BuildContext context) => ClipRRect(
    borderRadius: BorderRadius.circular(13),
    child: CollectorTaskPhoto(path: path, height: 220, width: double.infinity),
  );
}

class _DateLine extends StatelessWidget {
  const _DateLine({
    required this.label,
    required this.value,
    required this.icon,
  });

  final String label;
  final String value;
  final IconData icon;

  @override
  Widget build(BuildContext context) => Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Icon(icon, color: AppColors.textMuted, size: 16),
      const SizedBox(width: 7),
      Text(
        '$label: ',
        style: const TextStyle(color: AppColors.textMuted, fontSize: 12),
      ),
      Expanded(
        child: Text(
          value,
          style: const TextStyle(
            color: AppColors.textPrimary,
            fontSize: 12,
            height: 1.3,
          ),
        ),
      ),
    ],
  );
}

class _StatusBadge extends StatelessWidget {
  const _StatusBadge({required this.status});

  final ReportStatus status;

  @override
  Widget build(BuildContext context) {
    final (label, color, icon) = switch (status) {
      ReportStatus.collected => (
        'Collected',
        AppColors.forest,
        Icons.task_alt_rounded,
      ),
      ReportStatus.resolved => (
        'Resolved',
        const Color(0xFF546E7A),
        Icons.check_circle_outline_rounded,
      ),
      ReportStatus.assigned || ReportStatus.inProgress => (
        'Unavailable',
        AppColors.textMuted,
        Icons.info_outline_rounded,
      ),
      ReportStatus.reported || ReportStatus.verified || ReportStatus.rejected =>
        ('Not completed', AppColors.textMuted, Icons.info_outline_rounded),
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 6),
      decoration: BoxDecoration(
        color: color.withValues(alpha: .10),
        borderRadius: BorderRadius.circular(22),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: color),
          const SizedBox(width: 4),
          Text(
            label,
            style: TextStyle(
              color: color,
              fontSize: 11,
              fontWeight: FontWeight.w800,
            ),
          ),
        ],
      ),
    );
  }
}

class _HistoryEmpty extends StatelessWidget {
  const _HistoryEmpty({
    required this.noHistory,
    required this.searching,
    required this.range,
  });

  final bool noHistory;
  final bool searching;
  final _HistoryRange range;

  @override
  Widget build(BuildContext context) {
    final message = noHistory
        ? 'No completed collections are available for your team yet.'
        : searching
        ? 'No history records match that search.'
        : range == _HistoryRange.all
        ? 'No collection records match the current filters.'
        : 'No collections match the ${range.label.toLowerCase()} filter.';
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 44, 20, 30),
      child: Column(
        children: [
          const Icon(Icons.history_rounded, size: 48, color: AppColors.sage),
          const SizedBox(height: 13),
          Text(
            message,
            textAlign: TextAlign.center,
            style: const TextStyle(
              color: AppColors.textMuted,
              height: 1.5,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}

class _HistoryError extends StatelessWidget {
  const _HistoryError({required this.onRetry});

  final Future<void> Function() onRetry;

  @override
  Widget build(BuildContext context) => Center(
    child: Padding(
      padding: const EdgeInsets.all(28),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(
            Icons.cloud_off_outlined,
            size: 48,
            color: AppColors.textMuted,
          ),
          const SizedBox(height: 12),
          const Text(
            'History could not be loaded. Check again when ready.',
            textAlign: TextAlign.center,
            style: TextStyle(color: AppColors.textMuted, height: 1.45),
          ),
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

bool _sameDay(DateTime value, DateTime day) =>
    value.year == day.year && value.month == day.month && value.day == day.day;

String _formatGroupDate(DateTime date) {
  const weekdays = [
    'Monday',
    'Tuesday',
    'Wednesday',
    'Thursday',
    'Friday',
    'Saturday',
    'Sunday',
  ];
  const months = [
    'January',
    'February',
    'March',
    'April',
    'May',
    'June',
    'July',
    'August',
    'September',
    'October',
    'November',
    'December',
  ];
  return '${weekdays[date.weekday - 1]}, ${date.day} ${months[date.month - 1]} ${date.year}';
}
