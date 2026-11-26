class BackendReport {
  const BackendReport({
    required this.id,
    required this.referenceCode,
    required this.aiStatus,
    required this.collectionStatus,
    required this.duplicate,
    this.severity,
    this.priorityScore,
    this.priorityLevel,
    this.assignedTeamId,
  });

  final String id;
  final String referenceCode;
  final String aiStatus;
  final String collectionStatus;
  final bool duplicate;
  final String? severity;
  final num? priorityScore;
  final String? priorityLevel;
  final String? assignedTeamId;

  factory BackendReport.fromSubmission(Object? value) {
    if (value is! Map<String, dynamic> ||
        value['report'] is! Map<String, dynamic> ||
        (value['duplicate'] != null && value['duplicate'] is! bool)) {
      throw const FormatException('The report submission response is invalid.');
    }
    return BackendReport.fromJson(
      value['report'] as Map<String, dynamic>,
      duplicate: value['duplicate'] as bool? ?? false,
    );
  }

  factory BackendReport.fromJson(
    Map<String, dynamic> json, {
    bool duplicate = false,
  }) {
    String requiredString(String key) {
      final value = json[key];
      if (value is! String || value.trim().isEmpty) {
        throw const FormatException(
          'The report response is missing required fields.',
        );
      }
      return value;
    }

    return BackendReport(
      id: requiredString('id'),
      referenceCode: requiredString('reference_code'),
      aiStatus: requiredString('ai_status'),
      collectionStatus: requiredString('collection_status'),
      duplicate: duplicate,
      severity: optionalString(json['severity']),
      priorityScore: optionalNum(json['priority_score']),
      priorityLevel: optionalString(json['priority_level']),
      assignedTeamId: optionalString(json['assigned_team_id']),
    );
  }

  static String? optionalString(Object? value) =>
      value is String && value.trim().isNotEmpty ? value : null;

  static num? optionalNum(Object? value) => value is num ? value : null;
}

class BackendAIAnalysis {
  const BackendAIAnalysis({
    required this.status,
    required this.detections,
    required this.detectionCount,
    required this.coverageRatio,
    required this.coveragePercentage,
    required this.processingMs,
    required this.annotatedPhotoAvailable,
    this.wasteCategory,
    this.confidence,
    this.errorCode,
  });

  final String status;
  final List<Map<String, dynamic>> detections;
  final int detectionCount;
  final double? coverageRatio;
  final double? coveragePercentage;
  final int? processingMs;
  final bool annotatedPhotoAvailable;
  final String? wasteCategory;
  final double? confidence;
  final String? errorCode;

  bool get isPending => status == 'queued' || status == 'processing';

  factory BackendAIAnalysis.fromJson(Map<String, dynamic> json) {
    final rawDetections = json['detections'];
    final detections = rawDetections is List
        ? rawDetections
              .whereType<Map>()
              .map((item) => Map<String, dynamic>.from(item))
              .toList()
        : <Map<String, dynamic>>[];
    final rawCount = json['detection_count'];
    final rawRatio = json['coverage_ratio'];
    final rawPercentage = json['coverage_percentage'];
    final rawProcessing = json['processing_ms'];
    return BackendAIAnalysis(
      status: json['status'] is String
          ? json['status'] as String
          : 'unavailable',
      detections: detections,
      detectionCount: rawCount is num ? rawCount.toInt() : detections.length,
      coverageRatio: rawRatio is num ? rawRatio.toDouble() : null,
      coveragePercentage: rawPercentage is num
          ? rawPercentage.toDouble()
          : null,
      processingMs: rawProcessing is num ? rawProcessing.toInt() : null,
      annotatedPhotoAvailable: json['annotated_photo_url'] is String,
      wasteCategory: json['waste_category'] as String?,
      confidence: json['confidence'] is num
          ? (json['confidence'] as num).toDouble()
          : null,
      errorCode: json['error_code'] as String?,
    );
  }
}
