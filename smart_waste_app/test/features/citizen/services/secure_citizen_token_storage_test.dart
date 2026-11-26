import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smart_waste_app/features/citizen/services/secure_citizen_token_storage.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const channel = MethodChannel('plugins.it_nomads.com/flutter_secure_storage');
  final values = <String, String>{};
  var failMethod = '';

  setUp(() {
    values.clear();
    failMethod = '';
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
          if (call.method == failMethod) {
            throw PlatformException(code: 'storage_failure');
          }
          final arguments = Map<Object?, Object?>.from(call.arguments as Map);
          final key = arguments['key'] as String?;
          switch (call.method) {
            case 'read':
              return values[key];
            case 'write':
              values[key!] = arguments['value'] as String;
              return null;
            case 'delete':
              values.remove(key);
              return null;
            default:
              throw PlatformException(code: 'unsupported_method');
          }
        });
  });

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null);
  });

  test('reads, writes and deletes through secure storage', () async {
    final storage = SecureCitizenTokenStorage(
      storage: const FlutterSecureStorage(),
    );

    expect(await storage.readToken(), isNull);
    await storage.writeToken('test-citizen-token');
    expect(await storage.readToken(), 'test-citizen-token');
    await storage.deleteToken();
    expect(await storage.readToken(), isNull);
  });

  test('rejects an empty stored token without deleting it', () async {
    const storageKey = 'cleankampala.citizen_token.v1';
    values[storageKey] = '';
    final storage = SecureCitizenTokenStorage(
      storage: const FlutterSecureStorage(),
    );

    await expectLater(
      storage.readToken(),
      throwsA(isA<CitizenTokenStorageException>()),
    );
    expect(values[storageKey], '');
  });

  test('rejects a whitespace-only stored token without deleting it', () async {
    const storageKey = 'cleankampala.citizen_token.v1';
    values[storageKey] = '   ';
    final storage = SecureCitizenTokenStorage(
      storage: const FlutterSecureStorage(),
    );

    await expectLater(
      storage.readToken(),
      throwsA(isA<CitizenTokenStorageException>()),
    );
    expect(values[storageKey], '   ');
  });

  test('wraps secure-storage read failures without exposing values', () async {
    failMethod = 'read';
    final storage = SecureCitizenTokenStorage(
      storage: const FlutterSecureStorage(),
    );

    await expectLater(
      storage.readToken(),
      throwsA(isA<CitizenTokenStorageException>()),
    );
  });

  test('wraps secure-storage write and delete failures', () async {
    final storage = SecureCitizenTokenStorage(
      storage: const FlutterSecureStorage(),
    );
    failMethod = 'write';
    await expectLater(
      storage.writeToken('test-citizen-token'),
      throwsA(isA<CitizenTokenStorageException>()),
    );
    failMethod = 'delete';
    await expectLater(
      storage.deleteToken(),
      throwsA(isA<CitizenTokenStorageException>()),
    );
  });

  test('refuses to store an empty token', () async {
    final storage = SecureCitizenTokenStorage(
      storage: const FlutterSecureStorage(),
    );
    await expectLater(
      storage.writeToken('  '),
      throwsA(isA<CitizenTokenStorageException>()),
    );
  });
}
