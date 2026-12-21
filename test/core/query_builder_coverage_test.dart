import 'dart:async';

import 'package:bavard/bavard.dart';
import 'package:bavard/schema.dart';
import 'package:bavard/testing.dart';
import 'package:test/test.dart';

class _User extends Model with HasTimestamps {
  @override
  String get table => 'users';

  _User([super.attributes]);

  @override
  _User fromMap(Map<String, dynamic> map) => _User(map);
}

class _PlainUser extends Model {
  @override
  String get table => 'users';

  _PlainUser([super.attributes]);

  @override
  _PlainUser fromMap(Map<String, dynamic> map) => _PlainUser(map);
}

class _FailingDb extends MockDatabaseSpy {
  @override
  Future<List<Map<String, dynamic>>> getAll(
    String sql, [
    List<dynamic>? arguments,
  ]) async {
    throw StateError('boom');
  }
}

void main() {
  late MockDatabaseSpy db;

  setUp(() {
    db = MockDatabaseSpy();
    DatabaseManager().setDatabase(db);
  });

  group('UnionClauses', () {
    test('compiles INTERSECT and EXCEPT queries', () {
      final a = _User().query().where('role', 'admin');
      final b = _User().query().where('active', 1);

      expect(
        a.intersect(b).toSql(),
        'SELECT "users".* FROM "users" WHERE "role" = ? '
        'INTERSECT SELECT "users".* FROM "users" WHERE "active" = ?',
      );

      final c = _User().query().where('role', 'admin');
      final d = _User().query().where('banned', 1);
      expect(
        c.except(d).toSql(),
        'SELECT "users".* FROM "users" WHERE "role" = ? '
        'EXCEPT SELECT "users".* FROM "users" WHERE "banned" = ?',
      );
    });
  });

  group('SelectClauses', () {
    test('selectRaw replaces * and appends to existing selection', () {
      final q1 = _User().query().selectRaw('COUNT(*) as total');
      expect(q1.toSql(), 'SELECT COUNT(*) as total FROM "users"');

      final q2 = _User().query().select(['id']).selectRaw('COUNT(*) as total');
      expect(q2.toSql(), 'SELECT "id", COUNT(*) as total FROM "users"');
    });
  });

  group('WhereClauses extra branches', () {
    test('handles empty whereIn, between/exists OR/NOT variants', () {
      final q1 = _User().query().whereIn('id', []);
      expect(q1.toSql(), contains('WHERE 0 = 1'));

      final q2 = _User()
          .query()
          .where('a', 1)
          .orWhereBetween('age', [18, 30])
          .orWhereNotBetween('score', [0, 10]);
      expect(q2.toSql(), contains('OR "age" BETWEEN ? AND ?'));
      expect(q2.toSql(), contains('OR "score" NOT BETWEEN ? AND ?'));

      final sub = _User().query().select(['1']);
      final q3 = _User()
          .query()
          .where('a', 1)
          .orWhereExists(sub)
          .orWhereNotExists(sub);
      expect(q3.toSql(), contains('OR EXISTS ('));
      expect(q3.toSql(), contains('OR NOT EXISTS ('));
    });

    test('resolves empty schema column name on WhereCondition', () {
      final q = _User().query().where(const IdColumn(null).equals(5));
      expect(q.toSql(), contains('"users"."id" = ?'));
    });
  });

  group('HavingClauses', () {
    test('supports orHavingRaw, havingNull, havingNotNull, havingBetween', () {
      final q = _User()
          .query()
          .groupBy(['role'])
          .having('count', 5, operator: '>')
          .orHavingRaw('SUM(age) > ?', [100])
          .havingNull('deleted_at')
          .havingNotNull('created_at')
          .havingBetween('AVG(score)', 10, 50);

      final sql = q.toSql();
      expect(sql, contains('HAVING "count" > ?'));
      expect(sql, contains('OR SUM(age) > ?'));
      expect(sql, contains('AND "deleted_at" IS NULL'));
      expect(sql, contains('AND "created_at" IS NOT NULL'));
      expect(sql, contains('AND AVG(score) BETWEEN ? AND ?'));
    });

    test('rejects invalid having operator', () {
      expect(
        () => _User().query().having('count', 5, operator: 'LIKE'),
        throwsA(isA<InvalidQueryException>()),
      );
    });
  });

  group('AggregateQueries edge cases', () {
    test('executes scalar aggregates over unions', () async {
      db.setMockData({
        'SELECT SUM': [
          {'aggregate': 15},
        ],
      });
      final q1 = _User().query().where('role', 'a');
      final q2 = _User().query().where('role', 'b');
      expect(await q1.union(q2).sum('score'), 15);

      db.setMockData({'SELECT SUM': []});
      final q3 = _User().query().where('role', 'a');
      final q4 = _User().query().where('role', 'b');
      expect(await q3.union(q4).sum('score'), 0);

      db.setMockData({
        'SELECT AVG': [
          {'aggregate': 'not-a-number'},
        ],
      });
      expect(await _User().query().avg('score'), isNull);
    });

    test('wraps database errors in QueryException', () async {
      DatabaseManager().setDatabase(_FailingDb());

      await expectLater(
        () => _User().query().groupBy(['role']).count(),
        throwsA(isA<QueryException>()),
      );
      await expectLater(
        () => _User().query().union(_User().query()).sum('score'),
        throwsA(isA<QueryException>()),
      );
      await expectLater(
        () => _User().query().sum('score'),
        throwsA(isA<QueryException>()),
      );
      await expectLater(
        () => _User().query().get(),
        throwsA(isA<QueryException>()),
      );
    });
  });

  group('QueryBuilderBase default column resolution & write guard', () {
    test('resolves standard columns without explicit name', () {
      expect(
        _User().query().where(const CreatedAtColumn(null).isNotNull()).toSql(),
        contains('"users"."created_at" IS NOT NULL'),
      );
      expect(
        _PlainUser()
            .query()
            .where(const CreatedAtColumn(null).isNotNull())
            .toSql(),
        contains('"users"."created_at" IS NOT NULL'),
      );
      expect(
        _User().query().where(const UpdatedAtColumn(null).isNotNull()).toSql(),
        contains('"users"."updated_at" IS NOT NULL'),
      );
      expect(
        _PlainUser()
            .query()
            .where(const UpdatedAtColumn(null).isNotNull())
            .toSql(),
        contains('"users"."updated_at" IS NOT NULL'),
      );
      expect(
        _User().query().where(const DeletedAtColumn(null).isNull()).toSql(),
        contains('"users"."deleted_at" IS NULL'),
      );
    });

    test('rejects WhereCondition passed to insert/update', () async {
      await expectLater(
        () => _User().query().insert({const IntColumn('age').equals(1): 1}),
        throwsArgumentError,
      );
    });
  });

  group('DumpsRawSql', () {
    test('preserves ? when bindings run out', () {
      expect(
        _User()
            .query()
            .whereRaw('name = ? AND age = ?', bindings: ['a'])
            .toRawSql(),
        contains("name = 'a' AND age = ?"),
      );
    });

    test('printRawSql, printQueryAndBindings, and printAndDieRawSql work', () {
      final printed = <String>[];
      runZoned(
        () {
          final q = _User().query().where('id', 1);
          expect(q.printRawSql(), same(q));
          expect(q.printQueryAndBindings(), same(q));
          expect(() => q.printAndDieRawSql(), throwsException);
        },
        zoneSpecification: ZoneSpecification(
          print: (self, parent, zone, line) => printed.add(line),
        ),
      );

      expect(printed.any((l) => l.contains('[RAW SQL]')), isTrue);
      expect(printed.any((l) => l.contains('[QUERY]')), isTrue);
      expect(printed.any((l) => l.contains('[BINDINGS]')), isTrue);
    });
  });

  group('StreamsResults watch errors', () {
    test('forwards initial and subsequent query errors', () async {
      final failingDb = _FailingDb();
      DatabaseManager().setDatabase(failingDb);

      final errors = <Object>[];
      final done = Completer<void>();
      final sub = _User().query().watch().listen(
        (_) {},
        onError: (Object e) {
          errors.add(e);
          if (errors.length == 2 && !done.isCompleted) done.complete();
        },
      );

      await Future<void>.delayed(const Duration(milliseconds: 10));
      await DatabaseManager().execute('users', 'UPDATE "users" SET a = 1');
      await done.future.timeout(const Duration(seconds: 2));
      await sub.cancel();

      expect(errors, hasLength(2));
      expect(errors.first, isA<QueryException>());
    });
  });
}
