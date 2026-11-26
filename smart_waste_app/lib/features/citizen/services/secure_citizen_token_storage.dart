import 'package:flutter_secure_storage/flutter_secure_storage.dart';

abstract interface class CitizenTokenStore {
  Future<String?> readToken();
  Future<void> writeToken(String token);
  Future<void> deleteToken();
}

class CitizenTokenStorageException implements Exception {
  const CitizenTokenStorageException(this.message);

  final String message;

  @override
  String toString() => 'CitizenTokenStorageException: $message';
}

class SecureCitizenTokenStorage implements CitizenTokenStore {
  SecureCitizenTokenStorage({FlutterSecureStorage? storage})
    : _storage = storage ?? const FlutterSecureStorage();

  static const String _storageKey = 'cleankampala.citizen_token.v1';
  final FlutterSecureStorage _storage;

  @override
  Future<String?> readToken() async {
    try {
      final value = await _storage.read(key: _storageKey);
      if (value == null) return null;
      if (value.trim().isEmpty) {
        throw const CitizenTokenStorageException(
          'Secure storage contains an invalid citizen session.',
        );
      }
      return value;
    } on CitizenTokenStorageException {
      rethrow;
    } catch (_) {
      throw const CitizenTokenStorageException(
        'Unable to read the citizen session from secure storage.',
      );
    }
  }

  @override
  Future<void> writeToken(String token) async {
    if (token.trim().isEmpty) {
      throw const CitizenTokenStorageException(
        'Refusing to store an empty citizen session.',
      );
    }
    try {
      await _storage.write(key: _storageKey, value: token);
    } catch (_) {
      throw const CitizenTokenStorageException(
        'Unable to store the citizen session securely.',
      );
    }
  }

  @override
  Future<void> deleteToken() async {
    try {
      await _storage.delete(key: _storageKey);
    } catch (_) {
      throw const CitizenTokenStorageException(
        'Unable to remove the citizen session from secure storage.',
      );
    }
  }
}
