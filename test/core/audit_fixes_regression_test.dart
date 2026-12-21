import 'dart:async';
import 'dart:typed_data';

import 'package:bavard/bavard.dart';
import 'package:bavard/schema.dart';
import 'package:bavard/testing.dart';
import 'package:test/test.dart';

class _CustomPkModel extends Model {
  @override
  String get table => 'accounts';

  @override
  String get primaryKey => 'account_uuid';

  _CustomPkModel([super.attributes]);

  @override
  _CustomPkModel fromMap(Map<String, dynamic> map) => _CustomPkModel(map);
}

class _SoftModel extends Model with HasSoftDeletes {
  @override
  String get table => 'docs';

  @override
  Map<String, dynamic> get casts => {'deleted_at': 'datetime'};

  _SoftModel([super.attributes]);

  @override
  _SoftModel fromMap(Map<String, dynamic> map) => _SoftModel(map);
}

class _JsonModel extends Model {
  static const schema = (
    id: IdColumn(),
    meta: JsonColumn('meta'),
    tags: ArrayColumn('tags'),
    active: BoolColumn('active'),
  );

  @override
  String get table => 'items';

  @override
  Map<String, dynamic> get casts => {'meta': 'json', 'tags': 'array'};

  _JsonModel([super.attributes]);

  @override
  _JsonModel fromMap(Map<String, dynamic> map) => _JsonModel(map);
}

class _StrictCast implements AttributeCast<String, String> {
  @override
  String get(String rawValue, Map<String, dynamic> attributes) =>
      rawValue.toUpperCase();

  @override
  String set(String value, Map<String, dynamic> attributes) =>
      value.toLowerCase();
}

class _StrictCastModel extends Model {
  @override
  String get table => 'stricts';

  @override
  Map<String, dynamic> get casts => {'code': _StrictCast()};

  _StrictCastModel([super.attributes]);

  @override
  _StrictCastModel fromMap(Map<String, dynamic> map) => _StrictCastModel(map);
}

class _Role extends Model {
  @override
  String get table => 'roles';

  _Role([super.attributes]);

  @override
  _Role fromMap(Map<String, dynamic> map) => _Role(map);
}

class _RolePivot extends Pivot {
  _RolePivot(super.attributes);
}

class _UserWithRoles extends Model {
  @override
  String get table => 'users';

  _UserWithRoles([super.attributes]);

  @override
  _UserWithRoles fromMap(Map<String, dynamic> map) => _UserWithRoles(map);

  BelongsToMany<_Role> roles() =>
      belongsToMany(
            _Role.new,
            'role_user',
            foreignPivotKey: 'user_id',
            relatedPivotKey: 'role_id',
          )
          .using(_RolePivot.new, const [TextColumn('assigned_by')])
          .wherePivot('active', 1);

  @override
  Relation? getRelation(String name) {
    if (name == 'roles') return roles();
    return super.getRelation(name);
  }
}

class _PostCustomPk extends Model {
  @override
  String get table => 'posts';

  @override
  String get primaryKey => 'post_id';

  _PostCustomPk([super.attributes]);

  @override
  _PostCustomPk fromMap(Map<String, dynamic> map) => _PostCustomPk(map);
}

class _Comment extends Model {
  @override
  String get table => 'comments';

  _Comment([super.attributes]);

  @override
  _Comment fromMap(Map<String, dynamic> map) => _Comment(map);
}

class _AuthorWithPolyThrough extends Model {
  @override
  String get table => 'authors';

  _AuthorWithPolyThrough([super.attributes]);

  @override
  _AuthorWithPolyThrough fromMap(Map<String, dynamic> map) =>
      _AuthorWithPolyThrough(map);

  HasManyThrough<_Comment, _PostCustomPk> postComments() =>
      hasManyThroughPolymorphic(
        _Comment.new,
        _PostCustomPk.new,
        name: 'commentable',
        type: 'posts',
      );

  @override
  Relation? getRelation(String name) {
    if (name == 'postComments') return postComments();
    return super.getRelation(name);
  }
}

class _TagCustomPk extends Model {
  @override
  String get table => 'tags';

  @override
  String get primaryKey => 'tag_uuid';

  _TagCustomPk([super.attributes]);

  @override
  _TagCustomPk fromMap(Map<String, dynamic> map) => _TagCustomPk(map);
}

class _TaggedPost extends Model {
  @override
  String get table => 'posts';

  _TaggedPost([super.attributes]);

  @override
  _TaggedPost fromMap(Map<String, dynamic> map) => _TaggedPost(map);

  MorphToMany<_TagCustomPk> tags() => morphToMany(_TagCustomPk.new, 'taggable');

  @override
  Relation? getRelation(String name) {
    if (name == 'tags') return tags();
    return super.getRelation(name);
  }
}

class _DummyMigration extends Migration {
  @override
  Future<void> up(Schema schema) async {
    await schema.create('t', (bp) => bp.id());
  }

  @override
  Future<void> down(Schema schema) async {
    await schema.dropIfExists('t');
  }
}

class _ThrowingDb extends MockDatabaseSpy {
  @override
  Future<List<Map<String, dynamic>>> getAll(
    String sql, [
    List<dynamic>? arguments,
  ]) async {
    throw StateError('boom');
  }
}

void main() {
  group('Audit critical & medium regression tests', () {
    test(
      'C1: BelongsToMany.match does not double-wrap pivot columns and runs inside active transaction',
      () async {
        final db = MockDatabaseSpy([], {
          'FROM "users"': [
            {'id': 1, 'name': 'Ada'},
          ],
          'FROM "role_user"': [
            {'user_id': 1, 'role_id': 10, 'assigned_by': 'root'},
          ],
          'FROM "roles"': [
            {'id': 10, 'name': 'Admin'},
          ],
        });
        DatabaseManager().setDatabase(db);

        await DatabaseManager().transaction((txn) async {
          final users = await _UserWithRoles().query().withRelations([
            'roles',
          ]).get();
          expect(users.first.getRelationList<_Role>('roles'), hasLength(1));
        });

        final pivotQuery = db.history.firstWhere(
          (s) => s.contains('FROM "role_user"'),
        );
        expect(pivotQuery, isNot(contains('""')));
        expect(pivotQuery, contains('"user_id"'));
        expect(pivotQuery, contains('"role_id"'));
        expect(pivotQuery, contains('"assigned_by"'));
        expect(pivotQuery, contains('"role_user"."active" = ?'));
        expect(
          db.transactionHistory.any((s) => s.contains('FROM "role_user"')),
          isTrue,
        );
      },
    );

    test('C2: PostgresGrammar formats literal DEFAULT values in DDL', () {
      final pg = PostgresGrammar();
      final bp = Blueprint('users');
      bp.string('name').defaultTo("O'Brien");
      bp.boolean('active').defaultTo(true);
      bp.boolean('archived').defaultTo(false);
      bp.integer('retries').defaultTo(3);

      final createSql = pg.compileCreateTable(bp);
      expect(createSql, isNot(contains('DEFAULT ?')));
      expect(createSql, contains("DEFAULT 'O''Brien'"));
      expect(createSql, contains('DEFAULT TRUE'));
      expect(createSql, contains('DEFAULT FALSE'));
      expect(createSql, contains('DEFAULT 3'));

      final alterBp = Blueprint('users');
      alterBp.string('name').defaultTo('anon').change();
      final changes = pg.compileChange(alterBp);
      expect(changes.any((s) => s.contains("SET DEFAULT 'anon'")), isTrue);
      expect(changes.any((s) => s.contains('DEFAULT ?')), isFalse);
    });

    test(
      'C3: HasSoftDeletes.restore() bypasses soft_delete scope and deletedAt parses ISO String',
      () async {
        final db = MockDatabaseSpy([], {
          'FROM "docs"': [
            {'id': 5, 'deleted_at': null},
          ],
        });
        DatabaseManager().setDatabase(db);

        final doc = _SoftModel({
          'id': 5,
          'deleted_at': '2026-01-02T03:04:05.000Z',
        });
        doc.exists = true;
        doc.syncOriginal();

        expect(doc.deletedAt, isA<DateTime>());
        expect(doc.deletedAt!.year, 2026);

        // Also works when model does not explicitly declare casts for deleted_at
        final untyped = _CustomPkModel({'created_at': '2026-03-04T05:06:07Z'});
        expect(untyped.getAttribute<DateTime>('created_at')?.month, 3);

        await doc.restore();

        final updateSql = db.history.firstWhere(
          (s) => s.startsWith('UPDATE "docs"'),
        );
        expect(updateSql, isNot(contains('deleted_at" IS NULL')));
        expect(updateSql, contains('WHERE "id" = ?'));
        expect(doc.deletedAt, isNull);
      },
    );

    test(
      'C4: find() and save()/refresh() use Model.primaryKey instead of hardcoded id',
      () async {
        final db = MockDatabaseSpy([], {
          'FROM "accounts"': [
            {'account_uuid': 'acc-42', 'name': 'Ada'},
          ],
        });
        DatabaseManager().setDatabase(db);

        final found = await _CustomPkModel().query().find('acc-42');
        expect(found, isNotNull);
        expect(db.lastSql, contains('WHERE "account_uuid" = ?'));
        expect(db.lastSql, isNot(contains('WHERE "id" = ?')));

        final model = _CustomPkModel({'account_uuid': 'acc-42', 'name': 'Ada'});
        await model.save();
        expect(
          db.history.any((s) => s.contains('WHERE "account_uuid" = ? LIMIT 1')),
          isTrue,
        );
      },
    );

    test(
      'C5 & M2: Security validation blocks HAVING paren bypass, invalid boolean, invalid select/aggregates',
      () {
        DatabaseManager().setDatabase(MockDatabaseSpy());

        expect(
          () => _JsonModel().query().having('1=1) OR (1=1', 1),
          throwsA(isA<InvalidQueryException>()),
        );
        expect(
          () => _JsonModel().query().havingNull('bad(col) OR 1=1'),
          throwsA(isA<InvalidQueryException>()),
        );
        expect(
          () => _JsonModel().query().where('id', 1, '=', 'OR 1=1 --'),
          throwsA(isA<InvalidQueryException>()),
        );
        expect(
          () => _JsonModel().query().having('COUNT(*)', 1, boolean: 'BAD'),
          throwsA(isA<InvalidQueryException>()),
        );
        expect(
          () => _JsonModel().query().select(['id; DROP TABLE items--']),
          throwsA(isA<InvalidQueryException>()),
        );
        expect(
          () => _JsonModel().query().sum('price; DROP TABLE items--'),
          throwsA(isA<InvalidQueryException>()),
        );
        expect(
          () => _JsonModel().query().limit(-1),
          throwsA(isA<InvalidQueryException>()),
        );
        expect(
          () => _JsonModel().query().offset(-5),
          throwsA(isA<InvalidQueryException>()),
        );

        // Legitimate aggregate in select() compiles without quoting COUNT(*)
        final sql = _JsonModel().query().select([
          'id',
          'COUNT(*) as total',
        ]).toSql();
        expect(sql, contains('COUNT(*) AS "total"'));
      },
    );

    test(
      'C6: JsonPathColumn works inside QueryBuilder.where() and validates rootColumn',
      () async {
        final db = MockDatabaseSpy();
        DatabaseManager().setDatabase(db);

        await _JsonModel()
            .query()
            .where(_JsonModel.schema.meta.key<String>('role').equals('admin'))
            .where(_JsonModel.schema.tags.index<String>(0).equals('featured'))
            .get();

        expect(
          db.lastSql,
          contains('json_extract("items"."meta", \'\$.role\') = ?'),
        );
        expect(
          db.lastSql,
          contains('json_extract("items"."tags", \'\$[0]\') = ?'),
        );
        expect(db.lastArgs, ['admin', 'featured']);

        expect(
          () => _JsonModel().query().where(
            JsonPathColumn<String>(
              'meta); DROP TABLE items--',
              'a',
            ).equals('x'),
          ),
          throwsA(isA<InvalidQueryException>()),
        );
      },
    );

    test(
      'C7 & M1: count() with groupBy applies global scopes; cast() does not duplicate scopes or alias selectColumns',
      () async {
        final db = MockDatabaseSpy([], {
          'SELECT COUNT(*) as aggregate': [
            {'aggregate': 3},
          ],
        });
        DatabaseManager().setDatabase(db);

        final count = await _SoftModel().query().groupBy(['id']).count();
        expect(count, 3);
        expect(db.lastSql, contains('"docs"."deleted_at" IS NULL'));

        final base = _SoftModel().query().select(['id']);
        final sqlBefore = base.toSql();
        expect(RegExp(r'deleted_at" IS NULL').allMatches(sqlBefore).length, 1);

        final cloned = base.cast<_SoftModel>(_SoftModel.new);
        cloned.selectRaw('COUNT(*) as c');
        final sqlAfter = cloned.toSql();
        expect(RegExp(r'deleted_at" IS NULL').allMatches(sqlAfter).length, 1);
        expect(base.columns, ['id']);
      },
    );

    test(
      'C8: Zone-scoped transactions isolate concurrent futures and defer notifications until outer commit',
      () async {
        final db = MockDatabaseSpy();
        DatabaseManager().setDatabase(db);

        final events = <String>[];
        final sub = DatabaseManager().tableChanges.listen(events.add);

        final startedTx = Completer<void>();
        final allowTxFinish = Completer<void>();

        final txFuture = DatabaseManager().transaction((txn) async {
          await DatabaseManager().execute('users', 'UPDATE users SET a = 1');
          startedTx.complete();
          await allowTxFinish.future;
        });

        await startedTx.future;

        // Concurrent operation outside the transaction zone must NOT see inTransaction
        expect(DatabaseManager().inTransaction, isFalse);
        expect(events, isEmpty);

        allowTxFinish.complete();
        await txFuture;
        await Future<void>.delayed(Duration.zero);

        expect(events, ['users']);

        // Nested transaction whose outer transaction rolls back emits nothing
        events.clear();
        try {
          await DatabaseManager().transaction((outer) async {
            await DatabaseManager().transaction((inner) async {
              await DatabaseManager().execute(
                'posts',
                'UPDATE posts SET x = 1',
              );
            });
            throw Exception('outer rollback');
          });
        } catch (_) {}

        await Future<void>.delayed(Duration.zero);
        expect(events, isEmpty);

        await sub.cancel();
      },
    );

    test(
      'M3, M4, M5, M6, M7: whereExists bindings, whereColumn Column resolution, multiple orderBy, cursor limit, printQueryAndBindings',
      () async {
        final db = MockDatabaseSpy();
        DatabaseManager().setDatabase(db);

        final sub = _JsonModel()
            .query()
            .where('id', 1)
            .groupBy(['id'])
            .having('COUNT(*)', 2, operator: '>');
        await _JsonModel().query().whereExists(sub).get();
        expect(db.lastArgs, [1, 2]);

        await _JsonModel()
            .query()
            .whereColumn(_JsonModel.schema.id, _JsonModel.schema.active)
            .orderBy('id', direction: 'DESC')
            .orderBy('active', direction: 'ASC')
            .get();
        expect(db.lastSql, contains('"items"."id" = "items"."active"'));
        expect(db.lastSql, contains('ORDER BY "id" DESC, "active" ASC'));

        // cursor() validates batchSize and respects limit()
        expect(
          () => _JsonModel().query().cursor(batchSize: 0).toList(),
          throwsArgumentError,
        );

        final cursorDb = MockDatabaseSpy([
          {'id': 1},
          {'id': 2},
          {'id': 3},
        ]);
        DatabaseManager().setDatabase(cursorDb);
        final streamed = await _JsonModel()
            .query()
            .limit(2)
            .cursor(batchSize: 5)
            .toList();
        expect(streamed, hasLength(3)); // mock returns 3, but SQL had LIMIT 2
        expect(cursorDb.lastSql, contains('LIMIT 2'));

        // insertAll accepts Column keys and rejects mismatched row keys
        DatabaseManager().setDatabase(db);
        await _JsonModel().query().insertAll([
          {_JsonModel.schema.active: true},
          {_JsonModel.schema.active: false},
        ]);
        expect(db.lastSql, contains('INSERT INTO "items" ("active") VALUES'));

        await expectLater(
          () => _JsonModel().query().insertAll([
            {'a': 1},
            {'b': 2},
          ]),
          throwsA(isA<InvalidQueryException>()),
        );
      },
    );

    test(
      'M8, M9, M10: HasManyThrough polymorphic eager loading & custom PK, MorphToMany custom PK & empty parentIds',
      () async {
        final db = MockDatabaseSpy([], {
          'FROM "authors"': [
            {'id': 1},
          ],
          'FROM "posts"': [
            {'post_id': 10, 'author_id': 1},
          ],
          'FROM "comments"': [
            {
              'id': 100,
              'commentable_id': 10,
              'commentable_type': 'posts',
              'body': 'hi',
            },
          ],
        });
        DatabaseManager().setDatabase(db);

        final authors = await _AuthorWithPolyThrough().query().withRelations([
          'postComments',
        ]).get();
        expect(
          authors.first.getRelationList<_Comment>('postComments'),
          hasLength(1),
        );

        final commentSql = db.history.firstWhere(
          (s) => s.contains('FROM "comments"'),
        );
        expect(commentSql, contains('"commentable_type" = ?'));

        final postSql = db.history.firstWhere(
          (s) => s.contains('FROM "posts"'),
        );
        expect(postSql, contains('"post_id"'));

        // MorphToMany uses related primaryKey in lazy loading and handles empty parentIds in match
        await _TaggedPost({'id': 7}).tags().get();
        expect(
          db.lastSql,
          contains('"tags"."tag_uuid" = "taggables"."tag_id"'),
        );

        final emptyPost = _TaggedPost({});
        await emptyPost.tags().match([emptyPost], 'tags');
        expect(emptyPost.relations['tags'], isEmpty);
      },
    );

    test(
      'M11: HasCasts dehydrate encodes JSON, deep equality fixes dirty checking, AttributeCast handles null',
      () {
        final model = _JsonModel({
          'meta': {'k': 'v'},
          'tags': ['a', 'b'],
          'blob': Uint8List.fromList([1, 2, 3]),
        });
        model.syncOriginal();

        expect(model.isDirty(), isFalse);
        expect(model.dehydrateAttributes()['meta'], '{"k":"v"}');
        expect(model.dehydrateAttributes()['tags'], '["a","b"]');

        model.attributes['meta'] = {'k': 'changed'};
        expect(model.isDirty('meta'), isTrue);

        // Non-nullable AttributeCast handles null safely
        final strict = _StrictCastModel({'code': null});
        expect(strict.getAttribute<String>('code'), isNull);
        strict.setAttribute('code', null);
        expect(strict.attributes['code'], isNull);

        // BoolColumn produces native bool, prepared per grammar
        final cond = _JsonModel.schema.active.isTrue();
        expect(SQLiteGrammar().prepareBindings([cond.value]), [1]);
        expect(PostgresGrammar().prepareBindings([cond.value]), [true]);
      },
    );

    test(
      'M12, M13: Schema.table unique/foreign/dropUnique, FK action validation, Migrator const list & logger',
      () async {
        final pgDb = MockDatabaseSpy([], {}, PostgresGrammar());
        await Schema(pgDb).table('users', (t) {
          t.unique('email');
          t.foreign('org_id').references('id').on('orgs').onDelete('cascade');
          t.dropUnique('users_old_unique');
          t.dropPrimary('users_pkey');
        });
        expect(
          pgDb.history.any(
            (s) => s.contains(
              'ALTER TABLE "users" ADD CONSTRAINT "users_email_unique" UNIQUE ("email")',
            ),
          ),
          isTrue,
        );
        expect(
          pgDb.history.any(
            (s) => s.contains(
              'ALTER TABLE "users" ADD CONSTRAINT "users_org_id_foreign" FOREIGN KEY ("org_id") REFERENCES "orgs" ("id") ON DELETE cascade',
            ),
          ),
          isTrue,
        );
        expect(
          pgDb.history.any(
            (s) => s.contains(
              'ALTER TABLE "users" DROP CONSTRAINT "users_old_unique"',
            ),
          ),
          isTrue,
        );
        expect(
          pgDb.history.any(
            (s) =>
                s.contains('ALTER TABLE "users" DROP CONSTRAINT "users_pkey"'),
          ),
          isTrue,
        );

        final sqDb = MockDatabaseSpy();
        await Schema(sqDb).table('users', (t) {
          t.unique('email');
        });
        expect(
          sqDb.history.any(
            (s) => s.contains(
              'CREATE UNIQUE INDEX "users_email_unique" ON "users" ("email")',
            ),
          ),
          isTrue,
        );

        // Invalid FK action rejected; fullText language escaped
        final badFk = Blueprint('users');
        badFk
            .foreign('org_id')
            .references('id')
            .on('orgs')
            .onDelete('DROP TABLE x');
        expect(
          () => PostgresGrammar().compileCreateTable(badFk),
          throwsA(isA<InvalidQueryException>()),
        );
        expect(
          () => SQLiteGrammar().compileCreateTable(badFk),
          throwsA(isA<InvalidQueryException>()),
        );

        final ftBp = Blueprint('articles');
        ftBp.fullText('body').language("o'brien");
        expect(
          PostgresGrammar().compileIndexes(ftBp).first,
          contains("to_tsvector('o''brien'"),
        );

        // Migrator works on const/unmodifiable list and routes logs to custom logger
        final logs = <String>[];
        final migDb = MockDatabaseSpy();
        final migrator = Migrator(
          migDb,
          MigrationRepository(migDb),
          logger: logs.add,
        );
        final unmodifiable = List<MigrationRegistryEntry>.unmodifiable([
          MigrationRegistryEntry(_DummyMigration(), '2026_01_01_create_t'),
        ]);
        await migrator.runUp(unmodifiable);
        expect(logs, isNotEmpty);
      },
    );

    test(
      'L1: QueryException preserves stackTrace, BavardException.toString, unguarded(), singularize -ves',
      () async {
        DatabaseManager().setDatabase(_ThrowingDb());
        try {
          await _JsonModel().query().get();
          fail('Expected QueryException');
        } on QueryException catch (e) {
          expect(e.stackTrace, isNotNull);
        }

        expect(Utils.singularize('knives'), 'knife');
        expect(Utils.singularize('leaves'), 'leaf');
        expect(Utils.singularize('wolves'), 'wolf');

        expect(
          () => HasGuardsAttributes.unguarded(() {
            expect(_JsonModel().isFillable('anything'), isTrue);
            throw StateError('abort');
          }),
          throwsStateError,
        );
        expect(_JsonModel().isFillable('anything'), isFalse);
      },
    );
  });
}
