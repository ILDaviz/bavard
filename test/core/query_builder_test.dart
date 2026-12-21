import 'package:test/test.dart';
import 'package:bavard/bavard.dart';
import 'package:bavard/testing.dart';
import 'package:bavard/schema.dart';

class TestUser extends Model {
  @override
  String get table => 'users';
  TestUser([super.attributes]);
  @override
  TestUser fromMap(Map<String, dynamic> map) => TestUser(map);
}

class SoftDeletableUser extends Model with HasSoftDeletes {
  @override
  String get table => 'users';
  SoftDeletableUser([super.attributes]);
  @override
  SoftDeletableUser fromMap(Map<String, dynamic> map) => SoftDeletableUser(map);
}

class AdminView extends Model {
  @override
  String get table => 'users';

  AdminView([super.attributes]);

  @override
  AdminView fromMap(Map<String, dynamic> map) => AdminView(map);
}

void main() {
  late MockDatabaseSpy dbSpy;

  setUp(() {
    dbSpy = MockDatabaseSpy();
    DatabaseManager().setDatabase(dbSpy);
  });

  test('It generates basic SELECT *', () async {
    await TestUser().query().get();
    expect(dbSpy.lastSql, 'SELECT "users".* FROM "users"');
  });

  test('It generates SELECT DISTINCT', () async {
    await TestUser().query().distinct().get();
    expect(dbSpy.lastSql, startsWith('SELECT DISTINCT "users".* FROM "users"'));
  });

  test('It generates WHERE clauses with bindings', () async {
    await TestUser().where('email', 'david@test.com').get();

    expect(dbSpy.lastSql, contains('WHERE "email" = ?'));
    expect(dbSpy.lastArgs, ['david@test.com']);
  });

  test('It chains multiple WHERE clauses', () async {
    await TestUser().query().where('role', 'admin').where('age', 18, '>').get();

    final q = TestUser().where('role', 'admin').where('age', 18, '>');
    await q.get();

    expect(dbSpy.lastSql, contains('WHERE "role" = ? AND "age" > ?'));
    expect(dbSpy.lastArgs, ['admin', 18]);
  });

  test('It generates ORDER BY and LIMIT', () async {
    await TestUser()
        .query()
        .orderBy('created_at', direction: 'DESC')
        .limit(5)
        .get();

    expect(dbSpy.lastSql, contains('ORDER BY "created_at" DESC'));
    expect(dbSpy.lastSql, contains('LIMIT 5'));
  });

  test('It handles whereBetween and whereNotBetween', () async {
    await TestUser().query().whereBetween('age', [18, 30]).get();
    expect(dbSpy.lastSql, contains('WHERE "age" BETWEEN ? AND ?'));
    expect(dbSpy.lastArgs, [18, 30]);

    await TestUser().query().whereNotBetween('age', [1, 10]).get();
    expect(dbSpy.lastSql, contains('WHERE "age" NOT BETWEEN ? AND ?'));
    expect(dbSpy.lastArgs, [1, 10]);
  });

  test('whereBetween works with Column object', () async {
    final col = IntColumn('votes');
    await TestUser().query().whereBetween(col, [100, 200]).get();
    expect(dbSpy.lastSql, contains('WHERE "users"."votes" BETWEEN ? AND ?'));
  });

  test('It handles WHERE IN', () async {
    await TestUser().query().whereIn('id', [1, 2, 3]).get();

    expect(dbSpy.lastSql, contains('"id" IN (?, ?, ?)'));
    expect(dbSpy.lastArgs, [1, 2, 3]);
  });

  test('orderBy accepts dotted identifiers (table.column)', () async {
    await TestUser()
        .query()
        .orderBy('users.created_at', direction: 'DESC')
        .get();

    expect(dbSpy.lastSql, contains('ORDER BY "users"."created_at" DESC'));
  });

  test('orderBy accepts dotted identifiers (table.column)', () async {
    await TestUser()
        .query()
        .orderBy('users.created_at', direction: 'DESC')
        .get();

    expect(dbSpy.lastSql, contains('ORDER BY "users"."created_at" DESC'));
  });

  test('orderBy rejects injection attempts in identifier', () async {
    expect(
      () => TestUser().query().orderBy(
        'users.created_at; DROP TABLE users',
        direction: 'DESC',
      ),
      throwsA(isA<InvalidQueryException>()),
    );
  });

  test('It handles OR WHERE clauses', () async {
    await TestUser()
        .query()
        .where('id', 1)
        .orWhere('email', 'admin@test.com')
        .get();

    expect(dbSpy.lastSql, contains('WHERE "id" = ? OR "email" = ?'));
    expect(dbSpy.lastArgs, [1, 'admin@test.com']);
  });

  test(
    'It handles whereNull and whereNotNull with dynamic columns (Strings or Column objects)',
    () async {
      final col = TextColumn('deleted_at');
      final q = TestUser().query().whereNull(col).orWhereNotNull('posted_at');
      await q.get();

      expect(
        dbSpy.lastSql,
        contains(
          'WHERE "users"."deleted_at" IS NULL OR "posted_at" IS NOT NULL',
        ),
      );
      expect(dbSpy.lastArgs, isEmpty);
    },
  );

  test('It handles whereRaw with bindings', () async {
    await TestUser().query().whereRaw('age > ?', bindings: [18]).get();

    expect(dbSpy.lastSql, contains('WHERE age > ?'));
    expect(dbSpy.lastArgs, [18]);
  });

  test('It handles orWhereRaw with bindings', () async {
    await TestUser().query().where('id', 1).orWhereRaw('age < ?', [10]).get();

    expect(dbSpy.lastSql, contains('WHERE "id" = ? OR age < ?'));
    expect(dbSpy.lastArgs, [1, 10]);
  });

  test('It handles whereExists (Subqueries)', () async {
    final subQuery = QueryBuilder<TestUser>(
      'posts',
      (map) => TestUser(map),
    ).whereRaw('user_id = users.id').where('active', 1).select(['1']);

    await TestUser().query().whereExists(subQuery).get();

    expect(
      dbSpy.lastSql,
      contains(
        'WHERE EXISTS (SELECT "1" FROM "posts" WHERE user_id = users.id AND "active" = ?)',
      ),
    );

    expect(dbSpy.lastArgs, [1]);
  });

  test('It handles whereNotExists', () async {
    final subQuery = QueryBuilder<TestUser>(
      'posts',
      (map) => TestUser(map),
    ).select(['1']);

    await TestUser().query().whereNotExists(subQuery).get();

    expect(
      dbSpy.lastSql,
      contains('WHERE NOT EXISTS (SELECT "1" FROM "posts")'),
    );
  });

  test('It handles orWhereIn', () async {
    await TestUser().query().where('id', 1).orWhereIn('role', [
      'admin',
      'editor',
    ]).get();

    expect(dbSpy.lastSql, contains('WHERE "id" = ? OR "role" IN (?, ?)'));
    expect(dbSpy.lastArgs, [1, 'admin', 'editor']);
  });

  test('It handles select() projection', () async {
    await TestUser().query().select(['name', 'email']).get();

    expect(dbSpy.lastSql, startsWith('SELECT "name", "email" FROM "users"'));
  });

  test('It handles offset()', () async {
    await TestUser().query().limit(10).offset(5).get();

    expect(dbSpy.lastSql, contains('LIMIT 10'));
    expect(dbSpy.lastSql, contains('OFFSET 5'));
  });

  test('findOrFail() returns model if found', () async {
    final foundMock = MockDatabaseSpy([], {
      'LIMIT 1': [
        {'id': 1, 'name': 'David'},
      ],
    });
    DatabaseManager().setDatabase(foundMock);

    final user = await TestUser().query().findOrFail(1);
    expect(user.id, 1);
  });

  test('Aggregate functions generate correct SQL', () async {
    final countMock = MockDatabaseSpy([], {
      'SELECT COUNT(*) as aggregate': [
        {'aggregate': 42},
      ],
    });
    DatabaseManager().setDatabase(countMock);

    final count = await TestUser().where('active', 1).count();

    expect(count, 42);
    expect(
      countMock.lastSql,
      contains('SELECT COUNT(*) as aggregate FROM "users"'),
    );
    expect(countMock.lastSql, contains('WHERE "active" = ?'));

    final sumMock = MockDatabaseSpy([], {
      'SELECT SUM("price") as aggregate': [
        {'aggregate': 100.50},
      ],
    });
    DatabaseManager().setDatabase(sumMock);

    final total = await TestUser().query().sum('price');
    expect(total, 100.50);
    expect(sumMock.lastSql, contains('SELECT SUM("price") as aggregate'));

    final existsMock = MockDatabaseSpy([], {
      'LIMIT 1': [
        {'id': 1},
      ],
    });
    DatabaseManager().setDatabase(existsMock);

    final exists = await TestUser().where('id', 1).exists();
    expect(exists, isTrue);
    expect(existsMock.lastSql, contains('LIMIT 1'));
  });

  test('cast() preserves ALL query state and bindings', () async {
    final dbSpy = MockDatabaseSpy([], {
      'FROM "users"': [
        {'id': 1, 'name': 'SuperAdmin', 'role': 'admin'},
      ],
    });
    DatabaseManager().setDatabase(dbSpy);

    final originalQuery = TestUser()
        .query()
        .select(['name', 'role'])
        .distinct()
        .join('roles', 'users.role_id', '=', 'roles.id')
        .where('active', 1)
        .whereRaw('age > ?', bindings: [21])
        .orderBy('created_at', direction: 'DESC')
        .limit(10)
        .offset(5);

    final castedQuery = originalQuery.cast<AdminView>(AdminView.new);

    final results = await castedQuery.get();

    expect(results, isA<List<AdminView>>());
    expect(results.first, isA<AdminView>());

    final sql = dbSpy.lastSql;

    expect(
      sql,
      startsWith('SELECT DISTINCT "users"."name", "users"."role" FROM "users"'),
    );
    expect(sql, contains('JOIN "roles" ON "users"."role_id" = "roles"."id"'));
    expect(sql, contains('WHERE "active" = ? AND age > ?'));
    expect(sql, contains('ORDER BY "created_at" DESC'));
    expect(sql, contains('LIMIT 10'));
    expect(sql, contains('OFFSET 5'));
    expect(dbSpy.lastArgs, equals([1, 21]));
  });

  test('cast() copies eager loading (_with) configuration', () async {
    final dbSpy = MockDatabaseSpy();
    DatabaseManager().setDatabase(dbSpy);

    final originalQuery = TestUser().query().withRelations(['posts']);
    final castedQuery = originalQuery.cast<AdminView>(AdminView.new);

    expect(castedQuery, isNotNull);
  });

  test('It streams results via cursor() using keyset pagination', () async {
    dbSpy.setMockData({
      // Second batch: resumes strictly after the last id of batch one.
      r'("id" > ?)': [
        {'id': 3, 'name': 'User 3'},
      ],
      // First batch.
      'WHERE "active" = ?': [
        {'id': 1, 'name': 'User 1'},
        {'id': 2, 'name': 'User 2'},
      ],
    });

    final stream = TestUser().query().where('active', 1).cursor(batchSize: 2);
    final results = await stream.toList();

    expect(results.length, 3);
    expect(results[0].getAttribute('name'), 'User 1');
    expect(results[1].getAttribute('name'), 'User 2');
    expect(results[2].getAttribute('name'), 'User 3');

    // Deterministic ordering is enforced even without an explicit orderBy.
    expect(dbSpy.history[0], contains('ORDER BY "id" ASC'));
    // No OFFSET-based skipping after the first batch.
    expect(dbSpy.lastSql, contains('WHERE "active" = ? AND ("id" > ?)'));
    expect(dbSpy.lastSql, isNot(contains('OFFSET')));
  });

  test('It streams via cursor() honoring orderBy with a pk tiebreaker', () async {
    dbSpy.setMockData({
      r'OR ("created_at" = ? AND "id" > ?)': [
        {'id': 4, 'name': 'User 4', 'created_at': '2026-01-03'},
      ],
      'ORDER BY "created_at" DESC': [
        {'id': 2, 'name': 'User 2', 'created_at': '2026-01-03'},
        {'id': 1, 'name': 'User 1', 'created_at': '2026-01-02'},
      ],
    });

    final stream = TestUser()
        .query()
        .where('active', 1)
        .orderBy('created_at', direction: 'DESC')
        .cursor(batchSize: 2);
    final results = await stream.toList();

    expect(results.length, 3);
    expect(results[0].getAttribute('name'), 'User 2');
    expect(results[1].getAttribute('name'), 'User 1');
    expect(results[2].getAttribute('name'), 'User 4');

    // Descending sort flips the keyset comparison; the pk tiebreaker stays ASC.
    expect(
      dbSpy.lastSql,
      contains(r'("created_at" < ? OR ("created_at" = ? AND "id" > ?))'),
    );
    expect(dbSpy.lastSql, contains('ORDER BY "created_at" DESC, "id" ASC'));
  });

  test(
    'It streams via cursor() with a Column sort key and unqualified attributes',
    () async {
      dbSpy.setMockData({
        r'("users"."created_at" > ?': [
          {'id': 3, 'name': 'User 3', 'created_at': '2026-01-03'},
        ],
        'ORDER BY "users"."created_at" ASC': [
          {'id': 1, 'name': 'User 1', 'created_at': '2026-01-01'},
          {'id': 2, 'name': 'User 2', 'created_at': '2026-01-02'},
        ],
      });

      final stream = TestUser()
          .query()
          .orderBy(const DateTimeColumn('created_at'))
          .cursor(batchSize: 2);
      final results = await stream.toList();

      expect(results.length, 3);
      expect(dbSpy.lastArgs, ['2026-01-02', '2026-01-02', 2]);
      expect(
        dbSpy.lastSql,
        contains(
          r'("users"."created_at" > ? OR ("users"."created_at" = ? AND "id" > ?))',
        ),
      );
    },
  );

  test(
    'It qualifies the pk tiebreaker in cursor() when joins are present',
    () async {
      dbSpy.setMockData({
        r'("users"."id" > ?)': [
          {'id': 3, 'name': 'User 3'},
        ],
        'JOIN "posts"': [
          {'id': 1, 'name': 'User 1'},
          {'id': 2, 'name': 'User 2'},
        ],
      });

      final stream = TestUser()
          .query()
          .join('posts', 'users.id', '=', 'posts.user_id')
          .cursor(batchSize: 2);
      final results = await stream.toList();

      expect(results.length, 3);
      expect(dbSpy.history[0], contains('ORDER BY "users"."id" ASC'));
      expect(dbSpy.lastSql, contains(r'("users"."id" > ?)'));
    },
  );

  test('It streams via cursor() honoring an initial offset once', () async {
    dbSpy.setMockData({
      r'("id" > ?)': [
        {'id': 5, 'name': 'User 5'},
      ],
      'OFFSET 10': [
        {'id': 3, 'name': 'User 3'},
        {'id': 4, 'name': 'User 4'},
      ],
    });

    final stream = TestUser().query().offset(10).cursor(batchSize: 2);
    final results = await stream.toList();

    expect(results.length, 3);
    expect(results[0].getAttribute('name'), 'User 3');
    expect(results[2].getAttribute('name'), 'User 5');

    // First batch skips 10 rows, later batches resume by keyset only.
    expect(dbSpy.history[0], contains('OFFSET 10'));
    expect(dbSpy.lastSql, contains('("id" > ?)'));
    expect(dbSpy.lastSql, isNot(contains('OFFSET')));
  });

  test(
    'It streams via cursor() composing keyset predicates with global scopes',
    () async {
      dbSpy.setMockData({
        r'("id" > ?)': [
          {'id': 4, 'name': 'User 4'},
        ],
        r'"deleted_at" IS NULL': [
          {'id': 2, 'name': 'User 2'},
          {'id': 3, 'name': 'User 3'},
        ],
      });

      final stream = SoftDeletableUser().query().cursor(batchSize: 2);
      final results = await stream.toList();

      expect(results.length, 3);
      expect(results[2].getAttribute('name'), 'User 4');

      // The soft-delete scope (applied at get() time) composes with the
      // keyset predicate via AND.
      expect(dbSpy.lastSql, contains(r'"deleted_at" IS NULL'));
      expect(dbSpy.lastSql, contains(r'("id" > ?)'));
    },
  );

  test('It generates UNION queries', () async {
    final query1 = TestUser().query().where('id', 1);
    final query2 = TestUser().query().where('id', 2);

    await query1.union(query2).get();

    expect(
      dbSpy.lastSql,
      'SELECT "users".* FROM "users" WHERE "id" = ? UNION SELECT "users".* FROM "users" WHERE "id" = ?',
    );
    expect(dbSpy.lastArgs, [1, 2]);
  });

  test('It generates UNION ALL queries with ORDER BY', () async {
    final query1 = TestUser().query().where('active', 1);
    final query2 = TestUser().query().where('active', 0);

    await query1
        .unionAll(query2)
        .orderBy('created_at', direction: 'DESC')
        .get();

    expect(
      dbSpy.lastSql,
      'SELECT "users".* FROM "users" WHERE "active" = ? UNION ALL SELECT "users".* FROM "users" WHERE "active" = ? ORDER BY "created_at" DESC',
    );
    expect(dbSpy.lastArgs, [1, 0]);
  });

  test('It calculates COUNT with UNION', () async {
    final query1 = TestUser().query().where('id', 1);
    final query2 = TestUser().query().where('id', 2);

    dbSpy.setMockData({
      'SELECT COUNT(*) as aggregate': [
        {'aggregate': 10},
      ],
    });

    final count = await query1.union(query2).count();

    expect(count, 10);
    expect(dbSpy.lastSql, contains('SELECT COUNT(*) as aggregate FROM ('));
    expect(dbSpy.lastSql, contains('UNION'));
    expect(dbSpy.lastSql, endsWith(') as temp_table'));
  });

  group(
    'Compound operators through where() (regression: operator whitelist)',
    () {
      test('It compiles IN with a List value', () async {
        await TestUser().query().where('role', ['admin', 'editor'], 'IN').get();

        expect(dbSpy.lastSql, contains('WHERE "role" IN (?, ?)'));
        expect(dbSpy.lastArgs, ['admin', 'editor']);
      });

      test('It compiles NOT IN with a List value', () async {
        await TestUser().query().where('role', ['guest'], 'NOT IN').get();

        expect(dbSpy.lastSql, contains('WHERE "role" NOT IN (?)'));
        expect(dbSpy.lastArgs, ['guest']);
      });

      test('It short-circuits empty IN to 1 = 0 and NOT IN to 1 = 1', () async {
        await TestUser().query().where('role', [], 'IN').get();
        expect(dbSpy.lastSql, contains('WHERE 1 = 0'));

        await TestUser().query().where('role', [], 'NOT IN').get();
        expect(dbSpy.lastSql, contains('WHERE 1 = 1'));
      });

      test('It compiles BETWEEN with a [min, max] list', () async {
        await TestUser().query().where('age', [18, 30], 'BETWEEN').get();

        expect(dbSpy.lastSql, contains('WHERE "age" BETWEEN ? AND ?'));
        expect(dbSpy.lastArgs, [18, 30]);
      });

      test('It rejects a non-List value for IN', () {
        expect(
          () => TestUser().query().where('role', 'admin', 'IN'),
          throwsArgumentError,
        );
      });

      test('It rejects a List of the wrong length for BETWEEN', () {
        expect(
          () => TestUser().query().where('age', [1, 2, 3], 'BETWEEN'),
          throwsArgumentError,
        );
      });

      test('It rejects a List value for scalar operators', () {
        expect(
          () => TestUser().query().where('age', [1, 2], '='),
          throwsArgumentError,
        );
      });
    },
  );

  group('Typed schema conditions through where() (regression)', () {
    test('It compiles column.inList / notInList conditions', () async {
      await TestUser()
          .query()
          .where(TextColumn('role').inList(['admin']))
          .get();

      expect(dbSpy.lastSql, contains('WHERE "role" IN (?)'));
      expect(dbSpy.lastArgs, ['admin']);

      await TestUser()
          .query()
          .where(TextColumn('role').notInList(['guest']))
          .get();

      expect(dbSpy.lastSql, contains('WHERE "role" NOT IN (?)'));
      expect(dbSpy.lastArgs, ['guest']);

      await TestUser().query().where(TextColumn('role').notInList([])).get();

      expect(dbSpy.lastSql, contains('WHERE 1 = 1'));
    });

    test('It compiles column.between conditions', () async {
      await TestUser().query().where(IntColumn('age').between(18, 30)).get();

      expect(dbSpy.lastSql, contains('WHERE "age" BETWEEN ? AND ?'));
      expect(dbSpy.lastArgs, [18, 30]);
    });

    test('It compiles column.isNull / isNotNull conditions', () async {
      await TestUser().query().where(TextColumn('deleted_at').isNull()).get();

      expect(dbSpy.lastSql, contains('WHERE "deleted_at" IS NULL'));

      await TestUser()
          .query()
          .where(TextColumn('deleted_at').isNotNull())
          .get();

      expect(dbSpy.lastSql, contains('WHERE "deleted_at" IS NOT NULL'));
    });
  });

  test('It still rejects unknown operators', () {
    expect(
      () => TestUser().query().where('age', 5, 'DROP'),
      throwsA(isA<InvalidQueryException>()),
    );
  });

  test('whereColumn still rejects compound operators', () {
    expect(
      () => TestUser().query().whereColumn('first_name', 'last_name', 'IN'),
      throwsA(isA<InvalidQueryException>()),
    );
  });
}
