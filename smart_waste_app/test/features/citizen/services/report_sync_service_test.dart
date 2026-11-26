import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:smart_waste_app/core/api_config.dart';
import 'package:smart_waste_app/features/citizen/models/backend_report.dart';
import 'package:smart_waste_app/features/citizen/models/my_report.dart';
import 'package:smart_waste_app/features/citizen/services/citizen_session_service.dart';
import 'package:smart_waste_app/features/citizen/services/clean_kampala_api_client.dart';
import 'package:smart_waste_app/features/citizen/services/local_reports_db.dart';
import 'package:smart_waste_app/features/citizen/services/report_sync_service.dart';
import 'package:smart_waste_app/features/citizen/services/secure_citizen_token_storage.dart';

const _clientUuid = '343f21c4-9edc-4dca-90f7-84d686f53312';

http.Response _json(Object value, {int status = 200}) => http.Response(
  jsonEncode(value),
  status,
  headers: const {'content-type': 'application/json'},
);

http.Response _sessionResponse() => _json({
  'citizen_token': 'test-citizen-token',
  'token_type': 'bearer',
}, status: 201);

http.Response _reportResponse({
  String collectionStatus = 'reported',
  bool duplicate = false,
}) => _json({
  'report': {
    'id': 'server-id',
    'reference_code': 'KMP-2026-ABCDEF0123',
    'ai_status': 'queued',
    'collection_status': collectionStatus,
  },
  'citizen_token': null,
  'duplicate': duplicate,
}, status: 201);

class _TokenStore implements CitizenTokenStore {
  String? token;

  @override
  Future<String?> readToken() async => token;

  @override
  Future<void> writeToken(String value) async => token = value;

  @override
  Future<void> deleteToken() async => token = null;
}

class _Store implements ReportSyncStore {
  final List<MyReport> reports;

  _Store(this.reports);

  MyReport? _find(String id) {
    for (final report in reports) {
      if (report.id == id) return report;
    }
    return null;
  }

  void _replace(String id, Map<String, Object?> changes) {
    final index = reports.indexWhere((report) => report.id == id);
    if (index < 0) return;
    final values = reports[index].toMap()..addAll(changes);
    reports[index] = MyReport.fromMap(values);
  }

  @override
  Future<List<MyReport>> getAll() async => List.unmodifiable(reports);

  @override
  Future<void> recordUploadAttempt(String id, DateTime at) async =>
      _replace(id, {'last_upload_attempt': at.millisecondsSinceEpoch});

  @override
  Future<void> setSyncError(
    String id,
    String code, {
    bool permanent = false,
  }) async => _replace(id, {
    'sync_error_code': code,
    if (permanent) 'sync_state': ReportSyncState.failed.databaseValue,
  });

  @override
  Future<void> markSynced(String id, BackendReport report) async =>
      _replace(id, {
        'backend_reference_code': report.referenceCode,
        'backend_report_id': report.id,
        'backend_status': report.collectionStatus,
        'backend_ai_status': report.aiStatus,
        'status': ReportStatus.fromBackend(
          report.collectionStatus,
          aiStatus: report.aiStatus,
        ).name,
        'sync_state': ReportSyncState.synced.databaseValue,
        'sync_error_code': null,
      });

  @override
  Future<void> confirmLocationSource(String id, String source) async =>
      _replace(id, {'location_source': source, 'sync_error_code': null});

  @override
  Future<void> updateBackendStatus(String id, BackendReport report) async =>
      _replace(id, {
        'backend_status': report.collectionStatus,
        'backend_ai_status': report.aiStatus,
        'status': ReportStatus.fromBackend(
          report.collectionStatus,
          aiStatus: report.aiStatus,
        ).name,
      });

  @override
  Future<void> updateBackendAiStatus(String id, String aiStatus) async {
    final report = _find(id);
    if (report == null) return;
    _replace(id, {
      'backend_ai_status': aiStatus,
      'status': ReportStatus.fromBackend(
        report.backendStatus,
        aiStatus: aiStatus,
      ).name,
    });
  }

  MyReport? byId(String id) => _find(id);
}

MyReport _report({
  required String path,
  String id = 'local-report-1',
  String? clientUuid = _clientUuid,
  String? locationSource = 'gps',
  DateTime? lastAttempt,
}) => MyReport(
  id: id,
  photoPath: path,
  latitude: 0.3123,
  longitude: 32.581,
  placeName: 'Kampala',
  landmark: 'Market',
  contactName: 'Citizen',
  contactPhone: '+256772123456',
  blocksAccess: true,
  gpsAccuracy: 5,
  reportedAt: DateTime.utc(2026, 11, 19),
  clientReportUuid: clientUuid,
  locationSource: locationSource,
  lastUploadAttempt: lastAttempt,
  syncState: ReportSyncState.pending,
);

ReportSyncService _service({
  required _Store store,
  required _TokenStore tokens,
  required http.Client client,
  Duration timeout = const Duration(seconds: 15),
}) {
  final api = CleanKampalaApiClient(
    config: ApiConfig(baseUrl: 'https://api.example.test'),
    client: client,
    timeout: timeout,
  );
  return ReportSyncService(
    apiClient: api,
    sessionService: CitizenSessionService(apiClient: api, tokenStorage: tokens),
    tokenStorage: tokens,
    store: store,
  );
}

void main() {
  late Directory directory;
  late File photo;

  setUp(() async {
    directory = await Directory.systemTemp.createTemp('ck-report-sync-');
    photo = File('${directory.path}${Platform.pathSeparator}waste.jpg');
    await photo.writeAsBytes([1, 2, 3, 4]);
  });

  tearDown(() async {
    await directory.delete(recursive: true);
  });

  test(
    'creates a session, uploads pending report and persists server fields',
    () async {
      final store = _Store([_report(path: photo.path)]);
      final tokens = _TokenStore();
      var sessionRequests = 0;
      var reportRequests = 0;
      final service = _service(
        store: store,
        tokens: tokens,
        client: MockClient((request) async {
          if (request.url.path == '/v1/citizen/session') {
            sessionRequests++;
            return _sessionResponse();
          }
          reportRequests++;
          expect(request.headers['authorization'], 'Bearer test-citizen-token');
          expect(request.headers['idempotency-key'], _clientUuid);
          expect(request.body, contains('name="location_source"\r\n\r\ngps'));
          expect(request.body, contains('name="contact_phone"'));
          expect(request.body, contains('name="photo"'));
          return _reportResponse();
        }),
      );

      await service.syncPendingReports();
      final synced = store.byId('local-report-1')!;
      expect(sessionRequests, 1);
      expect(reportRequests, 1);
      expect(tokens.token, 'test-citizen-token');
      expect(synced.syncState, ReportSyncState.synced);
      expect(synced.clientReportUuid, _clientUuid);
      expect(synced.backendReportId, 'server-id');
      expect(synced.backendReferenceCode, 'KMP-2026-ABCDEF0123');
      expect(synced.backendStatus, 'reported');
      expect(synced.backendAiStatus, 'queued');
      expect(synced.photoPath, photo.path);
      expect(await photo.readAsBytes(), [1, 2, 3, 4]);
    },
  );

  test(
    'retries a lost response after restart with the same UUID and photo',
    () async {
      final store = _Store([_report(path: photo.path)]);
      final tokens = _TokenStore();
      var sessionRequests = 0;
      final keys = <String?>[];
      var reportRequests = 0;
      final firstService = _service(
        store: store,
        tokens: tokens,
        client: MockClient((request) async {
          if (request.url.path == '/v1/citizen/session') {
            sessionRequests++;
            return _sessionResponse();
          }
          reportRequests++;
          keys.add(request.headers['idempotency-key']);
          if (reportRequests == 1) throw http.ClientException('response lost');
          expect(request.body, contains('name="photo"'));
          return _reportResponse();
        }),
      );

      await firstService.syncReport('local-report-1');
      expect(store.byId('local-report-1')!.syncState, ReportSyncState.pending);

      final restartedService = _service(
        store: store,
        tokens: tokens,
        client: MockClient((request) async {
          expect(request.headers['idempotency-key'], _clientUuid);
          expect(request.body, contains('name="photo"'));
          return _reportResponse(duplicate: true);
        }),
      );
      await restartedService.syncPendingReports();

      expect(sessionRequests, 1);
      expect(keys, [_clientUuid]);
      expect(store.byId('local-report-1')!.syncState, ReportSyncState.synced);
      expect(await photo.readAsBytes(), [1, 2, 3, 4]);
    },
  );

  test(
    'holds a legacy pending report until location source is confirmed',
    () async {
      final store = _Store([_report(path: photo.path, locationSource: null)]);
      final tokens = _TokenStore();
      var requests = 0;
      final service = _service(
        store: store,
        tokens: tokens,
        client: MockClient((_) async {
          requests++;
          return _reportResponse();
        }),
      );

      await service.syncPendingReports();
      expect(requests, 0);
      expect(store.byId('local-report-1')!.syncState, ReportSyncState.pending);
      expect(
        store.byId('local-report-1')!.syncErrorCode,
        'location_source_unknown',
      );

      await store.confirmLocationSource('local-report-1', 'last_known');
      final readyService = _service(
        store: store,
        tokens: tokens,
        client: MockClient((request) async {
          if (request.url.path == '/v1/citizen/session')
            return _sessionResponse();
          expect(request.headers['idempotency-key'], _clientUuid);
          expect(
            request.body,
            contains('name="location_source"\r\n\r\nlast_known'),
          );
          return _reportResponse();
        }),
      );
      await readyService.syncReport('local-report-1');
      expect(store.byId('local-report-1')!.syncState, ReportSyncState.synced);
      expect(store.byId('local-report-1')!.locationSource, 'last_known');
    },
  );

  test('never uploads local-only history', () async {
    final localOnly = _report(path: photo.path).toMap()
      ..['sync_state'] = ReportSyncState.localOnly.databaseValue;
    final store = _Store([MyReport.fromMap(localOnly)]);
    final tokens = _TokenStore();
    var requests = 0;
    final service = _service(
      store: store,
      tokens: tokens,
      client: MockClient((_) async {
        requests++;
        return _sessionResponse();
      }),
    );

    await service.syncPendingReports();
    expect(requests, 0);
    expect(store.byId('local-report-1')!.syncState, ReportSyncState.localOnly);
  });

  for (final status in [401, 409, 422]) {
    test(
      'retains the report and stops automatic retry on HTTP $status',
      () async {
        final store = _Store([_report(path: photo.path)]);
        final tokens = _TokenStore()..token = 'existing-citizen-token';
        var sessions = 0;
        var submissions = 0;
        final service = _service(
          store: store,
          tokens: tokens,
          client: MockClient((request) async {
            if (request.url.path == '/v1/citizen/session') sessions++;
            if (request.url.path == '/v1/reports') submissions++;
            return http.Response('rejected', status);
          }),
        );

        await service.syncPendingReports();
        await service.syncPendingReports();
        final failed = store.byId('local-report-1')!;
        expect(failed.syncState, ReportSyncState.failed);
        expect(failed.clientReportUuid, _clientUuid);
        expect(failed.photoPath, photo.path);
        expect(sessions, 0);
        expect(submissions, 1);
        expect(tokens.token, 'existing-citizen-token');
        if (status == 401) expect(failed.syncErrorCode, 'session_rejected');
        if (status == 409) expect(failed.syncErrorCode, 'idempotency_conflict');
        if (status == 422)
          expect(failed.syncErrorCode, 'report_validation_failed');
      },
    );
  }

  test(
    'does not create a new identity if token is missing after a prior attempt',
    () async {
      final store = _Store([
        _report(path: photo.path, lastAttempt: DateTime.utc(2026, 11, 19)),
      ]);
      final tokens = _TokenStore();
      var requests = 0;
      final service = _service(
        store: store,
        tokens: tokens,
        client: MockClient((_) async {
          requests++;
          return _sessionResponse();
        }),
      );

      await service.syncReport('local-report-1');
      expect(requests, 0);
      expect(store.byId('local-report-1')!.syncState, ReportSyncState.failed);
      expect(
        store.byId('local-report-1')!.syncErrorCode,
        'session_missing_after_upload_attempt',
      );
    },
  );

  test(
    'keeps a timed-out submission pending for a later identical retry',
    () async {
      final store = _Store([_report(path: photo.path)]);
      final tokens = _TokenStore()..token = 'existing-citizen-token';
      final neverCompletes = Completer<http.Response>();
      final service = _service(
        store: store,
        tokens: tokens,
        timeout: const Duration(milliseconds: 5),
        client: MockClient((request) {
          if (request.url.path == '/v1/citizen/session') {
            return Future.value(_sessionResponse());
          }
          return neverCompletes.future;
        }),
      );

      await service.syncReport('local-report-1');
      expect(store.byId('local-report-1')!.syncState, ReportSyncState.pending);
      expect(store.byId('local-report-1')!.syncErrorCode, 'network_timeout');
      neverCompletes.complete(_reportResponse());
    },
  );

  test('keeps recoverable server errors pending', () async {
    final store = _Store([_report(path: photo.path)]);
    final tokens = _TokenStore()..token = 'existing-citizen-token';
    final service = _service(
      store: store,
      tokens: tokens,
      client: MockClient((_) async => http.Response('unavailable', 503)),
    );

    await service.syncReport('local-report-1');
    expect(store.byId('local-report-1')!.syncState, ReportSyncState.pending);
    expect(
      store.byId('local-report-1')!.syncErrorCode,
      'server_temporarily_unavailable',
    );
  });

  test('processes reports serially and collapses concurrent retries', () async {
    final store = _Store([
      _report(path: photo.path, id: 'first'),
      _report(path: photo.path, id: 'second', clientUuid: 'second-uuid'),
    ]);
    final tokens = _TokenStore()..token = 'existing-citizen-token';
    var active = 0;
    var maximumActive = 0;
    var submissions = 0;
    final service = _service(
      store: store,
      tokens: tokens,
      client: MockClient((request) async {
        if (request.url.path == '/v1/citizen/session')
          return _sessionResponse();
        submissions++;
        active++;
        if (active > maximumActive) maximumActive = active;
        await Future<void>.delayed(const Duration(milliseconds: 2));
        active--;
        return _reportResponse();
      }),
    );

    await Future.wait([
      service.syncPendingReports(),
      service.syncReport('first'),
    ]);
    expect(submissions, 2);
    expect(maximumActive, 1);
    expect(store.byId('first')!.syncState, ReportSyncState.synced);
    expect(store.byId('second')!.syncState, ReportSyncState.synced);
  });

  test('refreshes status without creating a replacement session', () async {
    final report = _report(path: photo.path).toMap()
      ..['sync_state'] = ReportSyncState.synced.databaseValue
      ..['backend_reference_code'] = 'KMP-2026-ABCDEF0123';
    final store = _Store([MyReport.fromMap(report)]);
    final tokens = _TokenStore();
    var requests = 0;
    final service = _service(
      store: store,
      tokens: tokens,
      client: MockClient((_) async {
        requests++;
        return _sessionResponse();
      }),
    );

    await service.refreshStatus('local-report-1');
    expect(requests, 0);
    expect(
      store.byId('local-report-1')!.syncErrorCode,
      'session_missing_for_status_refresh',
    );
  });
}
