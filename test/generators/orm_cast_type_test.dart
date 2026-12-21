import 'package:bavard/bavard.dart';
import 'package:test/test.dart';

void main() {
  group('OrmCastType.fromString', () {
    test('resolves all supported aliases and strips nullability modifiers', () {
      expect(OrmCastType.fromString('string'), OrmCastType.string);
      expect(OrmCastType.fromString('String?'), OrmCastType.string);
      expect(OrmCastType.fromString('STRING!'), OrmCastType.string);
      expect(OrmCastType.fromString('int'), OrmCastType.integer);
      expect(OrmCastType.fromString('integer'), OrmCastType.integer);
      expect(OrmCastType.fromString('double'), OrmCastType.doubleType);
      expect(OrmCastType.fromString('float'), OrmCastType.doubleType);
      expect(OrmCastType.fromString('bool'), OrmCastType.boolean);
      expect(OrmCastType.fromString('boolean'), OrmCastType.boolean);
      expect(OrmCastType.fromString('datetime'), OrmCastType.datetime);
      expect(OrmCastType.fromString('date'), OrmCastType.datetime);
      expect(OrmCastType.fromString('json'), OrmCastType.json);
      expect(OrmCastType.fromString('array'), OrmCastType.array);
      expect(OrmCastType.fromString('object'), OrmCastType.object);
      expect(OrmCastType.fromString('unknown'), isNull);
    });
  });

  group('OrmCastType.isNullable', () {
    test('defaults to nullable unless explicitly suffixed with !', () {
      expect(OrmCastType.isNullable('string!'), isFalse);
      expect(OrmCastType.isNullable('string?'), isTrue);
      expect(OrmCastType.isNullable('string'), isTrue);
    });
  });

  group('OrmCastType.dartType', () {
    test('emits nullable and non-nullable Dart type names', () {
      expect(OrmCastType.string.dartType(nullable: false), 'String');
      expect(OrmCastType.string.dartType(nullable: true), 'String?');
      expect(OrmCastType.integer.dartType(nullable: false), 'int');
      expect(OrmCastType.integer.dartType(nullable: true), 'int?');
      expect(OrmCastType.doubleType.dartType(nullable: false), 'double');
      expect(OrmCastType.doubleType.dartType(nullable: true), 'double?');
      expect(OrmCastType.boolean.dartType(nullable: false), 'bool');
      expect(OrmCastType.boolean.dartType(nullable: true), 'bool?');
      expect(OrmCastType.datetime.dartType(nullable: false), 'DateTime');
      expect(OrmCastType.datetime.dartType(nullable: true), 'DateTime?');
      expect(OrmCastType.json.dartType(nullable: false), 'dynamic');
      expect(OrmCastType.json.dartType(nullable: true), 'dynamic');
      expect(OrmCastType.array.dartType(nullable: false), 'List<dynamic>');
      expect(OrmCastType.array.dartType(nullable: true), 'List<dynamic>?');
      expect(
        OrmCastType.object.dartType(nullable: false),
        'Map<String, dynamic>',
      );
      expect(
        OrmCastType.object.dartType(nullable: true),
        'Map<String, dynamic>?',
      );
    });
  });
}
