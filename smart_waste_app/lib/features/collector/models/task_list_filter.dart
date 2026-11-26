enum TaskListFilter { all, assigned, inProgress, highPriority }

extension TaskListFilterLabel on TaskListFilter {
  String get label => switch (this) {
    TaskListFilter.all => 'All',
    TaskListFilter.assigned => 'Assigned',
    TaskListFilter.inProgress => 'In Progress',
    TaskListFilter.highPriority => 'High Priority',
  };
}
