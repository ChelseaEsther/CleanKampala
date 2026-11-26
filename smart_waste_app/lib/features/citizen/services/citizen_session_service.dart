import 'clean_kampala_api_client.dart';
import 'secure_citizen_token_storage.dart';

class CitizenSessionException implements Exception {
  const CitizenSessionException(this.message);

  final String message;

  @override
  String toString() => 'CitizenSessionException: $message';
}

class CitizenSessionService {
  CitizenSessionService({required this.apiClient, required this.tokenStorage});

  final CleanKampalaApiClient apiClient;
  final CitizenTokenStore tokenStorage;
  Future<String>? _sessionOperation;

  Future<String> getOrCreateToken() {
    final current = _sessionOperation;
    if (current != null) return current;

    final operation = _readOrCreateToken();
    _sessionOperation = operation;
    return operation.whenComplete(() {
      if (identical(_sessionOperation, operation)) {
        _sessionOperation = null;
      }
    });
  }

  Future<String> _readOrCreateToken() async {
    final storedToken = await tokenStorage.readToken();
    if (storedToken != null) {
      if (storedToken.trim().isEmpty) {
        throw const CitizenSessionException(
          'Secure storage contains an invalid citizen session.',
        );
      }
      return storedToken;
    }

    try {
      final session = await apiClient.createCitizenSession();
      await tokenStorage.writeToken(session.citizenToken);
      return session.citizenToken;
    } on ApiResponseException {
      throw const CitizenSessionException(
        'The backend returned an invalid citizen session.',
      );
    }
  }
}
