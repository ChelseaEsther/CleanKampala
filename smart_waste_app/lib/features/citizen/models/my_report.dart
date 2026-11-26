// The report as stored on the phone, plus the five statuses from your architecture, each with a label, icon and colour.

import 'package:flutter/material.dart';

enum ReportStatus {
  processing,
  analysisComplete,
  reviewRequired,
  verified,
  assigned,
  collected,
  resolved,
  rejected;

  static ReportStatus fromBackend(String? value, {String? aiStatus}) {
    if (value == 'reported' && aiStatus == 'succeeded') {
      return ReportStatus.analysisComplete;
    }
    if (value == 'reported' && aiStatus == 'needs_review') {
      return ReportStatus.reviewRequired;
    }
    return switch (value) {
      'verified' => ReportStatus.verified,
      'assigned' || 'in_progress' => ReportStatus.assigned,
      'collected' => ReportStatus.collected,
      'resolved' => ReportStatus.resolved,
      'rejected' => ReportStatus.rejected,
      _ => ReportStatus.processing,
    };
  }
}

enum ReportSyncState { localOnly, pending, synced, failed }

extension ReportSyncStateX on ReportSyncState {
  String get databaseValue => switch (this) {
    ReportSyncState.localOnly => 'local_only',
    ReportSyncState.pending => 'pending',
    ReportSyncState.synced => 'synced',
    ReportSyncState.failed => 'failed',
  };

  static ReportSyncState fromDatabase(Object? value) => switch (value) {
    'pending' => ReportSyncState.pending,
    'synced' => ReportSyncState.synced,
    'failed' => ReportSyncState.failed,
    _ => ReportSyncState.localOnly,
  };
}

extension ReportStatusX on ReportStatus {
  String get label => switch (this) {
    ReportStatus.processing => 'Processing',
    ReportStatus.analysisComplete => 'AI analysis complete',
    ReportStatus.reviewRequired => 'Human review required',
    ReportStatus.verified => 'Verified',
    ReportStatus.assigned => 'Assigned',
    ReportStatus.collected => 'Collected',
    ReportStatus.resolved => 'Resolved',
    ReportStatus.rejected => 'Rejected',
  };

  IconData get icon => switch (this) {
    ReportStatus.processing => Icons.hourglass_top_rounded,
    ReportStatus.analysisComplete => Icons.auto_awesome_rounded,
    ReportStatus.reviewRequired => Icons.fact_check_outlined,
    ReportStatus.verified => Icons.verified_rounded,
    ReportStatus.assigned => Icons.local_shipping_outlined,
    ReportStatus.collected => Icons.inventory_2_outlined,
    ReportStatus.resolved => Icons.check_circle_rounded,
    ReportStatus.rejected => Icons.cancel_outlined,
  };

  Color get color => switch (this) {
    ReportStatus.processing => const Color(0xFFD97706),
    ReportStatus.analysisComplete => const Color(0xFF2F7D5C),
    ReportStatus.reviewRequired => const Color(0xFF9A6700),
    ReportStatus.verified => const Color(0xFF2F7D5C),
    ReportStatus.assigned => const Color(0xFF1E88E5),
    ReportStatus.collected => const Color(0xFF00897B),
    ReportStatus.resolved => const Color(0xFF43A047),
    ReportStatus.rejected => const Color(0xFFB42318),
  };

  /// Which step of the 4-step tracker is "in progress" (4 = all done).
  int get trackerStep => switch (this) {
    ReportStatus.processing => 1,
    ReportStatus.analysisComplete => 3,
    ReportStatus.reviewRequired => 1,
    ReportStatus.verified => 2,
    ReportStatus.assigned => 4,
    ReportStatus.collected => 4,
    ReportStatus.resolved => 4,
    ReportStatus.rejected => 0,
  };
}

class MyReport {
  final String id;
  final String photoPath;
  final double latitude;
  final double longitude;
  final String placeName; // found automatically from OpenStreetMap
  final String landmark; // typed by the citizen
  final String contactName; // optional
  final String contactPhone; // optional
  final bool blocksAccess;
  final double? gpsAccuracy;
  final DateTime reportedAt;
  final ReportStatus status;
  final String? clientReportUuid;
  final String? backendReferenceCode;
  final String? backendReportId;
  final String? backendStatus;
  final String? backendAiStatus;
  final String? locationSource;
  final String? syncErrorCode;
  final ReportSyncState syncState;
  final DateTime? lastUploadAttempt;

  const MyReport({
    required this.id,
    required this.photoPath,
    required this.latitude,
    required this.longitude,
    required this.blocksAccess,
    required this.reportedAt,
    this.placeName = '',
    this.landmark = '',
    this.contactName = '',
    this.contactPhone = '',
    this.gpsAccuracy,
    this.status = ReportStatus.processing,
    this.clientReportUuid,
    this.backendReferenceCode,
    this.backendReportId,
    this.backendStatus,
    this.backendAiStatus,
    this.locationSource,
    this.syncErrorCode,
    this.syncState = ReportSyncState.localOnly,
    this.lastUploadAttempt,
  });

  /// A short human-friendly description of where the report is.
  String get shortLocation {
    if (placeName.isNotEmpty) return placeName;
    if (landmark.isNotEmpty) return landmark;
    return 'Pinned location';
  }

  bool get hasContact => contactName.isNotEmpty || contactPhone.isNotEmpty;

  ReportStatus get presentationStatus {
    if (syncState == ReportSyncState.synced && backendStatus != null) {
      return ReportStatus.fromBackend(backendStatus, aiStatus: backendAiStatus);
    }
    return status;
  }

  Map<String, Object?> toMap() => {
    'id': id,
    'photo_path': photoPath,
    'latitude': latitude,
    'longitude': longitude,
    'place_name': placeName,
    'landmark': landmark,
    'contact_name': contactName.isEmpty ? null : contactName,
    'contact_phone': contactPhone.isEmpty ? null : contactPhone,
    'blocks_access': blocksAccess ? 1 : 0,
    'gps_accuracy': gpsAccuracy,
    'reported_at': reportedAt.millisecondsSinceEpoch,
    'status': status.name,
    'client_report_uuid': clientReportUuid,
    'backend_reference_code': backendReferenceCode,
    'backend_report_id': backendReportId,
    'backend_status': backendStatus,
    'backend_ai_status': backendAiStatus,
    'location_source': locationSource,
    'sync_error_code': syncErrorCode,
    'sync_state': syncState.databaseValue,
    'last_upload_attempt': lastUploadAttempt?.millisecondsSinceEpoch,
  };

  factory MyReport.fromMap(Map<String, Object?> map) {
    return MyReport(
      id: map['id'] as String,
      photoPath: map['photo_path'] as String,
      latitude: (map['latitude'] as num).toDouble(),
      longitude: (map['longitude'] as num).toDouble(),
      placeName: (map['place_name'] as String?) ?? '',
      landmark: (map['landmark'] as String?) ?? '',
      contactName: (map['contact_name'] as String?) ?? '',
      contactPhone: (map['contact_phone'] as String?) ?? '',
      blocksAccess: (map['blocks_access'] as int) == 1,
      gpsAccuracy: (map['gps_accuracy'] as num?)?.toDouble(),
      reportedAt: DateTime.fromMillisecondsSinceEpoch(
        map['reported_at'] as int,
      ),
      status: ReportStatus.values.firstWhere(
        (s) => s.name == map['status'],
        orElse: () => ReportStatus.processing,
      ),
      clientReportUuid: map['client_report_uuid'] as String?,
      backendReferenceCode: map['backend_reference_code'] as String?,
      backendReportId: map['backend_report_id'] as String?,
      backendStatus: map['backend_status'] as String?,
      backendAiStatus: map['backend_ai_status'] as String?,
      locationSource: map['location_source'] as String?,
      syncErrorCode: map['sync_error_code'] as String?,
      syncState: ReportSyncStateX.fromDatabase(map['sync_state']),
      lastUploadAttempt: map['last_upload_attempt'] == null
          ? null
          : DateTime.fromMillisecondsSinceEpoch(
              map['last_upload_attempt'] as int,
            ),
    );
  }
}
