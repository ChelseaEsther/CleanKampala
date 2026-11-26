import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:http/http.dart' as http;

import 'collector_api_config.dart';
import 'collector_token_store.dart';

class CollectorApiException implements Exception {
  const CollectorApiException(this.message, {this.statusCode});
  final String message;
  final int? statusCode;
  @override
  String toString() => message;
}

class CollectorAuthenticationException extends CollectorApiException {
  const CollectorAuthenticationException([
    super.message = 'Sign-in details are incorrect or the session has expired.',
  ]);
}

class CollectorApiClient {
  CollectorApiClient({
    required this.config,
    required this.tokenStore,
    http.Client? client,
    this.timeout = const Duration(seconds: 25),
    this.onUnauthorized,
  }) : _client = client ?? http.Client();

  final CollectorApiConfig config;
  final CollectorTokenStore tokenStore;
  final http.Client _client;
  final Duration timeout;
  final void Function()? onUnauthorized;

  Uri uri(String path) => config.endpoint(path);

  Future<Map<String, dynamic>> getJson(
    String path, {
    String? token,
    Map<String, String>? query,
  }) async {
    final endpoint = uri(path).replace(queryParameters: query);
    final response = await _send(
      () => _client.get(endpoint, headers: _headers(token)),
    );
    return _decodeObject(response);
  }

  Future<Map<String, dynamic>> postJson(
    String path,
    Map<String, Object?> body, {
    String? token,
  }) async {
    final response = await _send(
      () => _client.post(
        uri(path),
        headers: _headers(token, json: true),
        body: jsonEncode(body),
      ),
    );
    return _decodeObject(response);
  }

  Future<void> delete(String path, {required String token}) async {
    final response = await _send(
      () => _client.delete(uri(path), headers: _headers(token)),
    );
    if (response.statusCode == 401) await _handleUnauthorized();
    if (response.statusCode < 200 || response.statusCode >= 300) {
      _throwResponse(response);
    }
  }

  Future<Map<String, dynamic>> postCollection({
    required String path,
    required String token,
    required String idempotencyKey,
    String? note,
    String? photoPath,
  }) async {
    final request = http.MultipartRequest('POST', uri(path))
      ..headers.addAll(_headers(token))
      ..headers['Idempotency-Key'] = idempotencyKey;
    if (note != null && note.isNotEmpty) request.fields['note'] = note;
    if (photoPath != null) {
      request.files.add(
        await http.MultipartFile.fromPath('after_photo', photoPath),
      );
    }
    final streamed = await _send(() => _client.send(request));
    final response = await http.Response.fromStream(streamed).timeout(
      timeout,
      onTimeout: () => throw const CollectorApiException(
        'The API request timed out. Please try again.',
      ),
    );
    return _decodeObject(response);
  }

  Future<Uint8List> getProtectedPhoto(
    String path, {
    required String token,
  }) async {
    final response = await _send(
      () => _client.get(uri(path), headers: _headers(token)),
    );
    if (response.statusCode == 401) await _handleUnauthorized();
    if (response.statusCode < 200 || response.statusCode >= 300) {
      _throwResponse(response);
    }
    return response.bodyBytes;
  }

  Map<String, String> _headers(String? token, {bool json = false}) => {
    'Accept': 'application/json',
    if (json) 'Content-Type': 'application/json',
    if (token != null) 'Authorization': 'Bearer $token',
  };

  Future<T> _send<T>(Future<T> Function() operation) async {
    try {
      return await operation().timeout(timeout);
    } on CollectorApiException {
      rethrow;
    } on SocketException {
      throw const CollectorApiException(
        'Could not reach the CleanKampala API. Check the connection and API address.',
      );
    } on IOException {
      throw const CollectorApiException(
        'Could not reach the CleanKampala API. Check the connection and API address.',
      );
    } on http.ClientException {
      throw const CollectorApiException(
        'Could not reach the CleanKampala API. Check the connection and API address.',
      );
    } on FormatException {
      throw const CollectorApiException(
        'The API returned an unreadable response.',
      );
    } on TimeoutException {
      throw const CollectorApiException(
        'The API request timed out. Please try again.',
      );
    }
  }

  Future<Map<String, dynamic>> _decodeObject(http.Response response) async {
    if (response.statusCode == 401) await _handleUnauthorized();
    if (response.statusCode < 200 || response.statusCode >= 300) {
      _throwResponse(response);
    }
    Object? decoded;
    try {
      decoded = jsonDecode(utf8.decode(response.bodyBytes));
    } on FormatException {
      throw const CollectorApiException(
        'The API returned an unreadable response.',
      );
    }
    if (decoded is! Map<String, dynamic>) {
      throw const CollectorApiException(
        'The API returned an unexpected response.',
      );
    }
    return decoded;
  }

  Future<void> _handleUnauthorized() async {
    try {
      await tokenStore.clear();
    } on CollectorTokenStorageException {
      // Preserve the server's 401 meaning so the app can return to sign-in.
      throw const CollectorAuthenticationException();
    }
    onUnauthorized?.call();
    throw const CollectorAuthenticationException();
  }

  Never _throwResponse(http.Response response) {
    if (response.statusCode == 401) {
      throw const CollectorAuthenticationException();
    }
    final message = response.statusCode == 409
        ? _conflictDetail(response) ??
              'This task has changed. Refresh it and try again.'
        : switch (response.statusCode) {
            403 => 'You are not authorised to access this task.',
            404 => 'The requested task or resource was not found.',
            422 => 'The API rejected the submitted information.',
            _ =>
              'The CleanKampala API returned an error (${response.statusCode}).',
          };
    throw CollectorApiException(message, statusCode: response.statusCode);
  }

  String? _conflictDetail(http.Response response) {
    try {
      final decoded = jsonDecode(utf8.decode(response.bodyBytes));
      if (decoded is Map<String, dynamic> && decoded['detail'] is String) {
        final detail = (decoded['detail'] as String).trim();
        if (detail.isNotEmpty && detail.length <= 250) return detail;
      }
    } on FormatException {
      return null;
    }
    return null;
  }

  void close() => _client.close();
}
