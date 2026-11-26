enum ReportStatus {
  reported,
  verified,
  assigned,
  inProgress,
  collected,
  resolved,
  rejected,
}

enum AssignmentStatus { assigned, accepted, inProgress, collected, cancelled }

enum AiAnalysisStatus {
  queued,
  processing,
  succeeded,
  needsReview,
  failed,
  unavailable,
}

enum PriorityLevel { low, medium, high, unavailable }

enum PhotoCoverage { low, medium, high }

class PriorityFactor {
  const PriorityFactor({required this.label, required this.points});

  final String label;
  final int points;
}

/// Immutable task data. Priority fields are supplied by the repository/server.
class CollectionTask {
  const CollectionTask({
    required this.id,
    required this.referenceCode,
    required this.assignedTeamId,
    required this.latitude,
    required this.longitude,
    required this.placeName,
    required this.landmark,
    required this.division,
    required this.aiStatus,
    required this.priorityScore,
    required this.priorityLevel,
    required this.priorityBreakdown,
    required this.blocksAccess,
    required this.reportedAt,
    required this.assignedAt,
    required this.reportStatus,
    required this.assignmentStatus,
    this.coverage,
    this.detectionClass,
    this.aiConfidence,
    this.startedAt,
    this.collectedAt,
    this.originalPhotoPath,
    this.afterPhotoPath,
    this.collectionNote,
    this.aiNeedsReview = false,
  });

  final String id;
  final String referenceCode;
  final String assignedTeamId;
  final double latitude;
  final double longitude;
  final String placeName;
  final String landmark;
  final String division;
  final PhotoCoverage? coverage;
  final String? detectionClass;
  final double? aiConfidence;
  final AiAnalysisStatus aiStatus;
  final int? priorityScore;
  final PriorityLevel priorityLevel;
  final List<PriorityFactor> priorityBreakdown;
  final bool blocksAccess;
  final DateTime reportedAt;
  final DateTime assignedAt;
  final DateTime? startedAt;
  final DateTime? collectedAt;
  final ReportStatus reportStatus;
  final AssignmentStatus assignmentStatus;
  final String? originalPhotoPath;
  final String? afterPhotoPath;
  final String? collectionNote;

  /// The API exposes this independently of [aiStatus].
  final bool aiNeedsReview;

  bool get requiresReview =>
      aiNeedsReview || aiStatus == AiAnalysisStatus.needsReview;

  CollectionTask copyWith({
    ReportStatus? reportStatus,
    AssignmentStatus? assignmentStatus,
    DateTime? startedAt,
    DateTime? collectedAt,
    String? afterPhotoPath,
    String? collectionNote,
    bool? aiNeedsReview,
  }) => CollectionTask(
    id: id,
    referenceCode: referenceCode,
    assignedTeamId: assignedTeamId,
    latitude: latitude,
    longitude: longitude,
    placeName: placeName,
    landmark: landmark,
    division: division,
    coverage: coverage,
    detectionClass: detectionClass,
    aiConfidence: aiConfidence,
    aiStatus: aiStatus,
    priorityScore: priorityScore,
    priorityLevel: priorityLevel,
    priorityBreakdown: priorityBreakdown,
    blocksAccess: blocksAccess,
    reportedAt: reportedAt,
    assignedAt: assignedAt,
    startedAt: startedAt ?? this.startedAt,
    collectedAt: collectedAt ?? this.collectedAt,
    reportStatus: reportStatus ?? this.reportStatus,
    assignmentStatus: assignmentStatus ?? this.assignmentStatus,
    originalPhotoPath: originalPhotoPath,
    afterPhotoPath: afterPhotoPath ?? this.afterPhotoPath,
    collectionNote: collectionNote ?? this.collectionNote,
    aiNeedsReview: aiNeedsReview ?? this.aiNeedsReview,
  );
}
