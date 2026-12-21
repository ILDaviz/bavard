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

  BelongsToMany<_Role> roles() => belongsToMany(
    _Role.new,
    'role_user',
    foreignPivotKey: 'user_id',
    relatedPivotKey: 'role_id',
  );
}

class _Role extends Model {
  @override
  String get table => 'roles';

  _Role([super.attributes]);

  @override
  _Role fromMap(Map<String, dynamic> map) => _Role(map);
}

void main() {
  late MockDatabaseSpy db;

  setUp(() {
    db = MockDatabaseSpy();
    DatabaseManager().setDatabase(db);
  });

  group('BelongsToMany pivot helpers and filters', () {
    test(
      'attach and detach validate IDs and support Model / List inputs',
      () async {
        final unsaved = _User();
        await expectLater(() => unsaved.roles().attach(1), throwsException);
        await expectLater(() => unsaved.roles().detach(1), throwsException);

        final user = _User({'id': 1});
        await expectLater(() => user.roles().attach(_Role()), throwsException);

        await user.roles().attach(_Role({'id': 5}), {'assigned': 1});
        expect(db.lastSql, contains('INSERT INTO "role_user"'));

        await user.roles().detach([
          _Role({'id': 5}),
          6,
        ]);
        expect(db.lastSql, contains('DELETE FROM "role_user"'));
        expect(db.lastArgs, [1, 5, 6]);
      },
    );

    test('supports pivot filter variants and rejects WhereCondition', () {
      final user = _User({'id': 1});
      final rel = user
          .roles()
          .withPivot(['assigned_at', const IntColumn('level')])
          .wherePivot('active', 1)
          .orWherePivot('role_type', 'admin')
          .wherePivotIn('scope', ['a', 'b'])
          .orWherePivotIn('scope', ['c'])
          .wherePivotNotIn('scope', ['x'])
          .orWherePivotNotIn('scope', ['y'])
          .wherePivotNull('revoked_at')
          .wherePivotNotNull('granted_at')
          .wherePivotCondition(const IntColumn('level').greaterThan(2))
          .orWherePivotCondition(const TextColumn('tag').equals('core'));

      final sql = rel.toSql();
      expect(sql, contains('"role_user"."active" = ?'));
      expect(sql, contains('OR "role_user"."role_type" = ?'));
      expect(sql, contains('"role_user"."scope" IN (?, ?)'));
      expect(sql, contains('"role_user"."scope" NOT IN (?)'));
      expect(sql, contains('"role_user"."revoked_at" IS NULL'));
      expect(sql, contains('"role_user"."granted_at" IS NOT NULL'));
      expect(sql, contains('"role_user"."level" > ?'));
      expect(sql, contains('OR "role_user"."tag" = ?'));

      expect(
        () => user.roles().wherePivot(const IntColumn('level').equals(1)),
        throwsArgumentError,
      );
    });

    test('hydrates GenericPivot columns on get()', () async {
      db.setMockData({
        'FROM "roles"': [
          {'id': 10, 'name': 'Admin', 'pivot_assigned_at': '2026-01-01'},
        ],
      });

      final roles = await _User({
        'id': 1,
      }).roles().withPivot(['assigned_at']).get();

      expect(roles, hasLength(1));
      expect(roles.first.attributes.containsKey('pivot_assigned_at'), isFalse);
      expect(roles.first.pivot, isA<GenericPivot>());
      expect(roles.first.pivot!.attributes['assigned_at'], '2026-01-01');
    });
  });
}
