import 'collection_task.dart';

/// An unassigned Citizen report exposed to authenticated Collection Teams.
/// Eligibility and priority are supplied by the backend, never inferred here.
class AvailableReport {
  const AvailableReport({
    required this.id,
    required this.referenceCode,
    required this.latitude,
    required this.longitude,
    required this.placeName,
    required this.landmark,
    required this.divisionName,
    required this.description,
    required this.blocksAccess,
    required this.reportedAt,
    required this.receivedAt,
    required this.aiStatus,
    required this.aiNeedsReview,
    required this.fieldVerificationRequired,
    required this.severity,
    required this.priorityScore,
    required this.priorityLevel,
    required this.collectionStatus,
    required this.assignmentStatus,
    required this.claimable,
    required this.claimBlockReason,
    required this.originalPhotoPath,
  });

  final String id;
  final String referenceCode;
  final double latitude;
  final double longitude;
  final String? placeName;
  final String? landmark;
  final String? divisionName;
  final String? description;
  final bool blocksAccess;
  final DateTime reportedAt;
  final DateTime receivedAt;
  final AiAnalysisStatus aiStatus;
  final bool aiNeedsReview;
  final bool fieldVerificationRequired;
  final String? severity;
  final int? priorityScore;
  final PriorityLevel priorityLevel;
  final ReportStatus collectionStatus;
  final String assignmentStatus;
  final bool claimable;
  final String? claimBlockReason;
  final String originalPhotoPath;

  String get locationLabel {
    final values = [
      if (placeName?.trim().isNotEmpty == true) placeName!.trim(),
      if (landmark?.trim().isNotEmpty == true) landmark!.trim(),
    ];
    return values.isEmpty ? 'Location not provided' : values.join(' · ');
  }

  factory AvailableReport.fromJson(Map<String, dynamic> json) {
    String requiredString(String key) {
      final value = json[key];
      if (value is! String || value.trim().isEmpty) {
        throw const FormatException('Available report response is invalid.');
      }
      return value;
    }

    String? optionalString(String key) =>
        json[key] is String && (json[key] as String).trim().isNotEmpty
        ? json[key] as String
        : null;

    double requiredNumber(String key) {
      final value = json[key];
      if (value is! num || !value.toDouble().isFinite) {
        throw const FormatException('Available report response is invalid.');
      }
      return value.toDouble();
    }

    DateTime requiredDate(String key) {
      final value = DateTime.tryParse(requiredString(key));
      if (value == null) {
        throw const FormatException('Available report response is invalid.');
      }
      return value;
    }

    final collectionStatus = switch (json['collection_status']) {
      'reported' => ReportStatus.reported,
      'verified' => ReportStatus.verified,
      _ => throw const FormatException('Available report response is invalid.'),
    };
    final aiStatus = switch (json['ai_status']) {
      'queued' => AiAnalysisStatus.queued,
      'processing' => AiAnalysisStatus.processing,
      'succeeded' => AiAnalysisStatus.succeeded,
      'needs_review' => AiAnalysisStatus.needsReview,
      'failed' => AiAnalysisStatus.failed,
      'unavailable' => AiAnalysisStatus.unavailable,
      _ => throw const FormatException('Available report response is invalid.'),
    };
    final verificationRequired = switch (json['field_verification_status']) {
      'required' => true,
      _ => throw const FormatException('Available report response is invalid.'),
    };
    final priorityLevel = switch (json['priority_level']) {
      'low' => PriorityLevel.low,
      'medium' => PriorityLevel.medium,
      'high' => PriorityLevel.high,
      null => PriorityLevel.unavailable,
      _ => throw const FormatException('Available report response is invalid.'),
    };
    final score = json['priority_score'];
    final claimable = json['claimable'];
    final assignmentStatus = requiredString('assignment_status');
    if (assignmentStatus != 'unassigned' || claimable is! bool) {
      throw const FormatException('Available report response is invalid.');
    }

    return AvailableReport(
      id: requiredString('id'),
      referenceCode: requiredString('reference_code'),
      latitude: requiredNumber('latitude'),
      longitude: requiredNumber('longitude'),
      placeName: optionalString('place_name'),
      landmark: optionalString('landmark'),
      divisionName: optionalString('division_name'),
      description: optionalString('description'),
      blocksAccess: json['blocks_access'] == true,
      reportedAt: requiredDate('reported_at'),
      receivedAt: requiredDate('received_at'),
      aiStatus: aiStatus,
      aiNeedsReview: json['ai_needs_review'] == true,
      fieldVerificationRequired: verificationRequired,
      severity: optionalString('severity'),
      priorityScore: score is num ? score.toInt() : null,
      priorityLevel: priorityLevel,
      collectionStatus: collectionStatus,
      assignmentStatus: assignmentStatus,
      claimable: claimable,
      claimBlockReason: optionalString('claim_block_reason'),
      originalPhotoPath: requiredString('original_photo_url'),
    );
  }
}
