import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:smart_waste_app/core/api_config.dart';
import 'package:smart_waste_app/features/citizen/models/my_report.dart';
import 'package:smart_waste_app/features/citizen/services/clean_kampala_api_client.dart';

ApiConfig testConfig() => ApiConfig(baseUrl: 'https://api.example.test');

http.Response jsonResponse(Object body, {int statusCode = 200}) =>
    http.Response(
      jsonEncode(body),
      statusCode,
      headers: const {'content-type': 'application/json; charset=utf-8'},
    );

void main() {
  test('accepts HTTPS in debug and release modes', () {
    expect(
      ApiConfig.forTesting(
        baseUrl: 'https://api.example.test',
        debugMode: true,
      ).baseUri.scheme,
      'https',
    );
    expect(
      ApiConfig.forTesting(
        baseUrl: 'https://api.example.test',
        debugMode: false,
      ).baseUri.scheme,
      'https',
    );
  });

  test('accepts explicit loopback HTTP addresses only in debug mode', () {
    for (final address in [
      'http://localhost:8000',
      'http://127.0.0.1:8000',
      'http://[::1]:8000',
    ]) {
      expect(
        ApiConfig.forTesting(baseUrl: address, debugMode: true).baseUri.scheme,
        'http',
      );
    }
  });

  test('rejects non-local HTTP in debug mode', () {
    for (final address in [
      'http://10.0.2.2:8000',
      'http://192.168.1.20:8000',
      'http://localhost.example.test:8000',
    ]) {
      expect(
        () => ApiConfig.forTesting(baseUrl: address, debugMode: true),
        throwsA(isA<ApiConfigurationException>()),
      );
    }
  });

  test('rejects HTTP in release mode, including loopback', () {
    expect(
      () => ApiConfig.forTesting(
        baseUrl: 'http://127.0.0.1:8000',
        debugMode: false,
      ),
      throwsA(isA<ApiConfigurationException>()),
    );
  });

  test('rejects invalid and unsupported URL schemes', () {
    for (final address in [
      '',
      'file:///tmp/api',
      'ftp://api.example.test',
      'https://user:password@api.example.test',
    ]) {
      expect(
        () => ApiConfig.forTesting(baseUrl: address, debugMode: true),
        throwsA(isA<ApiConfigurationException>()),
      );
    }
  });

  test('creates a citizen session with no request body', () async {
    final client = CleanKampalaApiClient(
      config: testConfig(),
      client: MockClient((request) async {
        expect(request.method, 'POST');
        expect(request.url.path, '/v1/citizen/session');
        expect(request.body, isEmpty);
        return jsonResponse({
          'citizen_token': 'test-citizen-token',
          'token_type': 'bearer',
        }, statusCode: 201);
      }),
    );

    final session = await client.createCitizenSession();
    expect(session.citizenToken, 'test-citizen-token');
    expect(session.tokenType, 'bearer');
    expect(session.toString(), isNot(contains('test-citizen-token')));
    client.close();
  });

  test('rejects malformed citizen session responses', () async {
    final client = CleanKampalaApiClient(
      config: testConfig(),
      client: MockClient(
        (_) async => jsonResponse({
          'citizen_token': '',
          'token_type': 'bearer',
        }, statusCode: 201),
      ),
    );

    await expectLater(
      client.createCitizenSession(),
      throwsA(isA<ApiResponseException>()),
    );
    client.close();
  });

  test('sends JSON and bearer headers for authenticated requests', () async {
    var count = 0;
    final client = CleanKampalaApiClient(
      config: testConfig(),
      client: MockClient((request) async {
        count++;
        expect(request.headers['authorization'], 'Bearer test-citizen-token');
        if (request.method == 'POST') {
          expect(jsonDecode(request.body), {'sample': true});
        }
        return jsonResponse({'ok': true});
      }),
    );

    expect(
      await client.getJson('/v1/reports', bearerToken: 'test-citizen-token'),
      {'ok': true},
    );
    expect(
      await client.postJson(
        '/v1/example',
        body: {'sample': true},
        bearerToken: 'test-citizen-token',
      ),
      {'ok': true},
    );
    expect(count, 2);
    client.close();
  });

  test('constructs multipart fields and file parts', () async {
    final client = CleanKampalaApiClient(
      config: testConfig(),
      client: MockClient((request) async {
        expect(request, isA<http.Request>());
        expect(request.headers['authorization'], 'Bearer test-citizen-token');
        expect(
          request.headers['content-type'],
          startsWith('multipart/form-data;'),
        );
        expect(request.body, contains('latitude'));
        expect(request.body, contains('photo'));
        return jsonResponse({'accepted': true});
      }),
    );

    final result = await client.postMultipart(
      '/v1/reports',
      fields: const {'latitude': '0.31'},
      files: [
        http.MultipartFile.fromBytes('photo', [1, 2, 3], filename: 'waste.jpg'),
      ],
      bearerToken: 'test-citizen-token',
    );
    expect(result, {'accepted': true});
    client.close();
  });

  test('submits saved report fields, photo, bearer and stable idempotency key', () async {
    final directory = await Directory.systemTemp.createTemp('ck-report-api-');
    final photo = File('${directory.path}${Platform.pathSeparator}waste.jpg');
    await photo.writeAsBytes([1, 2, 3]);
    final report = MyReport(
      id: 'local-reference',
      photoPath: photo.path,
      latitude: 0.3123,
      longitude: 32.581,
      placeName: 'Kampala',
      landmark: 'Market',
      contactName: 'Citizen',
      contactPhone: '+256772123456',
      blocksAccess: true,
      gpsAccuracy: 6.5,
      reportedAt: DateTime.utc(2026, 11, 19),
      clientReportUuid: '343f21c4-9edc-4dca-90f7-84d686f53312',
      locationSource: 'gps',
      syncState: ReportSyncState.pending,
    );
    final client = CleanKampalaApiClient(
      config: testConfig(),
      client: MockClient((request) async {
        expect(request.method, 'POST');
        expect(request.url.path, '/v1/reports');
        expect(request.headers['authorization'], 'Bearer test-citizen-token');
        expect(
          request.headers['idempotency-key'],
          '343f21c4-9edc-4dca-90f7-84d686f53312',
        );
        expect(request.body, contains('name="latitude"\r\n\r\n0.3123'));
        expect(request.body, contains('name="longitude"\r\n\r\n32.581'));
        expect(request.body, contains('name="location_source"\r\n\r\ngps'));
        expect(request.body, contains('name="reported_at"'));
        expect(request.body, contains('2026-11-19T00:00:00.000Z'));
        expect(request.body, contains('name="blocks_access"\r\n\r\ntrue'));
        expect(request.body, contains('name="contact_phone"'));
        expect(request.body, contains('name="photo"'));
        return jsonResponse({
          'report': {
            'id': 'server-id',
            'reference_code': 'KMP-2026-ABCDEF0123',
            'ai_status': 'queued',
            'collection_status': 'reported',
          },
          'citizen_token': null,
          'duplicate': false,
        }, statusCode: 201);
      }),
    );

    try {
      final result = await client.submitReport(
        report,
        bearerToken: 'test-citizen-token',
      );
      expect(result.id, 'server-id');
      expect(result.referenceCode, 'KMP-2026-ABCDEF0123');
      expect(result.aiStatus, 'queued');
      expect(result.collectionStatus, 'reported');
      expect(result.duplicate, isFalse);
    } finally {
      client.close();
      await directory.delete(recursive: true);
    }
  });

  test('fetches a report by its server reference', () async {
    final client = CleanKampalaApiClient(
      config: testConfig(),
      client: MockClient((request) async {
        expect(request.method, 'GET');
        expect(request.url.path, '/v1/reports/KMP-2026-ABCDEF0123');
        expect(request.headers['authorization'], 'Bearer test-citizen-token');
        return jsonResponse({
          'id': 'server-id',
          'reference_code': 'KMP-2026-ABCDEF0123',
          'ai_status': 'queued',
          'collection_status': 'rejected',
        });
      }),
    );
    final result = await client.getReport(
      'KMP-2026-ABCDEF0123',
      bearerToken: 'test-citizen-token',
    );
    expect(result.collectionStatus, 'rejected');
    client.close();
  });

  test('returns typed HTTP errors including 401', () async {
    final client = CleanKampalaApiClient(
      config: testConfig(),
      client: MockClient((_) async => http.Response('unauthorized', 401)),
    );

    await expectLater(
      client.getJson('/v1/reports', bearerToken: 'test-citizen-token'),
      throwsA(
        isA<ApiHttpException>().having(
          (error) => error.statusCode,
          'statusCode',
          401,
        ),
      ),
    );
    client.close();
  });

  test('returns a typed timeout error', () async {
    final neverCompletes = Completer<http.Response>();
    final client = CleanKampalaApiClient(
      config: testConfig(),
      timeout: const Duration(milliseconds: 5),
      client: MockClient((_) => neverCompletes.future),
    );

    await expectLater(
      client.getJson('/v1/reports'),
      throwsA(isA<ApiTimeoutException>()),
    );
    client.close();
  });

  test('returns a typed transport error', () async {
    final client = CleanKampalaApiClient(
      config: testConfig(),
      client: MockClient((_) async => throw http.ClientException('offline')),
    );

    await expectLater(
      client.getJson('/v1/reports'),
      throwsA(isA<ApiTransportException>()),
    );
    client.close();
  });

  test('returns a typed malformed-response error', () async {
    final client = CleanKampalaApiClient(
      config: testConfig(),
      client: MockClient(
        (_) async => http.Response(
          'not-json',
          200,
          headers: const {'content-type': 'application/json'},
        ),
      ),
    );

    await expectLater(
      client.getJson('/v1/reports'),
      throwsA(isA<ApiResponseException>()),
    );
    client.close();
  });

  test('rejects a missing or invalid base URL', () {
    expect(
      () => ApiConfig(baseUrl: ''),
      throwsA(isA<ApiConfigurationException>()),
    );
    expect(
      () => ApiConfig(baseUrl: 'file:///tmp/api'),
      throwsA(isA<ApiConfigurationException>()),
    );
  });
}
