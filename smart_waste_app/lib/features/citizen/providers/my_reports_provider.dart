// The bridge between the database and the screens. It loads the list, and saveSubmitted copies the photo and stores the report.

import 'dart:io';
import 'dart:math';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../models/my_report.dart';
import '../services/local_reports_db.dart';
import 'report_draft_provider.dart';

class MyReportsNotifier extends AsyncNotifier<List<MyReport>> {
  @override
  Future<List<MyReport>> build() => LocalReportsDb.instance.getAll();

  Future<MyReport> saveSubmitted({
    required String referenceId,
    required DateTime reportedAt,
    required ReportDraft draft,
  }) async {
    final photo = draft.photo;
    final location = draft.location;
    if (photo == null || location == null) {
      throw StateError('The report is incomplete');
    }

    final clientReportUuid = _newUuidV4();
    final savedPhotoPath = await _copyPhoto(photo.path, clientReportUuid);

    final report = MyReport(
      id: referenceId,
      photoPath: savedPhotoPath,
      latitude: location.latitude,
      longitude: location.longitude,
      placeName: draft.placeName,
      landmark: draft.landmark,
      contactName: draft.contactName,
      contactPhone: draft.contactPhone,
      blocksAccess: draft.blocksAccess,
      gpsAccuracy: draft.gpsAccuracy,
      reportedAt: reportedAt,
      clientReportUuid: clientReportUuid,
      locationSource: draft.locationSource,
      syncState: ReportSyncState.pending,
    );

    await LocalReportsDb.instance.insert(report);

    final current = await future;
    state = AsyncData([
      report,
      ...current.where((existing) => existing.id != report.id),
    ]);
    return report;
  }

  Future<void> confirmLegacyLocationSource(String id, String source) async {
    await LocalReportsDb.instance.confirmLocationSource(id, source);
    await reload();
  }

  Future<void> reload() async {
    state = const AsyncLoading();
    state = AsyncData(await LocalReportsDb.instance.getAll());
  }

  Future<bool> deleteReport(
    String id, {
    bool Function(String? clientReportUuid)? isUploading,
  }) async {
    final current = state.maybeWhen(data: (list) => list, orElse: () => null);
    if (current == null) return false;

    MyReport? target;
    for (final r in current) {
      if (r.id == id) target = r;
    }
    if (target == null) return false;
    if (isUploading?.call(target.clientReportUuid) ?? false) {
      await reload();
      return false;
    }

    // Update the screen immediately so swipe-to-delete feels instant
    state = AsyncData([
      for (final r in current)
        if (r.id != id) r,
    ]);

    try {
      await LocalReportsDb.instance.delete(id);
    } catch (_) {
      state = AsyncData(current); // put it back if the database failed
      rethrow;
    }

    // Also free the phone's storage by deleting the saved photo copy
    try {
      final file = File(target.photoPath);
      if (await file.exists()) await file.delete();
    } catch (_) {}
    return true;
  }

  Future<String> _copyPhoto(String sourcePath, String clientReportUuid) async {
    final docs = await getApplicationDocumentsDirectory();
    final folder = Directory(p.join(docs.path, 'reports'));
    await folder.create(recursive: true);

    var extension = p.extension(sourcePath);
    if (extension.isEmpty) extension = '.jpg';
    final fileName = '$clientReportUuid$extension';

    final copy = await File(sourcePath).copy(p.join(folder.path, fileName));
    return copy.path;
  }

  String _newUuidV4() {
    final random = Random.secure();
    final bytes = List<int>.generate(16, (_) => random.nextInt(256));
    bytes[6] = (bytes[6] & 0x0f) | 0x40;
    bytes[8] = (bytes[8] & 0x3f) | 0x80;
    final hex = bytes.map((byte) => byte.toRadixString(16).padLeft(2, '0')).join();
    return '${hex.substring(0, 8)}-${hex.substring(8, 12)}-'
        '${hex.substring(12, 16)}-${hex.substring(16, 20)}-${hex.substring(20)}';
  }
}

final myReportsProvider =
  AsyncNotifierProvider<MyReportsNotifier, List<MyReport>>(
    MyReportsNotifier.new);
