import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;
import 'package:smart_waste_app/features/collector/models/collection_task.dart';
import 'package:smart_waste_app/features/collector/models/available_report.dart';
import 'package:smart_waste_app/features/collector/providers/collector_providers.dart';
import 'package:smart_waste_app/features/collector/repositories/collector_api_task_repository.dart';
import 'package:smart_waste_app/features/collector/services/collector_api_client.dart';
import 'package:smart_waste_app/features/collector/services/collector_api_config.dart';
import 'package:smart_waste_app/features/collector/services/collector_token_store.dart';

void main() {
  late _FakeClient client;
  late _MemoryTokenStore tokens;
  late CollectorApiTaskRepository repository;

  setUp(() {
    client = _FakeClient();
    tokens = _MemoryTokenStore();
    final api = CollectorApiClient(
      config: CollectorApiConfig.forTesting('https://api.example.test'),
      tokenStore: tokens,
      client: client,
    );
    repository = CollectorApiTaskRepository(api: api, tokens: tokens);
  });

  test(
    'no saved token opens the unauthenticated path without an API request',
    () async {
      expect(await repository.getCurrentCollector(), isNull);
      expect(client.requests, isEmpty);
    },
  );

  test(
    'valid saved token restores the Collector from authenticated /me',
    () async {
      tokens.value = 'saved-token';
      client.respond('/v1/collector/me', _collectorJson);

      final collector = await repository.getCurrentCollector();

      expect(collector?.id, 'collector-id');
      expect(collector?.teamId, 'team-id-from-api');
      expect(client.requests.single.method, 'GET');
      expect(client.requests.single.url.path, '/v1/collector/me');
      expect(
        client.requests.single.headers['authorization'],
        'Bearer saved-token',
      );
    },
  );

  test('startup provider restores a valid saved Collector session', () async {
    tokens.value = 'saved-token';
    client.respond('/v1/collector/me', _collectorJson);
    final container = ProviderContainer(
      overrides: [taskRepositoryProvider.overrideWithValue(repository)],
    );
    addTearDown(container.dispose);

    final collector = await container.read(currentCollectorProvider.future);

    expect(collector?.id, 'collector-id');
    expect(client.requests.single.url.path, '/v1/collector/me');
    expect(
      client.requests.single.headers['authorization'],
      'Bearer saved-token',
    );
  });

  test('expired saved token is cleared and returns to sign-in', () async {
    tokens.value = 'expired-token';
    client.status('/v1/collector/me', 401, {'detail': 'Unauthorized'});

    expect(await repository.getCurrentCollector(), isNull);
    expect(tokens.value, isNull);
    expect(client.requests.single.url.path, '/v1/collector/me');
  });

  test(
    '401 still returns to sign-in if secure deletion of an expired token fails',
    () async {
      tokens.value = 'expired-token';
      tokens.clearError = const CollectorTokenStorageException(
        'secure storage',
      );
      client.status('/v1/collector/me', 401, {'detail': 'Unauthorized'});

      expect(await repository.getCurrentCollector(), isNull);
      expect(tokens.value, 'expired-token');
    },
  );

  test(
    'unreadable saved token is cleared and does not block sign-in',
    () async {
      tokens.readError = const CollectorTokenStorageException('secure storage');

      expect(await repository.getCurrentCollector(), isNull);
      expect(tokens.clearCalls, 1);
      expect(client.requests, isEmpty);
    },
  );

  test(
    'API transport failure remains visible instead of becoming signed out',
    () async {
      tokens.value = 'saved-token';
      client.failure = http.ClientException('transport failed');

      await expectLater(
        repository.getCurrentCollector(),
        throwsA(
          isA<CollectorApiException>().having(
            (error) => error.message,
            'message',
            contains('Could not reach the CleanKampala API'),
          ),
        ),
      );
      expect(tokens.value, 'saved-token');
    },
  );

  test(
    'TLS I/O failures use the connection error instead of a generic gate error',
    () async {
      tokens.value = 'saved-token';
      client.failure = HandshakeException('TLS handshake failed');

      await expectLater(
        repository.getCurrentCollector(),
        throwsA(
          isA<CollectorApiException>().having(
            (error) => error.message,
            'message',
            contains('Could not reach the CleanKampala API'),
          ),
        ),
      );
    },
  );

  test('sign-in stores token and takes collector identity from /me', () async {
    client.respond('/v1/collector/session', {
      'access_token': 'test-token',
      'token_type': 'bearer',
      'expires_at': '2026-11-26T12:00:00Z',
      'collector': {'id': 'untrusted-login-profile'},
    });
    client.respond('/v1/collector/me', _collectorJson);

    final collector = await repository.signIn(
      'member@example.test',
      'password',
    );

    expect(tokens.value, 'test-token');
    expect(collector.id, 'collector-id');
    expect(collector.teamId, 'team-id-from-api');
    expect(collector.teamName, 'Team from API');
    final loginRequest = client.requests.first as http.Request;
    expect(loginRequest.body, contains('"email":"member@example.test"'));
    expect(client.requests.first.headers['authorization'], isNull);
    expect(client.requests.last.headers['authorization'], 'Bearer test-token');
    expect(client.requests.last.url.path, '/v1/collector/me');
  });

  test(
    'team task page maps backend values and nullable priority honestly',
    () async {
      tokens.value = 'valid-token';
      client.respond('/v1/collector/tasks', {
        'items': [_taskJson()],
        'total': 1,
        'limit': 100,
        'offset': 0,
      });

      final tasks = await repository.getMyAssignedTasks();

      expect(tasks, hasLength(1));
      expect(tasks.single.id, 'assignment-id');
      expect(tasks.single.assignedTeamId, 'server-team-id');
      expect(tasks.single.assignmentStatus, AssignmentStatus.assigned);
      expect(tasks.single.reportStatus, ReportStatus.assigned);
      expect(tasks.single.priorityLevel, PriorityLevel.unavailable);
      expect(tasks.single.priorityScore, isNull);
      expect(tasks.single.requiresReview, isTrue);
      expect(client.requests.single.url.queryParameters['limit'], '100');
      expect(
        client.requests.single.headers['authorization'],
        'Bearer valid-token',
      );
    },
  );

  test(
    'loads shared available reports with priority and review state',
    () async {
      tokens.value = 'valid-token';
      client.respond('/v1/collector/available-reports', {
        'items': [_availableReportJson()],
        'total': 1,
        'limit': 100,
        'offset': 0,
      });

      final reports = await repository.getAvailableReports();

      expect(reports, hasLength(1));
      expect(reports.single, isA<AvailableReport>());
      expect(reports.single.referenceCode, 'KMP-2026-QUEUE01');
      expect(reports.single.priorityScore, 8);
      expect(reports.single.priorityLevel, PriorityLevel.high);
      expect(reports.single.aiNeedsReview, isFalse);
      expect(reports.single.fieldVerificationRequired, isTrue);
      expect(reports.single.claimable, isTrue);
      expect(
        client.requests.single.headers['authorization'],
        'Bearer valid-token',
      );
    },
  );

  test(
    'claim uses report id and authenticated backend team identity',
    () async {
      tokens.value = 'valid-token';
      client.respond(
        '/v1/collector/available-reports/report-id/claim',
        _taskJson(),
      );

      final task = await repository.claimReport('report-id');

      expect(client.requests.single.method, 'POST');
      expect(
        client.requests.single.url.path,
        '/v1/collector/available-reports/report-id/claim',
      );
      expect(
        client.requests.single.headers['authorization'],
        'Bearer valid-token',
      );
      expect(task.assignmentStatus, AssignmentStatus.assigned);
    },
  );

  test(
    'claim displays the backend conflict reason when another team won',
    () async {
      tokens.value = 'valid-token';
      client.status('/v1/collector/available-reports/report-id/claim', 409, {
        'detail': 'This report has already been claimed by a team.',
      });

      await expectLater(
        repository.claimReport('report-id'),
        throwsA(
          isA<CollectorApiException>().having(
            (error) => error.message,
            'message',
            contains('already been claimed'),
          ),
        ),
      );
    },
  );

  test(
    'collection uses multipart fields and a UUID idempotency header',
    () async {
      tokens.value = 'valid-token';
      client.respond(
        '/v1/collector/tasks/assignment-id/collection',
        _taskJson(
          assignmentStatus: 'completed',
          reportStatus: 'collected',
          collectedAt: '2026-11-26T10:00:00Z',
          needsReview: false,
        ),
      );

      final updated = await repository.confirmCollection(
        'assignment-id',
        note: 'Collected safely.',
      );

      final request = client.requests.single;
      expect(request, isA<http.MultipartRequest>());
      final multipart = request as http.MultipartRequest;
      expect(multipart.headers['Authorization'], 'Bearer valid-token');
      expect(
        multipart.headers['Idempotency-Key'],
        matches(
          RegExp(
            r'^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$',
          ),
        ),
      );
      expect(multipart.fields['note'], 'Collected safely.');
      expect(multipart.fields.containsKey('after_photo'), isFalse);
      expect(updated.reportStatus, ReportStatus.collected);
    },
  );

  test('optional after photo is sent as after_photo multipart file', () async {
    tokens.value = 'valid-token';
    client.respond(
      '/v1/collector/tasks/assignment-id/collection',
      _taskJson(
        assignmentStatus: 'completed',
        reportStatus: 'collected',
        collectedAt: '2026-11-26T10:00:00Z',
        needsReview: false,
      ),
    );
    final folder = await Directory.systemTemp.createTemp(
      'collector-photo-test-',
    );
    final photo = File('${folder.path}${Platform.pathSeparator}after.jpg');
    await photo.writeAsBytes([0xff, 0xd8, 0xff, 0xd9]);
    try {
      await repository.confirmCollection(
        'assignment-id',
        afterPhotoPath: photo.path,
      );
      final multipart = client.requests.single as http.MultipartRequest;
      expect(multipart.files, hasLength(1));
      expect(multipart.files.single.field, 'after_photo');
      expect(multipart.files.single.filename, 'after.jpg');
    } finally {
      await folder.delete(recursive: true);
    }
  });

  test(
    'expired token is removed and reported as authentication failure',
    () async {
      tokens.value = 'expired-token';
      client.status('/v1/collector/tasks', 401, {'detail': 'expired'});

      await expectLater(
        repository.getMyAssignedTasks(),
        throwsA(isA<CollectorAuthenticationException>()),
      );
      expect(tokens.value, isNull);
    },
  );

  test(
    'collection note over 200 characters is rejected before request',
    () async {
      tokens.value = 'valid-token';
      await expectLater(
        repository.confirmCollection('assignment-id', note: 'x' * 201),
        throwsA(isA<CollectorApiException>()),
      );
      expect(client.requests, isEmpty);
    },
  );

  test('start uses assignment endpoint and maps the transition', () async {
    tokens.value = 'valid-token';
    client.respond(
      '/v1/collector/tasks/assignment-id/start',
      _taskJson(
        assignmentStatus: 'in_progress',
        reportStatus: 'in_progress',
        needsReview: false,
      ),
    );

    final task = await repository.startTask('assignment-id');

    expect(client.requests.single.method, 'POST');
    expect(task.assignmentStatus, AssignmentStatus.inProgress);
    expect(task.reportStatus, ReportStatus.inProgress);
  });

  test(
    'field verification confirms the waste and maps verified status',
    () async {
      tokens.value = 'valid-token';
      client.respond(
        '/v1/collector/tasks/assignment-id/verify',
        _taskJson(reportStatus: 'verified'),
      );

      final updated = await repository.verifyTask('assignment-id');

      final request = client.requests.single as http.Request;
      expect(request.method, 'POST');
      expect(request.url.path, '/v1/collector/tasks/assignment-id/verify');
      expect(request.body, '{"waste_found":true}');
      expect(request.headers['authorization'], 'Bearer valid-token');
      expect(updated.reportStatus, ReportStatus.verified);
      expect(updated.requiresReview, isTrue);
    },
  );

  test(
    'rejection sends a required reason and maps cancelled assignment',
    () async {
      tokens.value = 'valid-token';
      client.respond(
        '/v1/collector/tasks/assignment-id/reject',
        _taskJson(assignmentStatus: 'cancelled', reportStatus: 'rejected'),
      );

      final updated = await repository.rejectTask(
        'assignment-id',
        reason: '  Waste was not present.  ',
      );

      final request = client.requests.single as http.Request;
      expect(request.url.path, '/v1/collector/tasks/assignment-id/reject');
      expect(request.body, '{"reason":"Waste was not present."}');
      expect(updated.reportStatus, ReportStatus.rejected);
      expect(updated.assignmentStatus, AssignmentStatus.cancelled);
    },
  );

  test('reject refuses an empty reason before making a request', () async {
    tokens.value = 'valid-token';
    await expectLater(
      repository.rejectTask('assignment-id', reason: '  '),
      throwsA(isA<CollectorApiException>()),
    );
    expect(client.requests, isEmpty);
  });

  test('history loads from the authenticated team history endpoint', () async {
    tokens.value = 'valid-token';
    client.respond('/v1/collector/history', {
      'items': [
        _taskJson(
          assignmentStatus: 'completed',
          reportStatus: 'resolved',
          collectedAt: '2026-11-26T10:00:00Z',
          needsReview: false,
        ),
      ],
      'total': 1,
      'limit': 100,
      'offset': 0,
    });

    final history = await repository.getCollectionHistory();

    expect(client.requests.single.url.path, '/v1/collector/history');
    expect(
      client.requests.single.headers['authorization'],
      'Bearer valid-token',
    );
    expect(history.single.assignmentStatus, AssignmentStatus.collected);
    expect(history.single.reportStatus, ReportStatus.resolved);
    expect(history.single.collectedAt, DateTime.parse('2026-11-26T10:00:00Z'));
  });

  test('sign-out revokes the backend session and clears local token', () async {
    tokens.value = 'valid-token';
    client.status('/v1/collector/session', 204, {});

    await repository.signOut();

    expect(client.requests.single.method, 'DELETE');
    expect(
      client.requests.single.headers['authorization'],
      'Bearer valid-token',
    );
    expect(tokens.value, isNull);
  });
}

const _collectorJson = {
  'id': 'collector-id',
  'name': 'Collector Name',
  'email': 'member@example.test',
  'role': 'collector',
  'team': {
    'id': 'team-id-from-api',
    'name': 'Team from API',
    'division_id': null,
    'division_name': null,
  },
};

Map<String, Object?> _taskJson({
  String assignmentStatus = 'assigned',
  String reportStatus = 'assigned',
  String? collectedAt,
  bool needsReview = true,
}) => {
  'id': 'assignment-id',
  'report_id': 'report-id',
  'reference_code': 'CK-1',
  'team_id': 'server-team-id',
  'assignment_status': assignmentStatus,
  'report_status': reportStatus,
  'latitude': 0.31,
  'longitude': 32.58,
  'location_source': 'gps',
  'gps_accuracy_m': null,
  'place_name': 'Kampala',
  'landmark': null,
  'division_id': null,
  'division_name': null,
  'description': null,
  'blocks_access': false,
  'reported_at': '2026-11-25T10:00:00Z',
  'received_at': '2026-11-25T10:01:00Z',
  'assigned_at': '2026-11-25T10:10:00Z',
  'started_at': null,
  'collected_at': collectedAt,
  'ai': {
    'status': 'succeeded',
    'needs_review': needsReview,
    'waste_category': null,
    'confidence': null,
    'coverage_ratio': null,
    'severity': null,
    'detection_count': 0,
    'detections': <Object>[],
    'processed_at': null,
  },
  'priority_score': null,
  'priority_level': null,
  'priority_breakdown': null,
  'original_photo_url': '/v1/collector/tasks/assignment-id/photos/original',
  'after_photo_url': null,
  'collection_note': null,
};

Map<String, Object?> _availableReportJson({
  String aiStatus = 'succeeded',
  bool needsReview = false,
  bool claimable = true,
}) => {
  'id': 'report-id',
  'reference_code': 'KMP-2026-QUEUE01',
  'latitude': 0.31,
  'longitude': 32.58,
  'place_name': 'Kampala',
  'landmark': 'Market',
  'division_name': 'Central',
  'description': 'Waste by the market',
  'blocks_access': false,
  'reported_at': '2026-11-25T10:00:00Z',
  'received_at': '2026-11-25T10:01:00Z',
  'ai_status': aiStatus,
  'ai_needs_review': needsReview,
  'field_verification_status': 'required',
  'severity': 'High',
  'priority_score': 8,
  'priority_level': 'high',
  'collection_status': 'reported',
  'assignment_status': 'unassigned',
  'claimable': claimable,
  'claim_block_reason': claimable ? null : 'ai_analysis_not_complete',
  'original_photo_url':
      '/v1/collector/available-reports/report-id/photos/original',
};

class _MemoryTokenStore implements CollectorTokenStore {
  String? value;
  Object? readError;
  Object? clearError;
  int clearCalls = 0;
  @override
  Future<String?> read() async {
    if (readError != null) throw readError!;
    return value;
  }

  @override
  Future<void> write(String token) async => value = token;
  @override
  Future<void> clear() async {
    clearCalls++;
    if (clearError != null) throw clearError!;
    value = null;
  }
}

class _FakeClient extends http.BaseClient {
  final requests = <http.BaseRequest>[];
  final _responses = <String, http.Response>{};
  final _statuses = <String, http.Response>{};
  Object? failure;

  void respond(String path, Map<String, Object?> body) =>
      _responses[path] = http.Response(
        jsonEncode(body),
        200,
        headers: {'content-type': 'application/json'},
      );

  void status(String path, int code, Map<String, Object?> body) =>
      _statuses[path] = http.Response(
        jsonEncode(body),
        code,
        headers: {'content-type': 'application/json'},
      );

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    requests.add(request);
    final response =
        _statuses[request.url.path] ?? _responses[request.url.path];
    if (response == null) {
      if (failure != null) throw failure!;
      throw StateError('No fake response for ${request.url.path}');
    }
    return http.StreamedResponse(
      Stream.value(response.bodyBytes),
      response.statusCode,
      headers: response.headers,
    );
  }
}
