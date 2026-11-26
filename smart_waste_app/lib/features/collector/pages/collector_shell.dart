import 'package:flutter/material.dart';

import '../../../core/app_colors.dart';
import '../models/collection_task.dart';
import '../models/collector.dart';
import '../models/task_list_filter.dart';
import 'collector_map_page.dart';
import 'my_tasks_page.dart';
import 'task_history_page.dart';
import 'task_details_placeholder_page.dart';
import 'team_dashboard_page.dart';

class CollectorShell extends StatefulWidget {
  const CollectorShell({super.key, required this.collector});

  final Collector collector;

  @override
  State<CollectorShell> createState() => _CollectorShellState();
}

class _CollectorShellState extends State<CollectorShell> {
  int _selectedIndex = 0;
  TaskListFilter _taskFilter = TaskListFilter.all;
  bool _mapOpened = false;

  void _openTasks(TaskListFilter filter) {
    setState(() {
      _taskFilter = filter;
      _selectedIndex = 1;
    });
  }

  void _openTab(int index) => setState(() {
    _selectedIndex = index;
    if (index == 2) _mapOpened = true;
  });

  void _openTask(CollectionTask task) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => TaskDetailsPlaceholderPage(task: task),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    body: IndexedStack(
      index: _selectedIndex,
      children: [
        TeamDashboardPage(
          collector: widget.collector,
          onOpenTasks: _openTasks,
          onOpenMap: () => _openTab(2),
          onOpenTask: _openTask,
        ),
        MyTasksPage(
          filter: _taskFilter,
          onFilterChanged: (filter) => setState(() => _taskFilter = filter),
          onOpenTask: _openTask,
        ),
        _mapOpened
            ? CollectorMapPage(
                collector: widget.collector,
                onOpenTask: _openTask,
              )
            : const _ComingSoonPage(
                title: 'Map',
                message: 'Open the Map tab to view team task locations.',
                icon: Icons.map_outlined,
              ),
        TaskHistoryPage(collector: widget.collector, onOpenTask: _openTask),
      ],
    ),
    bottomNavigationBar: NavigationBarTheme(
      data: NavigationBarThemeData(
        backgroundColor: Colors.white,
        indicatorColor: AppColors.mint,
        height: 70,
        labelTextStyle: WidgetStateProperty.resolveWith((states) {
          final selected = states.contains(WidgetState.selected);
          return TextStyle(
            fontSize: 12,
            fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
            color: selected ? AppColors.forest : AppColors.textMuted,
          );
        }),
        iconTheme: WidgetStateProperty.resolveWith((states) {
          final selected = states.contains(WidgetState.selected);
          return IconThemeData(
            color: selected ? AppColors.forest : AppColors.textMuted,
          );
        }),
      ),
      child: NavigationBar(
        selectedIndex: _selectedIndex,
        onDestinationSelected: _openTab,
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.dashboard_outlined),
            selectedIcon: Icon(Icons.dashboard_rounded),
            label: 'Dashboard',
          ),
          NavigationDestination(
            icon: Icon(Icons.assignment_outlined),
            selectedIcon: Icon(Icons.assignment_rounded),
            label: 'Tasks',
          ),
          NavigationDestination(
            icon: Icon(Icons.map_outlined),
            selectedIcon: Icon(Icons.map_rounded),
            label: 'Map',
          ),
          NavigationDestination(
            icon: Icon(Icons.history_outlined),
            selectedIcon: Icon(Icons.history_rounded),
            label: 'History',
          ),
        ],
      ),
    ),
  );
}

class _ComingSoonPage extends StatelessWidget {
  const _ComingSoonPage({
    required this.title,
    required this.message,
    required this.icon,
  });

  final String title;
  final String message;
  final IconData icon;

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(title)),
    body: Center(
      child: Padding(
        padding: const EdgeInsets.all(28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 76,
              height: 76,
              decoration: const BoxDecoration(
                color: AppColors.mint,
                shape: BoxShape.circle,
              ),
              child: Icon(icon, size: 36, color: AppColors.forest),
            ),
            const SizedBox(height: 18),
            Text(
              title,
              style: Theme.of(context).textTheme.titleLarge?.copyWith(
                fontWeight: FontWeight.w800,
                color: AppColors.forest,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              message,
              textAlign: TextAlign.center,
              style: const TextStyle(color: AppColors.textMuted, height: 1.5),
            ),
          ],
        ),
      ),
    ),
  );
}
