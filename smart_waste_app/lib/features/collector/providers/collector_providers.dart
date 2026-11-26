import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;

import '../models/collection_task.dart';
import '../models/available_report.dart';
import '../models/collector.dart';
import '../repositories/collector_api_task_repository.dart';
import '../repositories/task_repository.dart';
import '../services/collector_api_client.dart';
import '../services/collector_api_config.dart';
import '../services/collector_token_store.dart';

final collectorTokenStoreProvider = Provider<CollectorTokenStore>(
  (ref) => SecureCollectorTokenStore(),
);

final Provider<CollectorApiClient> collectorApiClientProvider =
    Provider<CollectorApiClient>((ref) {
      final client = http.Client();
      ref.onDispose(client.close);
      return CollectorApiClient(
        config: CollectorApiConfig.fromEnvironment(),
        tokenStore: ref.watch(collectorTokenStoreProvider),
        client: client,
        onUnauthorized: () => ref.invalidate(currentCollectorProvider),
      );
    });

final Provider<TaskRepository> taskRepositoryProvider =
    Provider<TaskRepository>(
      (ref) => CollectorApiTaskRepository(
        api: ref.watch(collectorApiClientProvider),
        tokens: ref.watch(collectorTokenStoreProvider),
      ),
    );

final protectedTaskPhotoProvider = FutureProvider.family<Uint8List, String>(
  (ref, path) => ref.watch(taskRepositoryProvider).getPhotoBytes(path),
);

final FutureProvider<Collector?> currentCollectorProvider =
    FutureProvider<Collector?>(
      (ref) => ref.watch(taskRepositoryProvider).getCurrentCollector(),
    );

final myAssignedTasksProvider = FutureProvider<List<CollectionTask>>(
  (ref) => ref.watch(taskRepositoryProvider).getMyAssignedTasks(),
);

final availableReportsProvider = FutureProvider<List<AvailableReport>>(
  (ref) => ref.watch(taskRepositoryProvider).getAvailableReports(),
);

final mapTasksProvider = FutureProvider<List<CollectionTask>>(
  (ref) => ref.watch(taskRepositoryProvider).getMapTasks(),
);

final collectionHistoryProvider = FutureProvider<List<CollectionTask>>(
  (ref) => ref.watch(taskRepositoryProvider).getCollectionHistory(),
);
