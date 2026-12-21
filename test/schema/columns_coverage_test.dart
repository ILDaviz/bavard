import 'package:bavard/schema.dart';
import 'package:test/test.dart';

enum _Role { admin, user }

void main() {
  group(
    'TextColumn / IntColumn / DoubleColumn / BoolColumn / DateTimeColumn',
    () {
      test('builds expected WhereConditions and schemaType values', () {
        const text = TextColumn('name');
        expect(text.schemaType, 'string');
        expect(text.contains('a').value, '%a%');
        expect(text.startsWith('a').value, 'a%');
        expect(text.endsWith('a').value, '%a');

        const intCol = IntColumn('age');
        expect(intCol.schemaType, 'integer');
        expect(intCol.greaterThan(1).operator, '>');
        expect(intCol.lessThan(9).operator, '<');
        expect(intCol.greaterThanOrEqual(2).operator, '>=');
        expect(intCol.lessThanOrEqual(8).operator, '<=');
        expect(intCol.between(1, 5).value, [1, 5]);

        const dbl = DoubleColumn('score');
        expect(dbl.schemaType, 'doubleType');
        expect(dbl.greaterThan(1.0).operator, '>');
        expect(dbl.lessThan(9.0).operator, '<');
        expect(dbl.greaterThanOrEqual(2.0).operator, '>=');
        expect(dbl.lessThanOrEqual(8.0).operator, '<=');
        expect(dbl.between(1.0, 5.0).value, [1.0, 5.0]);

        const flag = BoolColumn('active');
        expect(flag.schemaType, 'boolean');
        expect(flag.isTrue().value, isTrue);
        expect(flag.isFalse().value, isFalse);

        final start = DateTime.utc(2026, 1, 1);
        final end = DateTime.utc(2026, 1, 31);
        const dt = DateTimeColumn('created_at');
        expect(dt.schemaType, 'datetime');
        expect(dt.after(start).value, start.toIso8601String());
        expect(dt.before(end).value, end.toIso8601String());
        expect(dt.between(start, end).value, [start, end]);
      });
    },
  );

  group('JSON / Array / Object / Enum / standard columns', () {
    test('builds JsonPathColumn expressions and conditions', () {
      const json = JsonColumn('meta');
      expect(json.schemaType, 'json');
      expect(json.containsPattern('foo').value, '%foo%');

      final path = json.key<num>('stats').key<num>('views').index<num>(0);
      expect(path.schemaType, 'json_path');
      expect(path.toString(), "json_extract(meta, '\$.stats.views[0]')");
      expect(path.greaterThan(1).operator, '>');
      expect(path.lessThan(9).operator, '<');
      expect(path.greaterThanOrEqual(2).operator, '>=');
      expect(path.lessThanOrEqual(8).operator, '<=');
      expect(path.contains('hi').value, '%hi%');

      const arr = ArrayColumn('tags');
      expect(arr.schemaType, 'array');
      expect(arr.containsPattern('x').value, '%x%');
      expect(arr.index<String>(1).toString(), "json_extract(tags, '\$[1]')");

      const obj = ObjectColumn('data');
      expect(obj.schemaType, 'object');
      expect(obj.containsPattern('k').value, '%k%');
      expect(obj.key<String>('a').toString(), "json_extract(data, '\$.a')");
    });

    test('builds EnumColumn and standard column conditions', () {
      const role = EnumColumn<_Role>('role');
      expect(role.schemaType, 'string');
      expect(role.equals(_Role.admin).value, 'admin');
      expect(role.notEquals(_Role.user).value, 'user');
      expect(role.inList([_Role.admin, _Role.user]).value, ['admin', 'user']);
      expect(role.notInList([_Role.user]).value, ['user']);

      expect(const IdColumn().schemaType, 'id');
      expect(const CreatedAtColumn().name, 'created_at');
      expect(const UpdatedAtColumn().name, 'updated_at');
      expect(const DeletedAtColumn().name, 'deleted_at');
    });
  });
}
