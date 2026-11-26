import 'dart:io';
import 'dart:typed_data';

import '../models/available_report.dart';
import '../models/collection_task.dart';
import '../models/collector.dart';
import 'task_repository.dart';

/// Local demo data only. This mock sign-in is not secure or production-ready.
class MockTaskRepository implements TaskRepository {
  MockTaskRepository({DateTime Function()? clock})
    : _clock = clock ?? (() => DateTime.now()) {
    _tasks = _createTasks(_clock());
  }

  static const demoTeamId = 'nakawa-division-team-a';
  static const demoCollector = Collector(
    id: 'collector-grace-nakato',
    name: 'Grace Nakato',
    email: 'grace.nakato@cleankampala.test',
    teamId: demoTeamId,
    teamName: 'Nakawa Division Team A',
    role: 'Collector',
  );

  final DateTime Function() _clock;
  late List<CollectionTask> _tasks;
  bool _signedIn = false;

  @override
  Future<Uint8List> getPhotoBytes(String photoPath) =>
      File(photoPath).readAsBytes();

  @override
  Future<Collector?> getCurrentCollector() async =>
      _signedIn ? demoCollector : null;

  @override
  Future<Collector> signIn(String email, String password) async {
    await Future<void>.delayed(const Duration(milliseconds: 700));
    final identifier = email.trim().toLowerCase();
    if ((identifier != demoCollector.email && identifier != demoCollector.id) ||
        password != 'demo123') {
      throw const MockCredentialsException();
    }
    _signedIn = true;
    return demoCollector;
  }

  @override
  Future<void> signOut() async {
    _signedIn = false;
  }

  @override
  Future<List<CollectionTask>> getMyAssignedTasks() async => List.unmodifiable(
    _teamTasks.where(
      (task) => task.assignmentStatus != AssignmentStatus.collected,
    ),
  );

  @override
  Future<List<AvailableReport>> getAvailableReports() async => const [];

  @override
  Future<CollectionTask> claimReport(String reportId) async {
    throw UnsupportedError('Report claiming requires the Collector API.');
  }

  @override
  Future<CollectionTask?> getTaskById(String taskId) async =>
      _findOwnedTask(taskId);

  @override
  Future<List<CollectionTask>> getMapTasks() async => List.unmodifiable(
    _teamTasks.where(
      (task) => task.assignmentStatus != AssignmentStatus.collected,
    ),
  );

  @override
  Future<List<CollectionTask>> getCollectionHistory() async =>
      List.unmodifiable(
        _teamTasks.where(
          (task) => task.assignmentStatus == AssignmentStatus.collected,
        ),
      );

  @override
  Future<CollectionTask> startTask(String taskId) async {
    final task = _requireOwnedTask(taskId);
    if (task.assignmentStatus != AssignmentStatus.assigned ||
        task.reportStatus != ReportStatus.verified) {
      throw StateError('Field verification is required before starting.');
    }
    return _replaceTask(
      task.copyWith(
        assignmentStatus: AssignmentStatus.inProgress,
        reportStatus: ReportStatus.inProgress,
        startedAt: _clock(),
      ),
    );
  }

  @override
  Future<CollectionTask> verifyTask(String taskId) async {
    final task = _requireOwnedTask(taskId);
    if (task.assignmentStatus != AssignmentStatus.assigned ||
        task.reportStatus != ReportStatus.assigned) {
      throw StateError('Only an assigned task can be field-verified.');
    }
    return _replaceTask(task.copyWith(reportStatus: ReportStatus.verified));
  }

  @override
  Future<CollectionTask> rejectTask(
    String taskId, {
    required String reason,
  }) async {
    final task = _requireOwnedTask(taskId);
    if (task.assignmentStatus != AssignmentStatus.assigned ||
        task.reportStatus != ReportStatus.assigned ||
        reason.trim().isEmpty) {
      throw StateError('An assigned task and rejection reason are required.');
    }
    return _replaceTask(
      task.copyWith(
        assignmentStatus: AssignmentStatus.cancelled,
        reportStatus: ReportStatus.rejected,
      ),
    );
  }

  @override
  Future<CollectionTask> confirmCollection(
    String taskId, {
    String? afterPhotoPath,
    String? note,
  }) async {
    final task = _requireOwnedTask(taskId);
    if (task.assignmentStatus != AssignmentStatus.inProgress ||
        task.reportStatus != ReportStatus.inProgress) {
      throw StateError('Only an in-progress task can be collected.');
    }
    return _replaceTask(
      task.copyWith(
        assignmentStatus: AssignmentStatus.collected,
        reportStatus: ReportStatus.collected,
        collectedAt: _clock(),
        afterPhotoPath: afterPhotoPath,
        collectionNote: note,
      ),
    );
  }

  List<CollectionTask> get _teamTasks => _tasks
      .where((task) => _signedIn && task.assignedTeamId == demoCollector.teamId)
      .toList(growable: false);

  CollectionTask? _findOwnedTask(String taskId) {
    if (!_signedIn) return null;
    for (final task in _tasks) {
      if (task.id == taskId && task.assignedTeamId == demoCollector.teamId) {
        return task;
      }
    }
    return null;
  }

  CollectionTask _requireOwnedTask(String taskId) {
    final task = _findOwnedTask(taskId);
    if (task == null) {
      throw StateError('Task is unavailable to this collection team.');
    }
    return task;
  }

  CollectionTask _replaceTask(CollectionTask updated) {
    final index = _tasks.indexWhere((task) => task.id == updated.id);
    if (index < 0 || _tasks[index].assignedTeamId != demoCollector.teamId) {
      throw StateError('Task is unavailable to this collection team.');
    }
    _tasks[index] = updated;
    return updated;
  }

  List<CollectionTask> _createTasks(DateTime now) {
    final day = const Duration(days: 1);
    final assigned = now.subtract(const Duration(days: 4));
    final oldReported = now.subtract(const Duration(hours: 96));
    final recentReported = now.subtract(const Duration(hours: 28));

    CollectionTask task({
      required String id,
      required String reference,
      required double lat,
      required double lon,
      required String place,
      required String landmark,
      required PhotoCoverage coverage,
      required int score,
      required PriorityLevel level,
      required List<PriorityFactor> breakdown,
      required bool blocked,
      required DateTime reported,
      ReportStatus status = ReportStatus.assigned,
      AssignmentStatus assignment = AssignmentStatus.assigned,
      DateTime? started,
      DateTime? collected,
      bool resolved = false,
    }) => CollectionTask(
      id: id,
      referenceCode: reference,
      assignedTeamId: demoTeamId,
      latitude: lat,
      longitude: lon,
      placeName: place,
      landmark: landmark,
      division: 'Nakawa',
      coverage: coverage,
      detectionClass: 'waste_heap',
      aiConfidence: .87,
      aiStatus: AiAnalysisStatus.succeeded,
      priorityScore: score,
      priorityLevel: level,
      priorityBreakdown: List.unmodifiable(breakdown),
      blocksAccess: blocked,
      reportedAt: reported,
      assignedAt: assigned,
      startedAt: started,
      collectedAt: collected,
      reportStatus: resolved ? ReportStatus.resolved : status,
      assignmentStatus: assignment,
    );

    final oldHighBreakdown = [
      const PriorityFactor(label: 'High estimated photo coverage', points: 3),
      const PriorityFactor(label: 'Blocking access', points: 2),
      const PriorityFactor(label: 'Report older than 72 hours', points: 1),
    ];
    final oldMediumBreakdown = [
      const PriorityFactor(label: 'Medium estimated photo coverage', points: 2),
      const PriorityFactor(label: 'Blocking access', points: 2),
      const PriorityFactor(label: 'Report older than 72 hours', points: 1),
    ];
    final lowBreakdown = [
      const PriorityFactor(label: 'Low estimated photo coverage', points: 1),
    ];

    return [
      task(
        id: 'task-nak-001',
        reference: 'CK-NK-2401',
        lat: .3648,
        lon: 32.6152,
        place: 'Ntinda',
        landmark: 'Near Ntinda Shopping Centre',
        coverage: PhotoCoverage.high,
        score: 6,
        level: PriorityLevel.high,
        breakdown: oldHighBreakdown,
        blocked: true,
        reported: oldReported,
      ),
      task(
        id: 'task-nak-002',
        reference: 'CK-NK-2402',
        lat: .3372,
        lon: 32.6186,
        place: 'Nakawa',
        landmark: 'Near Nakawa Market',
        coverage: PhotoCoverage.high,
        score: 6,
        level: PriorityLevel.high,
        breakdown: oldHighBreakdown,
        blocked: true,
        reported: oldReported.subtract(day),
      ),
      task(
        id: 'task-nak-003',
        reference: 'CK-NK-2403',
        lat: .3388,
        lon: 32.5980,
        place: 'Bugolobi',
        landmark: 'Near Bugolobi Village Mall',
        coverage: PhotoCoverage.medium,
        score: 5,
        level: PriorityLevel.medium,
        breakdown: oldMediumBreakdown,
        blocked: true,
        reported: oldReported,
      ),
      task(
        id: 'task-nak-004',
        reference: 'CK-NK-2404',
        lat: .3488,
        lon: 32.6037,
        place: 'Naguru',
        landmark: 'Near Naguru Hospital',
        coverage: PhotoCoverage.high,
        score: 5,
        level: PriorityLevel.medium,
        breakdown: const [
          PriorityFactor(label: 'High estimated photo coverage', points: 3),
          PriorityFactor(label: 'Blocking access', points: 2),
        ],
        blocked: true,
        reported: recentReported,
      ),
      task(
        id: 'task-nak-005',
        reference: 'CK-NK-2405',
        lat: .3521,
        lon: 32.6375,
        place: 'Banda',
        landmark: 'Near Banda trading centre',
        coverage: PhotoCoverage.low,
        score: 1,
        level: PriorityLevel.low,
        breakdown: lowBreakdown,
        blocked: false,
        reported: recentReported,
      ),
      task(
        id: 'task-nak-006',
        reference: 'CK-NK-2406',
        lat: .3287,
        lon: 32.6350,
        place: 'Mbuya',
        landmark: 'Near Mbuya II road',
        coverage: PhotoCoverage.high,
        score: 5,
        level: PriorityLevel.medium,
        breakdown: const [
          PriorityFactor(label: 'High estimated photo coverage', points: 3),
          PriorityFactor(label: 'Blocking access', points: 2),
        ],
        blocked: true,
        reported: recentReported,
        status: ReportStatus.inProgress,
        assignment: AssignmentStatus.inProgress,
        started: now.subtract(const Duration(hours: 1)),
      ),
      for (var i = 0; i < 4; i++)
        task(
          id: 'task-nak-history-${i + 1}',
          reference: 'CK-NK-${2301 + i}',
          lat: .345 + (i * .004),
          lon: 32.61 + (i * .003),
          place: ['Nakawa', 'Naguru', 'Ntinda', 'Bugolobi'][i],
          landmark: 'Local collection point ${i + 1}',
          coverage: PhotoCoverage.medium,
          score: 2,
          level: PriorityLevel.low,
          breakdown: const [
            PriorityFactor(label: 'Medium estimated photo coverage', points: 2),
          ],
          blocked: false,
          reported: now.subtract(Duration(days: 10 + i)),
          status: ReportStatus.collected,
          assignment: AssignmentStatus.collected,
          started: now.subtract(Duration(days: 8 + i)),
          collected: now
              .subtract(Duration(days: 8 + i))
              .add(const Duration(hours: 1)),
          resolved: i.isEven,
        ),
    ];
  }
}

class MockCredentialsException implements Exception {
  const MockCredentialsException();

  @override
  String toString() => 'The demo email or password is incorrect.';
}
