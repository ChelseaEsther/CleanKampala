import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite/sqflite.dart';
import 'package:smart_waste_app/features/citizen/services/local_reports_db.dart';

class _RecordingDatabase implements Database {
  final statements = <String>[];

  @override
  Future<void> execute(String sql, [List<Object?>? arguments]) async {
    statements.add(sql);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  test('version 4 migration is additive and gates legacy pending reports', () async {
    final database = _RecordingDatabase();

    await LocalReportsDb.upgradeForTesting(database, 3);

    expect(database.statements, hasLength(4));
    expect(database.statements[0], contains('ADD COLUMN location_source TEXT'));
    expect(database.statements[1], contains('ADD COLUMN sync_error_code TEXT'));
    expect(database.statements[2], contains('ADD COLUMN backend_ai_status TEXT'));
    expect(database.statements[3], contains("sync_error_code = 'location_source_unknown'"));
    expect(database.statements[3], contains("sync_state = 'pending'"));
    expect(database.statements.join('\n'), isNot(contains('DROP TABLE')));
    expect(database.statements.join('\n'), isNot(contains('DELETE FROM')));
    expect(database.statements.join('\n'), isNot(contains('photo_path =')));
  });

  test('older migration paths preserve local-only defaults and add sync fields', () async {
    final database = _RecordingDatabase();

    await LocalReportsDb.upgradeForTesting(database, 2);

    expect(database.statements.first, contains('client_report_uuid'));
    expect(
      database.statements.any((sql) => sql.contains("DEFAULT 'local_only'")),
      isTrue,
    );
    expect(database.statements.last, contains('location_source_unknown'));
    expect(database.statements.join('\n'), isNot(contains('DROP')));
  });
}
