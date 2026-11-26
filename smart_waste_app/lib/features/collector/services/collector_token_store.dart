import 'package:flutter_secure_storage/flutter_secure_storage.dart';

class CollectorTokenStorageException implements Exception {
  const CollectorTokenStorageException(this.message);
  final String message;
  @override
  String toString() => message;
}

abstract interface class CollectorTokenStore {
  Future<String?> read();
  Future<void> write(String token);
  Future<void> clear();
}

class SecureCollectorTokenStore implements CollectorTokenStore {
  SecureCollectorTokenStore({FlutterSecureStorage? storage})
    : _storage = storage ?? const FlutterSecureStorage();

  static const _key = 'cleankampala.collector_token.v1';
  final FlutterSecureStorage _storage;

  @override
  Future<String?> read() async {
    try {
      return await _storage.read(key: _key);
    } catch (_) {
      throw const CollectorTokenStorageException(
        'The saved Collector session could not be read. Sign in again.',
      );
    }
  }

  @override
  Future<void> write(String token) async {
    try {
      await _storage.write(key: _key, value: token);
    } catch (_) {
      throw const CollectorTokenStorageException(
        'The Collector session could not be saved securely.',
      );
    }
  }

  @override
  Future<void> clear() async {
    try {
      await _storage.delete(key: _key);
    } catch (_) {
      throw const CollectorTokenStorageException(
        'The saved Collector session could not be cleared.',
      );
    }
  }
}
