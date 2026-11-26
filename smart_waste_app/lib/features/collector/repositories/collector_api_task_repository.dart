import 'dart:math';
import 'dart:io';
import 'dart:typed_data';

import '../models/collection_task.dart';
import '../models/available_report.dart';
import '../models/collector.dart';
import 'task_repository.dart';
import '../services/collector_api_client.dart';
import '../services/collector_token_store.dart';

class CollectorResponseFormatException extends CollectorApiException {
  const CollectorResponseFormatException()
    : super('The API returned task data the Collector app cannot read.');
}

class CollectorApiTaskRepository implements TaskRepository {
  CollectorApiTaskRepository({required this.api, required this.tokens});
  final CollectorApiClient api;
  final CollectorTokenStore tokens;

  @override
  Future<Collector?> getCurrentCollector() async {
    String? token;
    try {
      token = await tokens.read();
    } on CollectorTokenStorageException {
      // A stale/unreadable local token must not block the sign-in screen.
      // This recovery is limited to local storage; API failures still surface.
      await _clearTokenBestEffort();
      return null;
    }
    if (token == null) return null;
    if (token.trim().isEmpty) {
      await _clearTokenBestEffort();
      return null;
    }
    try {
      return _collector(await api.getJson('/v1/collector/me', token: token));
    } on CollectorAuthenticationException {
      await _clearTokenBestEffort();
      return null;
    }
  }

  Future<void> _clearTokenBestEffort() async {
    try {
      await tokens.clear();
    } on CollectorTokenStorageException {
      // The user can still reach sign-in; token writes will report storage
      // failures separately if the platform secure store remains unavailable.
    }
  }

  @override
  Future<Collector> signIn(String email, String password) async {
    final session = await api.postJson('/v1/collector/session', {
      'email': email.trim(),
      'password': password,
    });
    final token = _string(session['access_token']);
    if (token == null || token.isEmpty) {
      throw const CollectorResponseFormatException();
    }
    await tokens.write(token);
    try {
      return _collector(await api.getJson('/v1/collector/me', token: token));
    } catch (_) {
      await tokens.clear();
      rethrow;
    }
  }

  @override
  Future<void> signOut() async {
    final token = await tokens.read();
    try {
      if (token != null && token.isNotEmpty) {
        await api.delete('/v1/collector/session', token: token);
      }
    } finally {
      await tokens.clear();
    }
  }

  @override
  Future<List<CollectionTask>> getMyAssignedTasks() =>
      _loadPages('/v1/collector/tasks');

  @override
  Future<List<AvailableReport>> getAvailableReports() =>
      _loadAvailableReportPages('/v1/collector/available-reports');

  @override
  Future<CollectionTask> claimReport(String reportId) async => _task(
    await api.postJson(
      '/v1/collector/available-reports/$reportId/claim',
      const {},
      token: await _requiredToken(),
    ),
  );

  @override
  Future<List<CollectionTask>> getMapTasks() => getMyAssignedTasks();

  @override
  Future<List<CollectionTask>> getCollectionHistory() =>
      _loadPages('/v1/collector/history');

  Future<List<CollectionTask>> _loadPages(String path) async {
    final token = await _requiredToken();
    final result = <CollectionTask>[];
    var offset = 0;
    var total = 0;
    do {
      final page = await api.getJson(
        path,
        token: token,
        query: {'limit': '100', 'offset': '$offset'},
      );
      final items = page['items'];
      if (items is! List) throw const CollectorResponseFormatException();
      total = _integer(page['total']) ?? items.length;
      result.addAll(items.map((item) => _task(_object(item))));
      offset += items.length;
      if (items.isEmpty) break;
    } while (offset < total);
    return List.unmodifiable(result);
  }

  Future<List<AvailableReport>> _loadAvailableReportPages(String path) async {
    final token = await _requiredToken();
    final result = <AvailableReport>[];
    var offset = 0;
    var total = 0;
    do {
      final page = await api.getJson(
        path,
        token: token,
        query: {'limit': '100', 'offset': '$offset'},
      );
      final items = page['items'];
      if (items is! List) throw const CollectorResponseFormatException();
      total = _integer(page['total']) ?? items.length;
      result.addAll(items.map((item) => _availableReport(_object(item))));
      offset += items.length;
      if (items.isEmpty) break;
    } while (offset < total);
    return List.unmodifiable(result);
  }

  @override
  Future<CollectionTask?> getTaskById(String taskId) async {
    final token = await _requiredToken();
    try {
      return _task(
        await api.getJson('/v1/collector/tasks/$taskId', token: token),
      );
    } on CollectorApiException catch (error) {
      if (error.statusCode == 404) return null;
      rethrow;
    }
  }

  @override
  Future<CollectionTask> startTask(String taskId) async => _task(
    await api.postJson(
      '/v1/collector/tasks/$taskId/start',
      const {},
      token: await _requiredToken(),
    ),
  );

  @override
  Future<CollectionTask> verifyTask(String taskId) async => _task(
    await api.postJson('/v1/collector/tasks/$taskId/verify', const {
      'waste_found': true,
    }, token: await _requiredToken()),
  );

  @override
  Future<CollectionTask> rejectTask(
    String taskId, {
    required String reason,
  }) async {
    final cleanedReason = reason.trim();
    if (cleanedReason.isEmpty || cleanedReason.length > 900) {
      throw const CollectorApiException(
        'Provide a rejection reason of 1 to 900 characters.',
      );
    }
    return _task(
      await api.postJson('/v1/collector/tasks/$taskId/reject', {
        'reason': cleanedReason,
      }, token: await _requiredToken()),
    );
  }

  @override
  Future<CollectionTask> confirmCollection(
    String taskId, {
    String? afterPhotoPath,
    String? note,
  }) async {
    final cleanedNote = note?.trim();
    if (cleanedNote != null && cleanedNote.length > 200) {
      throw const CollectorApiException(
        'Collection notes must be 200 characters or fewer.',
      );
    }
    try {
      return _task(
        await api.postCollection(
          path: '/v1/collector/tasks/$taskId/collection',
          token: await _requiredToken(),
          idempotencyKey: _uuidV4(),
          note: cleanedNote == null || cleanedNote.isEmpty ? null : cleanedNote,
          photoPath: afterPhotoPath,
        ),
      );
    } on FileSystemException {
      throw const CollectorApiException(
        'The selected photo is unavailable. Choose it again and retry.',
      );
    }
  }

  @override
  Future<Uint8List> getPhotoBytes(String photoPath) async {
    final token = await _requiredToken();
    final uri = Uri.tryParse(photoPath);
    final path = uri != null && uri.hasAuthority
        ? '${uri.path}${uri.hasQuery ? '?${uri.query}' : ''}'
        : photoPath;
    if (!path.startsWith('/v1/collector/tasks/') &&
        !path.startsWith('/v1/collector/available-reports/')) {
      throw const CollectorResponseFormatException();
    }
    return api.getProtectedPhoto(path, token: token);
  }

  Future<String> _requiredToken() async {
    final token = await tokens.read();
    if (token == null || token.isEmpty) {
      throw const CollectorAuthenticationException();
    }
    return token;
  }

  static Collector _collector(Map<String, dynamic> data) {
    final team = _object(data['team']);
    return Collector(
      id: _requiredString(data['id']),
      name: _requiredString(data['name']),
      email: _requiredString(data['email']),
      role: _requiredString(data['role']),
      teamId: _requiredString(team['id']),
      teamName: _requiredString(team['name']),
    );
  }

  static CollectionTask _task(Map<String, dynamic> data) {
    final ai = _object(data['ai']);
    final breakdown = data['priority_breakdown'];
    final breakdownMap = breakdown is Map<String, dynamic>
        ? breakdown
        : const <String, dynamic>{};
    final coverageValue =
        _number(ai['coverage_ratio']) ??
        _number(breakdownMap['coverage_ratio']);
    final coverage =
        coverageValue == null ||
            !coverageValue.isFinite ||
            coverageValue < 0 ||
            coverageValue > 1
        ? null
        : PhotoCoverage.values[_coverageIndex(coverageValue)];
    final severityPoints = _integer(breakdownMap['severity_points']);
    final accessPoints = _integer(breakdownMap['blocks_access_points']);
    final agePoints = _integer(breakdownMap['age_bonus_points']);
    final factors = <PriorityFactor>[
      if (severityPoints != null)
        PriorityFactor(label: 'AI severity', points: severityPoints),
      if (accessPoints != null)
        PriorityFactor(label: 'Access obstruction', points: accessPoints),
      if (agePoints != null)
        PriorityFactor(label: 'Report age', points: agePoints),
    ];
    final reportStatus = switch (data['report_status']) {
      'reported' => ReportStatus.reported,
      'verified' => ReportStatus.verified,
      'assigned' => ReportStatus.assigned,
      'in_progress' => ReportStatus.inProgress,
      'collected' => ReportStatus.collected,
      'resolved' => ReportStatus.resolved,
      'rejected' => ReportStatus.rejected,
      _ => throw const CollectorResponseFormatException(),
    };
    final assignmentStatus = switch (data['assignment_status']) {
      'assigned' => AssignmentStatus.assigned,
      'accepted' => AssignmentStatus.accepted,
      'in_progress' => AssignmentStatus.inProgress,
      'completed' => AssignmentStatus.collected,
      'cancelled' => AssignmentStatus.cancelled,
      _ => throw const CollectorResponseFormatException(),
    };
    final aiStatus = switch (ai['status']) {
      'queued' => AiAnalysisStatus.queued,
      'processing' => AiAnalysisStatus.processing,
      'succeeded' => AiAnalysisStatus.succeeded,
      'needs_review' => AiAnalysisStatus.needsReview,
      'failed' => AiAnalysisStatus.failed,
      'unavailable' => AiAnalysisStatus.unavailable,
      _ => throw const CollectorResponseFormatException(),
    };
    final priorityLevel = switch (data['priority_level']) {
      'low' => PriorityLevel.low,
      'medium' => PriorityLevel.medium,
      'high' => PriorityLevel.high,
      null => PriorityLevel.unavailable,
      _ => throw const CollectorResponseFormatException(),
    };
    return CollectionTask(
      id: _requiredString(data['id']),
      referenceCode: _requiredString(data['reference_code']),
      assignedTeamId: _requiredString(data['team_id']),
      latitude: _requiredNumber(data['latitude']),
      longitude: _requiredNumber(data['longitude']),
      placeName: _string(data['place_name']) ?? '',
      landmark: _string(data['landmark']) ?? '',
      division: _string(data['division_name']) ?? '',
      coverage: coverage,
      detectionClass: _string(ai['waste_category']),
      aiConfidence: _number(ai['confidence']),
      aiStatus: aiStatus,
      aiNeedsReview: ai['needs_review'] == true,
      priorityScore: _integer(data['priority_score']),
      priorityLevel: priorityLevel,
      priorityBreakdown: List.unmodifiable(factors),
      blocksAccess: data['blocks_access'] == true,
      reportedAt: _date(data['reported_at']),
      assignedAt: _date(data['assigned_at']),
      startedAt: _optionalDate(data['started_at']),
      collectedAt: _optionalDate(data['collected_at']),
      reportStatus: reportStatus,
      assignmentStatus: assignmentStatus,
      originalPhotoPath: _string(data['original_photo_url']),
      afterPhotoPath: _string(data['after_photo_url']),
      collectionNote: _string(data['collection_note']),
    );
  }

  static AvailableReport _availableReport(Map<String, dynamic> data) {
    try {
      return AvailableReport.fromJson(data);
    } on FormatException {
      throw const CollectorResponseFormatException();
    }
  }

  static int _coverageIndex(double value) => value < .20
      ? 0
      : value < .50
      ? 1
      : 2;
  static String _uuidV4() {
    final random = Random.secure();
    final bytes = List<int>.generate(16, (_) => random.nextInt(256));
    bytes[6] = (bytes[6] & 0x0f) | 0x40;
    bytes[8] = (bytes[8] & 0x3f) | 0x80;
    final hex = bytes
        .map((byte) => byte.toRadixString(16).padLeft(2, '0'))
        .join();
    return '${hex.substring(0, 8)}-${hex.substring(8, 12)}-${hex.substring(12, 16)}-${hex.substring(16, 20)}-${hex.substring(20)}';
  }

  static Map<String, dynamic> _object(Object? value) =>
      value is Map<String, dynamic>
      ? value
      : throw const CollectorResponseFormatException();
  static String _requiredString(Object? value) =>
      _string(value) ?? (throw const CollectorResponseFormatException());
  static String? _string(Object? value) => value is String ? value : null;
  static int? _integer(Object? value) => value is int
      ? value
      : value is num
      ? value.toInt()
      : null;
  static double? _number(Object? value) =>
      value is num ? value.toDouble() : null;
  static double _requiredNumber(Object? value) =>
      _number(value) ?? (throw const CollectorResponseFormatException());
  static DateTime _date(Object? value) =>
      DateTime.tryParse(_requiredString(value)) ??
      (throw const CollectorResponseFormatException());
  static DateTime? _optionalDate(Object? value) =>
      value == null ? null : _date(value);
}
