import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:smart_waste_app/core/api_config.dart';
import 'package:smart_waste_app/features/citizen/services/citizen_session_service.dart';
import 'package:smart_waste_app/features/citizen/services/clean_kampala_api_client.dart';
import 'package:smart_waste_app/features/citizen/services/secure_citizen_token_storage.dart';

class FakeTokenStore implements CitizenTokenStore {
  String? value;
  bool failWrite = false;

  @override
  Future<String?> readToken() async => value;

  @override
  Future<void> writeToken(String token) async {
    if (failWrite) {
      throw const CitizenTokenStorageException('secure write failed');
    }
    value = token;
  }

  @override
  Future<void> deleteToken() async {
    value = null;
  }
}

http.Response sessionResponse({
  int statusCode = 201,
  String token = 'test-citizen-token',
}) => http.Response(
  jsonEncode({'citizen_token': token, 'token_type': 'bearer'}),
  statusCode,
  headers: const {'content-type': 'application/json'},
);

CleanKampalaApiClient apiClient(http.Client client) => CleanKampalaApiClient(
  config: ApiConfig(baseUrl: 'https://api.example.test'),
  client: client,
);

void main() {
  test('creates and securely persists a missing session token', () async {
    final store = FakeTokenStore();
    var sessionRequests = 0;
    final client = apiClient(
      MockClient((request) async {
        sessionRequests++;
        expect(request.url.path, '/v1/citizen/session');
        return sessionResponse();
      }),
    );
    final service = CitizenSessionService(
      apiClient: client,
      tokenStorage: store,
    );

    expect(await service.getOrCreateToken(), 'test-citizen-token');
    expect(store.value, 'test-citizen-token');
    expect(sessionRequests, 1);
    client.close();
  });

  test('reuses an existing token without creating another session', () async {
    final store = FakeTokenStore()..value = 'existing-citizen-token';
    var sessionRequests = 0;
    final client = apiClient(
      MockClient((_) async {
        sessionRequests++;
        return sessionResponse();
      }),
    );
    final service = CitizenSessionService(
      apiClient: client,
      tokenStorage: store,
    );

    expect(await service.getOrCreateToken(), 'existing-citizen-token');
    expect(sessionRequests, 0);
    client.close();
  });

  for (final corruptedToken in ['', '   ']) {
    test(
      'does not create a session for a stored ${corruptedToken.isEmpty ? 'empty' : 'whitespace-only'} token',
      () async {
        final store = FakeTokenStore()..value = corruptedToken;
        var sessionRequests = 0;
        final client = apiClient(
          MockClient((_) async {
            sessionRequests++;
            return sessionResponse();
          }),
        );
        final service = CitizenSessionService(
          apiClient: client,
          tokenStorage: store,
        );

        await expectLater(
          service.getOrCreateToken(),
          throwsA(isA<CitizenSessionException>()),
        );
        expect(sessionRequests, 0);
        expect(store.value, corruptedToken);
        client.close();
      },
    );
  }

  test('concurrent callers share one session creation operation', () async {
    final store = FakeTokenStore();
    final responseGate = Completer<http.Response>();
    var sessionRequests = 0;
    final client = apiClient(
      MockClient((_) {
        sessionRequests++;
        return responseGate.future;
      }),
    );
    final service = CitizenSessionService(
      apiClient: client,
      tokenStorage: store,
    );

    final first = service.getOrCreateToken();
    final second = service.getOrCreateToken();
    await Future<void>.delayed(Duration.zero);
    expect(sessionRequests, 1);
    responseGate.complete(sessionResponse());
    expect(await Future.wait([first, second]), [
      'test-citizen-token',
      'test-citizen-token',
    ]);
    expect(store.value, 'test-citizen-token');
    client.close();
  });

  test(
    'clears a failed in-flight operation so a later attempt can retry',
    () async {
      final store = FakeTokenStore();
      var sessionRequests = 0;
      final client = apiClient(
        MockClient((_) async {
          sessionRequests++;
          if (sessionRequests == 1) throw http.ClientException('offline');
          return sessionResponse();
        }),
      );
      final service = CitizenSessionService(
        apiClient: client,
        tokenStorage: store,
      );

      await expectLater(
        service.getOrCreateToken(),
        throwsA(isA<ApiTransportException>()),
      );
      expect(await service.getOrCreateToken(), 'test-citizen-token');
      expect(sessionRequests, 2);
      client.close();
    },
  );

  test('does not return a session if secure persistence fails', () async {
    final store = FakeTokenStore()..failWrite = true;
    final client = apiClient(MockClient((_) async => sessionResponse()));
    final service = CitizenSessionService(
      apiClient: client,
      tokenStorage: store,
    );

    await expectLater(
      service.getOrCreateToken(),
      throwsA(isA<CitizenTokenStorageException>()),
    );
    expect(store.value, isNull);
    client.close();
  });

  test('does not replace an existing token after an HTTP 401', () async {
    final store = FakeTokenStore()..value = 'existing-citizen-token';
    var sessionRequests = 0;
    final client = apiClient(
      MockClient((request) async {
        if (request.url.path == '/v1/citizen/session') {
          sessionRequests++;
          return sessionResponse();
        }
        return http.Response('unauthorized', 401);
      }),
    );
    final service = CitizenSessionService(
      apiClient: client,
      tokenStorage: store,
    );
    final existing = await service.getOrCreateToken();

    await expectLater(
      client.getJson('/v1/reports', bearerToken: existing),
      throwsA(
        isA<ApiHttpException>().having(
          (error) => error.statusCode,
          'statusCode',
          401,
        ),
      ),
    );
    expect(await service.getOrCreateToken(), 'existing-citizen-token');
    expect(sessionRequests, 0);
    expect(store.value, 'existing-citizen-token');
    client.close();
  });

  test(
    'wraps an invalid session response without revealing token data',
    () async {
      final store = FakeTokenStore();
      final client = apiClient(
        MockClient(
          (_) async => http.Response(
            jsonEncode({'citizen_token': '', 'token_type': 'bearer'}),
            201,
            headers: const {'content-type': 'application/json'},
          ),
        ),
      );
      final service = CitizenSessionService(
        apiClient: client,
        tokenStorage: store,
      );

      await expectLater(
        service.getOrCreateToken(),
        throwsA(isA<CitizenSessionException>()),
      );
      expect(store.value, isNull);
      client.close();
    },
  );
}
