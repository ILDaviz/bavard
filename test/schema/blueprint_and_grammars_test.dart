import 'package:bavard/bavard.dart';
import 'package:test/test.dart';

Blueprint _fullBlueprint() {
  final bp = Blueprint('items');
  bp.id();
  bp.increments('inc_id');
  bp.char('code', 10);
  bp.string('name', 100).unique().defaultTo('n/a');
  bp.text('body').nullable();
  bp.mediumText('summary').nullable();
  bp.longText('archive').nullable();
  bp.tinyInteger('ti');
  bp.smallInteger('si');
  bp.mediumInteger('mi');
  bp.integer('i');
  bp.bigInteger('bi');
  bp.unsignedTinyInteger('uti');
  bp.unsignedSmallInteger('usi');
  bp.unsignedMediumInteger('umi');
  bp.unsignedInteger('ui');
  bp.unsignedBigInteger('ubi');
  bp.float('f');
  bp.double('d');
  bp.decimal('price', 10, 3);
  bp.boolean('flag').defaultTo(true);
  bp.date('dt');
  bp.time('tm');
  bp.timeTz('tmtz');
  bp.dateTime('dttm');
  bp.dateTimeTz('dttmtz');
  bp.timestamp('ts').useCurrentTimestamp();
  bp.timestampTz('tstz');
  bp.timestamps();
  bp.timestampsTz();
  bp.softDeletes();
  bp.softDeletesTz('removed_at');
  bp.binary('blob');
  bp.json('meta');
  bp.jsonb('metab');
  bp.uuid('uid');
  bp.ipAddress('ip');
  bp.macAddress('mac');
  bp.enumCol('status', ['open', 'closed']);
  bp.rememberToken();
  bp.morphs('taggable');
  bp.uuidMorphs('owner');
  bp.primary(['code', 'uid']);
  bp.unique('name', 'items_name_unique');
  bp.index('status');
  bp.fullText(['name', 'body']).language('italian');
  bp.spatialIndex('meta');
  bp
      .foreign('owner_id')
      .references('id')
      .on('users')
      .onDelete('cascade')
      .onUpdate('restrict');
  bp.dropIndex('idx_old');
  bp.dropUnique('uq_old');
  bp.dropPrimary();
  bp.dropForeign('items_owner_id_foreign');
  bp.dropForeign(['code']);
  bp.dropColumn('old_col');
  bp.dropColumn(['a', 'b']);
  bp.renameColumn('legacy', 'modern');
  return bp;
}

void main() {
  group('Blueprint validation', () {
    test('dropForeign rejects invalid argument type', () {
      final bp = Blueprint('items');
      expect(() => bp.dropForeign(123), throwsArgumentError);
    });
  });

  group('PostgresGrammar full DDL', () {
    final grammar = PostgresGrammar();

    test('compiles create, alter, indexes, drop, bindings, and debug bool', () {
      final bp = _fullBlueprint();
      final createSql = grammar.compileCreateTable(bp);
      expect(createSql, contains('CREATE TABLE "items"'));
      expect(createSql, contains('BIGSERIAL'));
      expect(createSql, contains('SERIAL'));
      expect(createSql, contains('CHAR(10)'));
      expect(createSql, contains('DECIMAL(10, 3)'));
      expect(createSql, contains('BYTEA'));
      expect(createSql, contains('JSONB'));
      expect(createSql, contains('INET'));
      expect(createSql, contains('MACADDR'));
      expect(createSql, contains("CHECK (\"status\" IN ('open', 'closed'))"));
      expect(createSql, contains('ON DELETE cascade'));
      expect(createSql, contains('ON UPDATE restrict'));

      final indexes = grammar.compileIndexes(bp);
      expect(indexes.any((s) => s.contains('USING GIN')), isTrue);
      expect(indexes.any((s) => s.contains('USING GIST')), isTrue);

      final changeBp = Blueprint('items');
      changeBp.string('a').change();
      changeBp.string('b').nullable().defaultTo('x').change();
      changeBp.timestamp('c').useCurrentTimestamp().change();
      final changes = grammar.compileChange(changeBp);
      expect(changes.any((s) => s.contains('DROP NOT NULL')), isTrue);
      expect(
        changes.any((s) => s.contains('SET DEFAULT CURRENT_TIMESTAMP')),
        isTrue,
      );
      expect(changes.any((s) => s.contains('DROP DEFAULT')), isTrue);

      expect(grammar.compileAdd(bp), isNotEmpty);
      expect(grammar.compileDropColumn(bp), isNotEmpty);
      expect(grammar.compileRenameColumn(bp), isNotEmpty);
      expect(grammar.compileDropIndex(bp), isNotEmpty);
      expect(grammar.compileDropForeign(bp), isNotEmpty);
      expect(grammar.compileDropTable('items'), 'DROP TABLE "items"');
      expect(grammar.formatBoolForDebug(true), 'TRUE');
      expect(grammar.formatBoolForDebug(false), 'FALSE');

      final now = DateTime.utc(2026, 1, 1);
      expect(grammar.prepareBindings([true, now, 1]), [
        true,
        now.toIso8601String(),
        1,
      ]);
      expect(grammar.wrap('"quoted"'), '"quoted"');
    });
  });

  group('SQLiteGrammar full DDL', () {
    final grammar = SQLiteGrammar();

    test('compiles all types, defaults, indexes, and table rebuild', () {
      final bp = _fullBlueprint();
      final createSql = grammar.compileCreateTable(bp);
      expect(createSql, contains('CREATE TABLE "items"'));
      expect(createSql, contains('AUTOINCREMENT'));
      expect(createSql, contains('BLOB'));
      expect(createSql, contains('REAL'));
      expect(createSql, contains('DEFAULT 1'));

      final withDateDefault = Blueprint('events');
      withDateDefault.timestamp('at').defaultTo(DateTime.utc(2026, 1, 1));
      withDateDefault.integer('count').defaultTo(0);
      expect(
        grammar.compileCreateTable(withDateDefault),
        contains('DEFAULT 0'),
      );

      expect(grammar.compileIndexes(bp), isNotEmpty);
      expect(grammar.compileAdd(bp), isNotEmpty);
      expect(grammar.compileRenameColumn(bp), isNotEmpty);
      expect(grammar.compileDropIndex(bp), isNotEmpty);

      final rebuild = grammar.compileTableRebuild(bp, 'items_old');
      expect(rebuild.first, 'PRAGMA foreign_keys=OFF');
      expect(rebuild.last, 'PRAGMA foreign_keys=ON');
      expect(rebuild.any((s) => s.contains('INSERT INTO')), isTrue);

      expect(() => grammar.compileChange(bp), throwsUnimplementedError);
      expect(() => grammar.compileDropColumn(bp), throwsUnimplementedError);
      expect(() => grammar.compileDropForeign(bp), throwsUnimplementedError);
    });
  });
}
