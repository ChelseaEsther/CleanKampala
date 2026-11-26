import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smart_waste_app/features/collector/models/available_report.dart';
import 'package:smart_waste_app/features/collector/models/collection_task.dart';
import 'package:smart_waste_app/features/collector/providers/collector_providers.dart';
import 'package:smart_waste_app/features/collector/repositories/mock_task_repository.dart';
import 'package:smart_waste_app/features/collector/widgets/available_reports_section.dart';

void main() {
  testWidgets(
    'shows review-required report and allows claiming for inspection',
    (tester) async {
      final repository = _QueueRepository([
        _availableReport(claimable: true, reason: null),
      ]);
      await tester.pumpWidget(_app(repository));
      await tester.pumpAndSettle();

      expect(find.text('Unassigned Citizen reports'), findsOneWidget);
      expect(find.text('KMP-2026-QUEUE01'), findsOneWidget);
      expect(find.textContaining('verification required'), findsOneWidget);

      await tester.tap(find.text('KMP-2026-QUEUE01'));
      await tester.pumpAndSettle();
      expect(find.text('Field verification'), findsOneWidget);
      expect(find.textContaining('does not verify the report'), findsOneWidget);
      final claimButton = tester.widget<FilledButton>(
        find.widgetWithText(FilledButton, 'Claim report'),
      );
      expect(claimButton.onPressed, isNotNull);
    },
  );

  testWidgets(
    'claims an eligible report and reports success to the dashboard',
    (tester) async {
      final repository = _QueueRepository([
        _availableReport(claimable: true, reason: null),
      ]);
      var claimReportedToDashboard = false;
      await tester.pumpWidget(
        _app(repository, onClaimed: (_) => claimReportedToDashboard = true),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('KMP-2026-QUEUE01'));
      await tester.pumpAndSettle();
      final claimButton = find.widgetWithText(FilledButton, 'Claim report');
      expect(tester.widget<FilledButton>(claimButton).onPressed, isNotNull);
      await tester.tap(claimButton);
      await tester.pumpAndSettle();

      expect(repository.claimCalls, 1);
      expect(claimReportedToDashboard, isTrue);
    },
  );
}

Widget _app(
  _QueueRepository repository, {
  ValueChanged<CollectionTask>? onClaimed,
}) => ProviderScope(
  overrides: [taskRepositoryProvider.overrideWithValue(repository)],
  child: MaterialApp(
    home: Scaffold(
      body: SingleChildScrollView(
        child: AvailableReportsSection(onClaimed: onClaimed ?? (_) {}),
      ),
    ),
  ),
);

AvailableReport _availableReport({required bool claimable, String? reason}) =>
    AvailableReport(
      id: 'report-id',
      referenceCode: 'KMP-2026-QUEUE01',
      latitude: .31,
      longitude: 32.58,
      placeName: 'Kampala',
      landmark: 'Near the market',
      divisionName: 'Central',
      description: 'Waste beside the market.',
      blocksAccess: false,
      reportedAt: DateTime.utc(2026, 11, 25),
      receivedAt: DateTime.utc(2026, 11, 25, 10),
      aiStatus: AiAnalysisStatus.needsReview,
      aiNeedsReview: true,
      fieldVerificationRequired: true,
      severity: null,
      priorityScore: null,
      priorityLevel: PriorityLevel.unavailable,
      collectionStatus: ReportStatus.reported,
      assignmentStatus: 'unassigned',
      claimable: claimable,
      claimBlockReason: reason,
      originalPhotoPath: '',
    );

class _QueueRepository extends MockTaskRepository {
  _QueueRepository(this.reports);

  final List<AvailableReport> reports;
  int claimCalls = 0;

  @override
  Future<List<AvailableReport>> getAvailableReports() async => reports;

  @override
  Future<CollectionTask> claimReport(String reportId) async {
    claimCalls++;
    await signIn(MockTaskRepository.demoCollector.email, 'demo123');
    return (await getMyAssignedTasks()).first;
  }
}
