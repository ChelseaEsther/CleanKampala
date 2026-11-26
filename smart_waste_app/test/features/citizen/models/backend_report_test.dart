import 'package:flutter_test/flutter_test.dart';
import 'package:smart_waste_app/features/citizen/models/backend_report.dart';
import 'package:smart_waste_app/features/citizen/models/my_report.dart';

void main() {
  test('parses a successful submission and duplicate replay', () {
    final report = BackendReport.fromSubmission({
      'report': {
        'id': 'server-id',
        'reference_code': 'KMP-2026-ABCDEF0123',
        'ai_status': 'queued',
        'collection_status': 'reported',
      },
      'citizen_token': null,
      'duplicate': true,
    });

    expect(report.id, 'server-id');
    expect(report.referenceCode, 'KMP-2026-ABCDEF0123');
    expect(report.aiStatus, 'queued');
    expect(report.collectionStatus, 'reported');
    expect(report.duplicate, isTrue);
  });

  test('parses persisted priority fields from the backend report', () {
    final report = BackendReport.fromJson({
      'id': 'server-id',
      'reference_code': 'KMP-2026-ABCDEF0123',
      'ai_status': 'succeeded',
      'collection_status': 'reported',
      'severity': 'high',
      'priority_score': 84.5,
      'priority_level': 'High',
      'assigned_team_id': null,
    });

    expect(report.severity, 'high');
    expect(report.priorityScore, 84.5);
    expect(report.priorityLevel, 'High');
    expect(report.assignedTeamId, isNull);
  });

  test('missing or null priority fields remain unavailable', () {
    final report = BackendReport.fromJson({
      'id': 'server-id',
      'reference_code': 'KMP-2026-ABCDEF0123',
      'ai_status': 'needs_review',
      'collection_status': 'reported',
      'severity': null,
      'priority_score': null,
      'priority_level': null,
    });

    expect(report.severity, isNull);
    expect(report.priorityScore, isNull);
    expect(report.priorityLevel, isNull);
    expect(report.assignedTeamId, isNull);
  });

  test('rejects malformed backend report responses', () {
    expect(
      () => BackendReport.fromSubmission({'report': {}, 'duplicate': false}),
      throwsA(isA<FormatException>()),
    );
    expect(
      () => BackendReport.fromSubmission({'report': 'invalid'}),
      throwsA(isA<FormatException>()),
    );
  });

  test('maps all backend collection statuses, including rejected', () {
    expect(ReportStatus.fromBackend('reported'), ReportStatus.processing);
    expect(ReportStatus.fromBackend('verified'), ReportStatus.verified);
    expect(ReportStatus.fromBackend('assigned'), ReportStatus.assigned);
    expect(ReportStatus.fromBackend('in_progress'), ReportStatus.assigned);
    expect(ReportStatus.fromBackend('collected'), ReportStatus.collected);
    expect(ReportStatus.fromBackend('resolved'), ReportStatus.resolved);
    expect(ReportStatus.fromBackend('rejected'), ReportStatus.rejected);
    expect(ReportStatus.rejected.label, 'Rejected');
    expect(ReportStatus.rejected.trackerStep, 0);
  });

  test(
    'separates completed AI analysis from review, verification, and assignment',
    () {
      expect(
        ReportStatus.fromBackend('reported', aiStatus: 'succeeded'),
        ReportStatus.analysisComplete,
      );
      expect(
        ReportStatus.fromBackend('reported', aiStatus: 'needs_review'),
        ReportStatus.reviewRequired,
      );
      expect(
        ReportStatus.fromBackend('reported', aiStatus: 'succeeded').label,
        'AI analysis complete',
      );
      expect(
        ReportStatus.fromBackend('verified', aiStatus: 'succeeded'),
        ReportStatus.verified,
      );
      expect(
        ReportStatus.fromBackend('reported', aiStatus: 'succeeded'),
        isNot(ReportStatus.verified),
      );
      expect(
        ReportStatus.fromBackend('reported', aiStatus: 'succeeded'),
        isNot(ReportStatus.assigned),
      );
      expect(
        ReportStatus.fromBackend('assigned', aiStatus: 'succeeded'),
        ReportStatus.assigned,
      );
    },
  );

  test('retains backend status and location confirmation in local maps', () {
    final report = MyReport(
      id: 'local-id',
      photoPath: '/local/photo.jpg',
      latitude: 0,
      longitude: 32,
      blocksAccess: false,
      reportedAt: DateTime.utc(2026),
      backendStatus: 'rejected',
      backendAiStatus: 'queued',
      locationSource: 'manual_pin',
      syncErrorCode: 'example_safe_code',
    );
    final restored = MyReport.fromMap(report.toMap());
    expect(restored.backendStatus, 'rejected');
    expect(restored.backendAiStatus, 'queued');
    expect(restored.locationSource, 'manual_pin');
    expect(restored.syncErrorCode, 'example_safe_code');
    expect(restored.status, ReportStatus.processing);
  });
}
