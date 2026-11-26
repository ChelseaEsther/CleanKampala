import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/app_colors.dart';
import '../models/collection_task.dart';
import '../models/task_list_filter.dart';
import '../providers/collector_providers.dart';
import '../widgets/collector_task_card.dart';

class MyTasksPage extends ConsumerStatefulWidget {
  const MyTasksPage({
    super.key,
    required this.filter,
    required this.onFilterChanged,
    required this.onOpenTask,
  });

  final TaskListFilter filter;
  final ValueChanged<TaskListFilter> onFilterChanged;
  final ValueChanged<CollectionTask> onOpenTask;

  @override
  ConsumerState<MyTasksPage> createState() => _MyTasksPageState();
}

class _MyTasksPageState extends ConsumerState<MyTasksPage> {
  final _searchController = TextEditingController();
  String _search = '';

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _refresh() async {
    ref.invalidate(myAssignedTasksProvider);
    try {
      await ref.read(myAssignedTasksProvider.future);
    } catch (_) {
      // The provider's error state is shown with a retry action below.
    }
  }

  @override
  Widget build(BuildContext context) {
    final tasksAsync = ref.watch(myAssignedTasksProvider);
    return Scaffold(
      appBar: AppBar(
        title: const Text('My Tasks'),
        actions: [
          IconButton(
            tooltip: 'Refresh tasks',
            onPressed: _refresh,
            icon: const Icon(Icons.refresh_rounded),
          ),
        ],
      ),
      body: SafeArea(
        top: false,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(18, 4, 18, 10),
              child: TextField(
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
            ),
            SizedBox(
              height: 52,
              child: ListView(
                primary: false,
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 18),
                children: [
                  for (final filter in TaskListFilter.values)
                    Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: ChoiceChip(
                        label: Text(filter.label),
                        selected: widget.filter == filter,
                        onSelected: (_) => widget.onFilterChanged(filter),
                        selectedColor: AppColors.mint,
                        labelStyle: TextStyle(
                          color: widget.filter == filter
                              ? AppColors.forest
                              : AppColors.textMuted,
                          fontWeight: FontWeight.w700,
                        ),
                        side: BorderSide(
                          color: widget.filter == filter
                              ? AppColors.sage
                              : const Color(0xFFE0E5E1),
                        ),
                        showCheckmark: false,
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 4),
            Expanded(
              child: tasksAsync.when(
                loading: () => const Center(
                  child: CircularProgressIndicator(color: AppColors.forest),
                ),
                error: (error, stack) => _TasksError(
                  onRetry: () => ref.invalidate(myAssignedTasksProvider),
                ),
                data: (tasks) => _buildTaskList(tasks),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildTaskList(List<CollectionTask> tasks) {
    final filtered = tasks.where(_matchesFilter).where(_matchesSearch).toList()
      ..sort(_compareTasks);

    if (filtered.isEmpty) {
      final noTeamTasks = tasks.isEmpty && _search.isEmpty;
      return RefreshIndicator(
        color: AppColors.forest,
        onRefresh: _refresh,
        child: ListView(
          primary: false,
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.all(28),
          children: [
            const SizedBox(height: 72),
            Icon(
              noTeamTasks
                  ? Icons.task_alt_rounded
                  : Icons.filter_alt_off_rounded,
              size: 50,
              color: AppColors.sage,
            ),
            const SizedBox(height: 14),
            Text(
              noTeamTasks
                  ? 'All clear! No tasks are currently assigned to your team.'
                  : _search.isNotEmpty
                  ? 'No tasks match your search.'
                  : 'No tasks match this filter.',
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

    return RefreshIndicator(
      color: AppColors.forest,
      onRefresh: _refresh,
      child: ListView.builder(
        primary: false,
        physics: const AlwaysScrollableScrollPhysics(
          parent: BouncingScrollPhysics(),
        ),
        padding: const EdgeInsets.fromLTRB(18, 8, 18, 24),
        itemCount: filtered.length + 1,
        itemBuilder: (context, index) {
          if (index == 0) {
            return Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Text(
                '${filtered.length} ${filtered.length == 1 ? 'task' : 'tasks'}',
                style: const TextStyle(
                  color: AppColors.textMuted,
                  fontWeight: FontWeight.w600,
                ),
              ),
            );
          }
          final task = filtered[index - 1];
          return Padding(
            padding: const EdgeInsets.only(bottom: 11),
            child: CollectorTaskCard(
              task: task,
              onTap: () => widget.onOpenTask(task),
            ),
          );
        },
      ),
    );
  }

  bool _matchesFilter(CollectionTask task) => switch (widget.filter) {
    TaskListFilter.all => true,
    TaskListFilter.assigned =>
      task.assignmentStatus == AssignmentStatus.assigned,
    TaskListFilter.inProgress =>
      task.assignmentStatus == AssignmentStatus.inProgress,
    TaskListFilter.highPriority => task.priorityLevel == PriorityLevel.high,
  };

  bool _matchesSearch(CollectionTask task) {
    if (_search.isEmpty) return true;
    final query = _search.toLowerCase();
    return task.referenceCode.toLowerCase().contains(query) ||
        task.placeName.toLowerCase().contains(query) ||
        task.landmark.toLowerCase().contains(query);
  }

  int _compareTasks(CollectionTask a, CollectionTask b) {
    final priority = _rank(b.priorityLevel).compareTo(_rank(a.priorityLevel));
    if (priority != 0) return priority;
    return a.reportedAt.compareTo(b.reportedAt);
  }

  int _rank(PriorityLevel level) => switch (level) {
    PriorityLevel.high => 3,
    PriorityLevel.medium => 2,
    PriorityLevel.low => 1,
    PriorityLevel.unavailable => 0,
  };
}

class _TasksError extends StatelessWidget {
  const _TasksError({required this.onRetry});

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
            size: 44,
            color: AppColors.textMuted,
          ),
          const SizedBox(height: 12),
          const Text(
            'We couldn’t load your team’s tasks.',
            textAlign: TextAlign.center,
          ),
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
