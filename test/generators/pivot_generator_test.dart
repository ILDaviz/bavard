import 'package:bavard/src/generators/pivot_generator.dart';
import 'package:build/build.dart';
import 'package:build_test/build_test.dart';
import 'package:test/test.dart';

const _pivotSource = '''
import 'package:bavard/bavard.dart';
import 'package:bavard/schema.dart';

part 'pivot.pivot.g.part';

@bavardPivot
class UserRole extends Pivot with \$UserRole {
  static const schema = (
    roleLevel: IntColumn('role_level'),
    note: TextColumn('note', isNullable: true),
    tags: ArrayColumn('tags'),
    meta: ObjectColumn('meta'),
  );

  UserRole([super.attributes]);
}
''';

const _invalidPivotSource = '''
import 'package:bavard/bavard.dart';

@bavardPivot
void notAClass() {}
''';

void main() {
  final outputAsset = AssetId.parse('pkg|lib/pivot.pivot.g.part');

  Future<TestBuilderResult> build(String source) async {
    final readerWriter = TestReaderWriter(rootPackage: 'pkg');
    await readerWriter.testing.loadIsolateSources();
    return testBuilder(pivotGenerator(BuilderOptions.empty), {
      'pkg|lib/pivot.dart': source,
    }, readerWriter: readerWriter);
  }

  Future<String> readOutput(TestBuilderResult result) async {
    final readerWriter = result.readerWriter as dynamic;
    return await readerWriter.readAsString(outputAsset, inArtifactTree: true);
  }

  group('PivotGenerator', () {
    test('generates typed accessors and static columns list', () async {
      final result = await build(_pivotSource);

      expect(result.succeeded, isTrue);
      expect(result.outputs, contains(outputAsset));

      final output = await readOutput(result);
      expect(output, contains('mixin \$UserRole on Pivot'));
      expect(
        output,
        contains('int get roleLevel => get(UserRole.schema.roleLevel);'),
      );
      expect(
        output,
        contains('String? get note => get(UserRole.schema.note);'),
      );
      expect(output, contains('List<dynamic> get tags =>'));
      expect(output, contains('Map<String, dynamic> get meta =>'));
      expect(output, contains('static List<SchemaColumn> get columns => ['));
      expect(output, contains('UserRole.schema.roleLevel'));
      expect(output, contains('UserRole.schema.note'));
    });

    test('fails when @bavardPivot is applied to a non-class', () async {
      final result = await build(_invalidPivotSource);

      expect(result.succeeded, isFalse);
      expect(
        result.errors.join('\n'),
        contains('@BavardPivot works only on classes.'),
      );
    });
  });
}
