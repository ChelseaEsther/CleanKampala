import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/api_config.dart';
import '../models/backend_report.dart';
import '../services/citizen_session_service.dart';
import '../services/clean_kampala_api_client.dart';
import '../services/local_reports_db.dart';
import '../services/report_sync_service.dart';
import '../services/secure_citizen_token_storage.dart';

final cleanKampalaApiClientProvider = Provider<CleanKampalaApiClient>((ref) {
  final apiClient = CleanKampalaApiClient(config: ApiConfig.fromEnvironment());
  ref.onDispose(apiClient.close);
  return apiClient;
});

final citizenTokenStoreProvider = Provider<CitizenTokenStore>(
  (ref) => SecureCitizenTokenStorage(),
);

final citizenSessionServiceProvider = Provider<CitizenSessionService>((ref) {
  return CitizenSessionService(
    apiClient: ref.watch(cleanKampalaApiClientProvider),
    tokenStorage: ref.watch(citizenTokenStoreProvider),
  );
});

final reportSyncServiceProvider = Provider<ReportSyncService>((ref) {
  return ReportSyncService(
    apiClient: ref.watch(cleanKampalaApiClientProvider),
    sessionService: ref.watch(citizenSessionServiceProvider),
    tokenStorage: ref.watch(citizenTokenStoreProvider),
    store: LocalReportsDb.instance,
  );
});

final backendReportProvider = FutureProvider.family<BackendReport?, String>((
  ref,
  referenceCode,
) {
  if (referenceCode.isEmpty) return null;
  return ref.watch(reportSyncServiceProvider).getBackendReport(referenceCode);
});
