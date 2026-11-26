class CitizenSession {
  const CitizenSession({required this.citizenToken, required this.tokenType});

  final String citizenToken;
  final String tokenType;

  factory CitizenSession.fromJson(Map<String, dynamic> json) {
    final token = json['citizen_token'];
    final tokenType = json['token_type'];
    if (token is! String || token.trim().isEmpty) {
      throw const FormatException('Session response has no citizen token.');
    }
    if (tokenType is! String || tokenType.toLowerCase() != 'bearer') {
      throw const FormatException(
        'Session response has an invalid token type.',
      );
    }
    return CitizenSession(citizenToken: token, tokenType: tokenType);
  }

  @override
  String toString() =>
      'CitizenSession(citizenToken: [REDACTED], tokenType: $tokenType)';
}
