import 'package:flutter/foundation.dart';

class CollectorApiConfigurationException implements Exception {
  const CollectorApiConfigurationException(this.message);
  final String message;
  @override
  String toString() => message;
}

/// Collector-specific API origin. It deliberately does not read or change the
/// Citizen app's API configuration.
class CollectorApiConfig {
  CollectorApiConfig.fromEnvironment()
    : baseUri = _parse(const String.fromEnvironment('API_BASE_URL'));

  @visibleForTesting
  CollectorApiConfig.forTesting(String value) : baseUri = _parse(value);

  final Uri baseUri;

  static Uri _parse(String value) {
    final uri = Uri.tryParse(value.trim());
    if (uri == null ||
        !uri.hasAuthority ||
        uri.host.isEmpty ||
        (uri.scheme != 'https' && uri.scheme != 'http') ||
        uri.userInfo.isNotEmpty ||
        uri.query.isNotEmpty ||
        uri.fragment.isNotEmpty ||
        (uri.path.isNotEmpty && uri.path != '/')) {
      throw const CollectorApiConfigurationException(
        'Set --dart-define=API_BASE_URL to the backend HTTP(S) origin.',
      );
    }
    final loopback = {
      'localhost',
      '127.0.0.1',
      '::1',
    }.contains(uri.host.toLowerCase());
    if (uri.scheme == 'http' && (!kDebugMode || !loopback)) {
      throw const CollectorApiConfigurationException(
        'Use HTTPS for the backend. HTTP is allowed only for loopback in debug builds.',
      );
    }
    return uri.replace(path: '/', query: null, fragment: null);
  }

  Uri endpoint(String path) =>
      baseUri.resolve(path.replaceFirst(RegExp(r'^/'), ''));
}
