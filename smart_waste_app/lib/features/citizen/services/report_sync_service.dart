import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import '../models/backend_report.dart';
import '../models/my_report.dart';
import 'citizen_session_service.dart';
import 'clean_kampala_api_client.dart';
import 'local_reports_db.dart';
import 'secure_citizen_token_storage.dart';

class ReportSyncService {
  ReportSyncService({
    required this.apiClient,
    required this.sessionService,
    required this.tokenStorage,
    required this.store,
  });

  final CleanKampalaApiClient apiClient;
  final CitizenSessionService sessionService;
  final CitizenTokenStore tokenStorage;
  final ReportSyncStore store;

  final Set<String> _uploading = {};
  Future<void>? _pendingOperation;
  Future<void> _serialTail = Future<void>.value();

  bool isUploading(String? clientReportUuid) =>
      clientReportUuid != null && _uploading.contains(clientReportUuid);

  Future<void> syncPendingReports() {
    final current = _pendingOperation;
    if (current != null) return current;
    final operation = _enqueue(_syncPendingReports);
    _pendingOperation = operation;
    return operation.whenComplete(() {
      if (identical(_pendingOperation, operation)) _pendingOperation = null;
    });
  }

  Future<void> syncReport(String id) => _enqueue(() => _syncOne(id));

  Future<void> _enqueue(Future<void> Function() action) {
    final previous = _serialTail;
    final finished = Completer<void>();
    _serialTail = finished.future;
    return () async {
      try {
        await previous;
        await action();
      } finally {
        finished.complete();
      }
    }();
  }

  Future<void> _syncPendingReports() async {
    final reports = await store.getAll();
    for (final report in reports) {
      if (report.syncState == ReportSyncState.pending &&
          report.syncErrorCode != 'location_source_unknown') {
        await _syncOne(report.id);
      }
    }
  }

  Future<void> _syncOne(String id) async {
    final reports = await store.getAll();
    MyReport? report;
    for (final candidate in reports) {
      if (candidate.id == id) report = candidate;
    }
    if (report == null || report.syncState != ReportSyncState.pending) return;

    final clientReportUuid = report.clientReportUuid;
    if (clientReportUuid == null || clientReportUuid.isEmpty) {
      await store.setSyncError(id, 'idempotency_key_missing', permanent: true);
      return;
    }
    if (report.locationSource == null || report.locationSource!.isEmpty) {
      await store.setSyncError(id, 'location_source_unknown');
      return;
    }
    if (!const {
      'gps',
      'last_known',
      'manual_pin',
    }.contains(report.locationSource)) {
      await store.setSyncError(id, 'location_source_invalid', permanent: true);
      return;
    }
    if (_uploading.contains(clientReportUuid)) return;
    _uploading.add(clientReportUuid);
    try {
      if (!await File(report.photoPath).exists()) {
        await store.setSyncError(id, 'photo_missing', permanent: true);
        return;
      }

      final token = await _tokenFor(report);
      if (token == null) return;

      // Persist immediately before POST. If a response is lost and the secure
      // token later disappears, never create a new device identity to retry.
      await store.recordUploadAttempt(id, DateTime.now().toUtc());
      try {
        final response = await apiClient.submitReport(
          report,
          bearerToken: token,
        );
        await store.markSynced(id, response);
      } on ApiHttpException catch (error) {
        await _handleHttpFailure(error.statusCode, id);
      } on ApiTimeoutException {
        await store.setSyncError(id, 'network_timeout');
      } on ApiTransportException {
        await store.setSyncError(id, 'network_unavailable');
      } on ApiResponseException {
        // A malformed response may follow a successful server commit. Keep
        // the UUID and retry the identical payload so backend idempotency
        // can return the original report.
        await store.setSyncError(id, 'response_unavailable');
      } on FileSystemException {
        await store.setSyncError(id, 'photo_unavailable', permanent: true);
      }
    } on CitizenTokenStorageException {
      await store.setSyncError(
        id,
        'secure_session_unavailable',
        permanent: true,
      );
    } on CitizenSessionException {
      await store.setSyncError(id, 'session_invalid', permanent: true);
    } on ApiTimeoutException {
      await store.setSyncError(id, 'session_request_timeout');
    } on ApiTransportException {
      await store.setSyncError(id, 'session_network_unavailable');
    } on ApiHttpException catch (error) {
      await _handleHttpFailure(error.statusCode, id);
    } on ApiResponseException {
      await store.setSyncError(id, 'session_response_invalid', permanent: true);
    } finally {
      _uploading.remove(clientReportUuid);
    }
  }

  Future<String?> _tokenFor(MyReport report) async {
    final storedToken = await tokenStorage.readToken();
    if (storedToken != null) return storedToken;

    // A pending row with a previous POST may already exist on the backend.
    // Its idempotency key is scoped to the old citizen device, so a new
    // session would risk creating a second report instead of replaying it.
    if (report.lastUploadAttempt != null) {
      await store.setSyncError(
        report.id,
        'session_missing_after_upload_attempt',
        permanent: true,
      );
      return null;
    }
    return sessionService.getOrCreateToken();
  }

  Future<void> _handleHttpFailure(int statusCode, String id) async {
    if (statusCode == 401) {
      await store.setSyncError(id, 'session_rejected', permanent: true);
    } else if (statusCode == 409) {
      await store.setSyncError(id, 'idempotency_conflict', permanent: true);
    } else if (statusCode == 408 || statusCode == 429 || statusCode >= 500) {
      await store.setSyncError(id, 'server_temporarily_unavailable');
    } else if (statusCode >= 400) {
      await store.setSyncError(id, 'report_validation_failed', permanent: true);
    }
  }

  Future<void> refreshStatus(String id) async {
    final reports = await store.getAll();
    MyReport? report;
    for (final candidate in reports) {
      if (candidate.id == id) report = candidate;
    }
    if (report == null ||
        report.syncState != ReportSyncState.synced ||
        report.backendReferenceCode == null) {
      return;
    }
    final token = await tokenStorage.readToken();
    if (token == null) {
      await store.setSyncError(id, 'session_missing_for_status_refresh');
      return;
    }
    final result = await apiClient.getReport(
      report.backendReferenceCode!,
      bearerToken: token,
    );
    await store.updateBackendStatus(id, result);
  }

  Future<List<BackendAIAnalysis>> getAiAnalysis(String referenceCode) async {
    final token = await tokenStorage.readToken();
    if (token == null)
      throw const ApiResponseException('Citizen session is unavailable.');
    return apiClient.getAiAnalysis(referenceCode, bearerToken: token);
  }

  Future<BackendReport> getBackendReport(String referenceCode) async {
    final token = await tokenStorage.readToken();
    if (token == null) {
      throw const ApiResponseException('Citizen session is unavailable.');
    }
    return apiClient.getReport(referenceCode, bearerToken: token);
  }

  Future<void> saveBackendAiStatus(String id, String aiStatus) =>
      store.updateBackendAiStatus(id, aiStatus);

  Future<Uint8List> getReportPhoto(
    String referenceCode, {
    required bool annotated,
  }) async {
    final token = await tokenStorage.readToken();
    if (token == null)
      throw const ApiResponseException('Citizen session is unavailable.');
    return apiClient.getReportPhoto(
      referenceCode,
      bearerToken: token,
      annotated: annotated,
    );
  }
}
