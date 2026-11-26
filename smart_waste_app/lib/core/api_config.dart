import 'package:flutter/foundation.dart';

class ApiConfigurationException implements Exception {
  const ApiConfigurationException(this.message);

  final String message;

  @override
  String toString() => 'ApiConfigurationException: $message';
}

class ApiConfig {
  ApiConfig({required String baseUrl})
    : baseUri = _parseBaseUri(baseUrl, allowLoopbackHttp: kDebugMode);

  @visibleForTesting
  ApiConfig.forTesting({required String baseUrl, required bool debugMode})
    : baseUri = _parseBaseUri(
        baseUrl,
        allowLoopbackHttp: debugMode && kDebugMode,
      );

  factory ApiConfig.fromEnvironment() => ApiConfig(
    baseUrl: const String.fromEnvironment('CLEANKAMPALA_API_BASE_URL'),
  );

  final Uri baseUri;

  static Uri _parseBaseUri(String value, {required bool allowLoopbackHttp}) {
    final uri = Uri.tryParse(value.trim());
    if (uri == null ||
        !uri.hasAuthority ||
        uri.host.isEmpty ||
        (uri.scheme != 'http' && uri.scheme != 'https') ||
        uri.userInfo.isNotEmpty ||
        uri.query.isNotEmpty ||
        uri.fragment.isNotEmpty ||
        (uri.path.isNotEmpty && uri.path != '/')) {
      throw const ApiConfigurationException(
        'Set CLEANKAMPALA_API_BASE_URL to an HTTP(S) origin.',
      );
    }
    final localDevelopmentHosts = {'localhost', '127.0.0.1', '::1'};
    final isLocalDevelopmentHost = localDevelopmentHosts.contains(
      uri.host.toLowerCase(),
    );
    if (uri.scheme == 'http' &&
        (!allowLoopbackHttp || !isLocalDevelopmentHost)) {
      throw const ApiConfigurationException(
        'HTTP is permitted only for loopback development addresses in debug builds.',
      );
    }
    return uri.replace(path: '/', query: null, fragment: null);
  }

  Uri endpoint(String path) {
    final relativePath = path.startsWith('/') ? path.substring(1) : path;
    return baseUri.resolve(relativePath);
  }
}
