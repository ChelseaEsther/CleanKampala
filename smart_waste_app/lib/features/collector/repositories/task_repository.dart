import 'dart:typed_data';

import '../models/available_report.dart';
import '../models/collection_task.dart';
import '../models/collector.dart';

/// Data contract for the collector app. Implementations must enforce team
/// ownership for every task lookup and mutation.
abstract interface class TaskRepository {
  Future<Collector?> getCurrentCollector();
  Future<Collector> signIn(String email, String password);
  Future<void> signOut();
  Future<List<CollectionTask>> getMyAssignedTasks();
  Future<List<AvailableReport>> getAvailableReports();
  Future<CollectionTask> claimReport(String reportId);
  Future<CollectionTask?> getTaskById(String taskId);
  Future<List<CollectionTask>> getMapTasks();
  Future<List<CollectionTask>> getCollectionHistory();
  Future<CollectionTask> startTask(String taskId);
  Future<CollectionTask> verifyTask(String taskId);
  Future<CollectionTask> rejectTask(String taskId, {required String reason});
  Future<CollectionTask> confirmCollection(
    String taskId, {
    String? afterPhotoPath,
    String? note,
  });
  Future<Uint8List> getPhotoBytes(String photoPath);
}
