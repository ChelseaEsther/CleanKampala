import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:http/http.dart' as http;

import '../../../core/api_config.dart';
import '../models/backend_report.dart';
import '../models/citizen_session.dart';
import '../models/my_report.dart';

class ApiTimeoutException implements Exception {
  const ApiTimeoutException();

  @override
  String toString() => 'ApiTimeoutException: The request timed out.';
}

class ApiTransportException implements Exception {
  const ApiTransportException();

  @override
  String toString() =>
      'ApiTransportException: The backend could not be reached.';
}

class ApiHttpException implements Exception {
  const ApiHttpException(this.statusCode);

  final int statusCode;

  @override
  String toString() => 'ApiHttpException: HTTP $statusCode.';
}

class ApiResponseException implements Exception {
  const ApiResponseException(this.message);

  final String message;

  @override
  String toString() => 'ApiResponseException: $message';
}

class CleanKampalaApiClient {
  CleanKampalaApiClient({
    required this.config,
    http.Client? client,
    this.timeout = const Duration(seconds: 15),
  }) : _client = client ?? http.Client();

  final ApiConfig config;
  final http.Client _client;
  final Duration timeout;

  Future<CitizenSession> createCitizenSession() async {
    final request = http.Request('POST', config.endpoint('/v1/citizen/session'))
      ..headers.addAll(_baseHeaders());
    final response = await _send(request);
    if (response.statusCode != 201) {
      throw ApiHttpException(response.statusCode);
    }
    final json = _decodeJson(response);
    if (json is! Map<String, dynamic>) {
      throw const ApiResponseException(
        'The citizen session response was not a JSON object.',
      );
    }
    try {
      return CitizenSession.fromJson(json);
    } on FormatException {
      throw const ApiResponseException(
        'The citizen session response is invalid.',
      );
    }
  }

  Future<Object?> getJson(String path, {String? bearerToken}) async {
    final request = http.Request('GET', config.endpoint(path))
      ..headers.addAll(_headers(bearerToken));
    return _decodeSuccess(await _send(request));
  }

  Future<Object?> postJson(
    String path, {
    Object? body,
    String? bearerToken,
  }) async {
    final request = http.Request('POST', config.endpoint(path))
      ..headers.addAll(_headers(bearerToken));
    if (body != null) {
      request.headers['Content-Type'] = 'application/json';
      request.body = jsonEncode(body);
    }
    return _decodeSuccess(await _send(request));
  }

  Future<Object?> postMultipart(
    String path, {
    required Map<String, String> fields,
    required List<http.MultipartFile> files,
    String? bearerToken,
    String? idempotencyKey,
  }) async {
    final request = http.MultipartRequest('POST', config.endpoint(path))
      ..headers.addAll(_headers(bearerToken))
      ..fields.addAll(fields)
      ..files.addAll(files);
    if (idempotencyKey != null) {
      request.headers['Idempotency-Key'] = idempotencyKey;
    }
    return _decodeSuccess(await _send(request));
  }

  Future<BackendReport> submitReport(
    MyReport report, {
    required String bearerToken,
  }) async {
    final clientReportUuid = report.clientReportUuid;
    final locationSource = report.locationSource;
    if (clientReportUuid == null || locationSource == null) {
      throw const ApiResponseException(
        'The local report is missing synchronization metadata.',
      );
    }
    final fields = <String, String>{
      'latitude': report.latitude.toString(),
      'longitude': report.longitude.toString(),
      'location_source': locationSource,
      'reported_at': report.reportedAt.toUtc().toIso8601String(),
      'blocks_access': report.blocksAccess.toString(),
    };
    if (report.gpsAccuracy != null) {
      fields['gps_accuracy_m'] = report.gpsAccuracy!.toString();
    }
    if (report.placeName.trim().isNotEmpty) {
      fields['place_name'] = report.placeName.trim();
    }
    if (report.landmark.trim().isNotEmpty) {
      fields['landmark'] = report.landmark.trim();
    }
    if (report.contactName.trim().isNotEmpty) {
      fields['contact_name'] = report.contactName.trim();
    }
    if (report.contactPhone.trim().isNotEmpty) {
      fields['contact_phone'] = report.contactPhone.trim();
    }

    final response = await postMultipart(
      '/v1/reports',
      fields: fields,
      files: [await http.MultipartFile.fromPath('photo', report.photoPath)],
      bearerToken: bearerToken,
      idempotencyKey: clientReportUuid,
    );
    try {
      return BackendReport.fromSubmission(response);
    } on FormatException {
      throw const ApiResponseException(
        'The report submission response is invalid.',
      );
    }
  }

  Future<BackendReport> getReport(
    String referenceCode, {
    required String bearerToken,
  }) async {
    final response = await getJson(
      '/v1/reports/${Uri.encodeComponent(referenceCode)}',
      bearerToken: bearerToken,
    );
    if (response is! Map<String, dynamic>) {
      throw const ApiResponseException(
        'The report status response is invalid.',
      );
    }
    try {
      return BackendReport.fromJson(response);
    } on FormatException {
      throw const ApiResponseException('The report status response is invalid.');
    }
  }

  Future<List<BackendAIAnalysis>> getAiAnalysis(
    String referenceCode, {
    required String bearerToken,
  }) async {
    final response = await getJson(
      '/v1/reports/${Uri.encodeComponent(referenceCode)}/ai-analysis',
      bearerToken: bearerToken,
    );
    if (response is! List) {
      throw const ApiResponseException('The AI analysis response is invalid.');
    }
    try {
      return response
          .whereType<Map<String, dynamic>>()
          .map(BackendAIAnalysis.fromJson)
          .toList();
    } on FormatException {
      throw const ApiResponseException('The AI analysis response is invalid.');
    }
  }

  Future<Uint8List> getReportPhoto(
    String referenceCode, {
    required String bearerToken,
    bool annotated = false,
  }) async {
    final suffix = annotated ? 'annotated-photo' : 'photo';
    final request = http.Request(
      'GET',
      config.endpoint('/v1/reports/${Uri.encodeComponent(referenceCode)}/$suffix'),
    )..headers.addAll(_headers(bearerToken))
      ..headers['Accept'] = 'image/jpeg, image/png, image/webp';
    final response = await _send(request);
    if (response.statusCode != 200) throw ApiHttpException(response.statusCode);
    if (!(response.headers['content-type']?.toLowerCase().startsWith('image/') ?? false) ||
        response.bodyBytes.isEmpty) {
      throw const ApiResponseException('The report photo response is invalid.');
    }
    return response.bodyBytes;
  }

  Map<String, String> _baseHeaders() => const {'Accept': 'application/json'};

  Map<String, String> _headers(String? bearerToken) {
    final headers = <String, String>{..._baseHeaders()};
    if (bearerToken != null && bearerToken.isNotEmpty) {
      headers['Authorization'] = 'Bearer $bearerToken';
    }
    return headers;
  }

  Future<http.Response> _send(http.BaseRequest request) async {
    try {
      final streamed = await _client.send(request).timeout(timeout);
      return await http.Response.fromStream(streamed).timeout(timeout);
    } on TimeoutException {
      throw const ApiTimeoutException();
    } on SocketException {
      throw const ApiTransportException();
    } on http.ClientException {
      throw const ApiTransportException();
    } on ApiConfigurationException {
      rethrow;
    } catch (_) {
      throw const ApiTransportException();
    }
  }

  Object? _decodeSuccess(http.Response response) {
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw ApiHttpException(response.statusCode);
    }
    return _decodeJson(response);
  }

  Object? _decodeJson(http.Response response) {
    if (response.body.isEmpty) {
      throw const ApiResponseException('The backend returned an empty body.');
    }
    final contentType = response.headers['content-type']?.toLowerCase() ?? '';
    if (!contentType.startsWith('application/json')) {
      throw const ApiResponseException(
        'The backend returned an unexpected content type.',
      );
    }
    try {
      return jsonDecode(response.body);
    } on FormatException {
      throw const ApiResponseException('The backend returned malformed JSON.');
    }
  }

  void close() => _client.close();
}
