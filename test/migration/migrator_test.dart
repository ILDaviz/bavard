import 'package:bavard/testing.dart';
import 'package:bavard/bavard.dart';
import 'package:test/test.dart';

class TestMigration extends Migration {
  bool upCalled = false;
  bool downCalled = false;

  @override
  Future<void> up(Schema schema) async {
    upCalled = true;
  }

  @override
  Future<void> down(Schema schema) async {
    downCalled = true;
  }
}

class FailingUpMigration extends Migration {
  @override
  Future<void> up(Schema schema) async {
    throw StateError('up failed');
  }

  @override
  Future<void> down(Schema schema) async {}
}

class FailingDownMigration extends Migration {
  @override
  Future<void> up(Schema schema) async {}

  @override
  Future<void> down(Schema schema) async {
    throw StateError('down failed');
  }
}

void main() {
  group('Migrator', () {
    late MockDatabaseSpy db;
    late MigrationRepository repo;
    late Migrator migrator;

    setUp(() {
      db = MockDatabaseSpy();
      repo = MigrationRepository(db);
      migrator = Migrator(db, repo);
    });

    test('runUp executes new migrations', () async {
      final m1 = TestMigration();
      final m2 = TestMigration();

      db.setMockData({
        'SELECT migration_name': [],
        'SELECT MAX(batch)': [
          {'batch': 0},
        ],
      });

      await migrator.runUp([
        MigrationRegistryEntry(m1, 'm1'),
        MigrationRegistryEntry(m2, 'm2'),
      ]);

      expect(m1.upCalled, isTrue);
      expect(m2.upCalled, isTrue);

      final inserts = db.history.where(
        (sql) => sql.startsWith('INSERT INTO "migrations"'),
      );
      expect(inserts.length, equals(2));
    });

    test('runUp skips existing migrations', () async {
      final m1 = TestMigration();
      final m2 = TestMigration();

      db.setMockData({
        'SELECT migration_name': [
          {'migration_name': 'm1'},
        ],
        'SELECT MAX(batch)': [
          {'batch': 1},
        ],
      });

      await migrator.runUp([
        MigrationRegistryEntry(m1, 'm1'),
        MigrationRegistryEntry(m2, 'm2'),
      ]);

      expect(m1.upCalled, isFalse);
      expect(m2.upCalled, isTrue);
    });

    test('runDown reverts last batch', () async {
      final m1 = TestMigration();

      db.setMockData({
        'SELECT * FROM migrations WHERE batch': [
          {'migration_name': 'm1'},
        ],
      });

      await migrator.runDown([MigrationRegistryEntry(m1, 'm1')]);

      expect(m1.downCalled, isTrue);
      expect(
        db.history.any((sql) => sql.startsWith('DELETE FROM migrations')),
        isTrue,
      );
    });

    test('MigrationRegistryEntry derives snake_case name by default', () {
      final entry = MigrationRegistryEntry(TestMigration());
      expect(entry.name, 'test_migration');
    });

    test('runUp rethrows migration errors', () async {
      await expectLater(
        () => migrator.runUp([
          MigrationRegistryEntry(FailingUpMigration(), 'failing_up'),
        ]),
        throwsStateError,
      );
    });

    test(
      'runDown returns early when there are no migrations to rollback',
      () async {
        db.setMockData({'SELECT * FROM migrations WHERE batch': []});

        await migrator.runDown([MigrationRegistryEntry(TestMigration(), 'm1')]);
        expect(
          db.history.any((sql) => sql.startsWith('DELETE FROM migrations')),
          isFalse,
        );
      },
    );

    test('runDown throws when a DB migration is missing locally', () async {
      db.setMockData({
        'SELECT * FROM migrations WHERE batch': [
          {'migration_name': 'missing_migration'},
        ],
      });

      await expectLater(
        () => migrator.runDown([MigrationRegistryEntry(TestMigration(), 'm1')]),
        throwsException,
      );
    });

    test('runDown rethrows migration down errors', () async {
      db.setMockData({
        'SELECT * FROM migrations WHERE batch': [
          {'migration_name': 'failing_down'},
        ],
      });

      await expectLater(
        () => migrator.runDown([
          MigrationRegistryEntry(FailingDownMigration(), 'failing_down'),
        ]),
        throwsStateError,
      );
    });
  });
}
