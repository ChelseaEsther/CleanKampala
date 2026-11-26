import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smart_waste_app/features/collector/models/collection_task.dart';
import 'package:smart_waste_app/features/collector/models/collector.dart';
import 'package:smart_waste_app/features/collector/pages/task_details_placeholder_page.dart';
import 'package:smart_waste_app/features/collector/providers/collector_providers.dart';
import 'package:smart_waste_app/features/collector/repositories/mock_task_repository.dart';

void main() {
  testWidgets('AI review task requires field verification before start', (
    tester,
  ) async {
    final repository = _VerificationRepository(_task());
    await tester.pumpWidget(_app(repository));
    await tester.pumpAndSettle();

    expect(
      find.text('AI flagged this report for field review'),
      findsOneWidget,
    );
    expect(find.text('Verify waste'), findsOneWidget);
    expect(find.text('Start Collection'), findsNothing);

    await tester.tap(find.text('Verify waste'));
    await tester.pumpAndSettle();
    expect(find.textContaining('waste heap is present there'), findsOneWidget);
    await tester.tap(find.text('Waste is present'));
    await tester.pumpAndSettle();

    expect(repository.verifyCalls, 1);
    expect(find.text('Start Collection'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.textContaining('AI review flag is preserved'),
      260,
    );
    expect(find.textContaining('AI review flag is preserved'), findsOneWidget);

    await tester.tap(find.text('Start Collection'));
    await tester.pumpAndSettle();
    expect(repository.startCalls, 1);
    expect(find.text('Mark as Collected'), findsOneWidget);
  });

  testWidgets('rejection requires a reason and removes collection actions', (
    tester,
  ) async {
    final repository = _VerificationRepository(_task());
    await tester.pumpWidget(_app(repository));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Reject'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Reject report'));
    await tester.pumpAndSettle();
    expect(repository.rejectCalls, 0);

    await tester.enterText(
      find.widgetWithText(TextField, 'Reason required'),
      'Waste was not present at the location.',
    );
    await tester.tap(find.text('Reject report'));
    await tester.pumpAndSettle();

    expect(repository.rejectCalls, 1);
    expect(repository.lastReason, 'Waste was not present at the location.');
    expect(find.text('Start Collection'), findsNothing);
    expect(find.text('Mark as Collected'), findsNothing);
  });
}

Widget _app(_VerificationRepository repository) => ProviderScope(
  overrides: [taskRepositoryProvider.overrideWithValue(repository)],
  child: MaterialApp(home: TaskDetailsPlaceholderPage(task: repository.task)),
);

CollectionTask _task() => CollectionTask(
  id: 'assignment-id',
  referenceCode: 'KMP-2026-FIELD01',
  assignedTeamId: MockTaskRepository.demoTeamId,
  latitude: .31,
  longitude: 32.58,
  placeName: 'Kampala',
  landmark: 'Near the market',
  division: 'Central',
  aiStatus: AiAnalysisStatus.needsReview,
  aiNeedsReview: true,
  priorityScore: null,
  priorityLevel: PriorityLevel.unavailable,
  priorityBreakdown: const [],
  blocksAccess: false,
  reportedAt: DateTime.utc(2026, 11, 25),
  assignedAt: DateTime.utc(2026, 11, 26),
  reportStatus: ReportStatus.assigned,
  assignmentStatus: AssignmentStatus.assigned,
);

class _VerificationRepository extends MockTaskRepository {
  _VerificationRepository(this.task);

  CollectionTask task;
  int verifyCalls = 0;
  int rejectCalls = 0;
  int startCalls = 0;
  String? lastReason;

  @override
  Future<Collector?> getCurrentCollector() async =>
      MockTaskRepository.demoCollector;

  @override
  Future<CollectionTask?> getTaskById(String taskId) async =>
      taskId == task.id ? task : null;

  @override
  Future<CollectionTask> verifyTask(String taskId) async {
    verifyCalls++;
    task = task.copyWith(reportStatus: ReportStatus.verified);
    return task;
  }

  @override
  Future<CollectionTask> rejectTask(
    String taskId, {
    required String reason,
  }) async {
    rejectCalls++;
    lastReason = reason;
    task = task.copyWith(
      reportStatus: ReportStatus.rejected,
      assignmentStatus: AssignmentStatus.cancelled,
    );
    return task;
  }

  @override
  Future<CollectionTask> startTask(String taskId) async {
    startCalls++;
    task = task.copyWith(
      reportStatus: ReportStatus.inProgress,
      assignmentStatus: AssignmentStatus.inProgress,
    );
    return task;
  }
}
