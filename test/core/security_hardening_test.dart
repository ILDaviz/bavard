import 'package:bavard/bavard.dart';
import 'package:bavard/schema.dart';
import 'package:bavard/testing.dart';
import 'package:test/test.dart';

class _User extends Model {
  @override
  String get table => 'users';

  _User([super.attributes]);

  @override
  _User fromMap(Map<String, dynamic> map) => _User(map);
}

void main() {
  late MockDatabaseSpy db;

  setUp(() {
    db = MockDatabaseSpy();
    DatabaseManager().setDatabase(db);
  });

  group('Identifier validation and escaping', () {
    test('update() rejects invalid column identifiers', () async {
      await expectLater(
        () => _User().query().update({'name" = 1; --': 'x'}),
        throwsA(isA<InvalidQueryException>()),
      );
    });

    test('having*() rejects invalid non-function column identifiers', () {
      expect(
        () => _User().query().having('count; DROP TABLE users', 1),
        throwsA(isA<InvalidQueryException>()),
      );
      expect(
        () => _User().query().havingNull('bad"col'),
        throwsA(isA<InvalidQueryException>()),
      );
    });

    test('wrap() escapes embedded double quotes in both grammars', () {
      final pg = PostgresGrammar();
      final sq = SQLiteGrammar();

      expect(pg.wrap('a"b'), '"a""b"');
      expect(sq.wrap('a"b'), '"a""b"');
      expect(pg.wrap('"a"b"'), '"a""b"');
      expect(sq.wrap('"a"b"'), '"a""b"');
    });
  });

  group('DDL and JSON path quoting', () {
    test('dropIfExists quotes table name', () async {
      await Schema(db).dropIfExists('users');
      expect(db.lastSql, 'DROP TABLE IF EXISTS "users"');
    });

    test('escapes single quotes in enum CHECK and SQLite defaults', () {
      final bp = Blueprint('items');
      bp.enumCol('label', ["it's", 'ok']);
      bp.string('note').defaultTo("O'Brien");

      final pgSql = PostgresGrammar().compileCreateTable(bp);
      expect(pgSql, contains("CHECK (\"label\" IN ('it''s', 'ok'))"));

      final sqSql = SQLiteGrammar().compileCreateTable(bp);
      expect(sqSql, contains("CHECK (\"label\" IN ('it''s', 'ok'))"));
      expect(sqSql, contains("DEFAULT 'O''Brien'"));
    });

    test('JsonPathColumn escapes single quotes in path', () {
      final col = const JsonColumn('meta').key<String>("a'b");
      expect(col.toString(), "json_extract(meta, '\$.a''b')");
    });
  });
}
