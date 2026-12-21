import 'package:build/build.dart';
import 'package:bavard/src/generators/model_fillable_generator.dart';
import 'package:test/test.dart';
import 'package:build_test/build_test.dart';

const _sourceWithRelations = '''
import 'package:bavard/bavard.dart';
import 'package:bavard/schema.dart';
import 'package:bavard/src/generators/annotations.dart';

part 'source.fillable.g.dart';

@fillable
class User extends Model with \$UserFillable {
  static const schema = (
    id: IdColumn(),
    name: TextColumn('name'),
  );

  User([super.attributes]);

  @override
  String get table => 'users';

  @override
  User fromMap(Map<String, dynamic> map) => User(map);

  HasMany<Post> posts() => hasMany(Post.new);

  BelongsTo<Post> get favorite => belongsTo(Post.new);

  MorphTo<Model> commentable() =>
      morphToTyped('commentable', {'posts': Post.new});

  // Private helpers returning Relation must not be dispatched.
  HasMany<Post> _privatePosts() => hasMany(Post.new);
  BelongsTo<Post> get _privateFavorite => belongsTo(Post.new);

  @override
  Relation? getRelation(String name) {
    return super.getRelation(name);
  }
}

class Post extends Model {
  @override
  String get table => 'posts';

  Post([super.attributes]);

  @override
  Post fromMap(Map<String, dynamic> map) => Post(map);
}
''';

const _sourceWithoutRelations = '''
import 'package:bavard/bavard.dart';
import 'package:bavard/schema.dart';
import 'package:bavard/src/generators/annotations.dart';

part 'source.fillable.g.dart';

@fillable
class Product extends Model with \$ProductFillable {
  static const schema = (
    id: IdColumn(),
    name: TextColumn('name'),
  );

  Product([super.attributes]);

  @override
  String get table => 'products';

  @override
  Product fromMap(Map<String, dynamic> map) => Product(map);
}
''';

const _sourceWithParameterizedRelation = '''
import 'package:bavard/bavard.dart';
import 'package:bavard/schema.dart';
import 'package:bavard/src/generators/annotations.dart';

part 'source.fillable.g.dart';

@fillable
class User extends Model with \$UserFillable {
  static const schema = (
    id: IdColumn(),
    name: TextColumn('name'),
  );

  User([super.attributes]);

  @override
  String get table => 'users';

  @override
  User fromMap(Map<String, dynamic> map) => User(map);

  HasMany<Post> posts(int limit) => hasMany(Post.new).limit(limit);
}

class Post extends Model {
  @override
  String get table => 'posts';

  Post([super.attributes]);

  @override
  Post fromMap(Map<String, dynamic> map) => Post(map);
}
''';

const _sourceWithMixins = '''
import 'package:bavard/bavard.dart';
import 'package:bavard/schema.dart';

part 'source.fillable.g.dart';

@fillable
class Article extends Model with HasTimestamps, HasSoftDeletes, \$ArticleFillable {
  static const schema = (
    id: IdColumn(),
    title: TextColumn('title'),
    createdAt: CreatedAtColumn(),
    updatedAt: UpdatedAtColumn(),
    deletedAt: DeletedAtColumn(),
    flags: BoolColumn('flags'),
    publishedAt: DateTimeColumn('published_at'),
    payload: JsonColumn('payload'),
    rating: DoubleColumn('rating'),
    views: IntColumn('views'),
  );

  Article([super.attributes]);

  @override
  String get table => 'articles';

  @override
  Article fromMap(Map<String, dynamic> map) => Article(map);
}
''';

const _sourceWithCollision = '''
import 'package:bavard/bavard.dart';
import 'package:bavard/schema.dart';

part 'source.fillable.g.dart';

@fillable
class Item extends Model with \$ItemFillable {
  static const schema = (
    id: IdColumn(),
    parent: TextColumn('parent'),
  );

  Item([super.attributes]);

  @override
  String get table => 'items';

  @override
  Item fromMap(Map<String, dynamic> map) => Item(map);

  BelongsTo<Item> parent() => belongsTo(Item.new);
}
''';

const _sourceNonClass = '''
import 'package:bavard/bavard.dart';

@fillable
void notAClass() {}
''';

void main() {
  final outputAsset = AssetId.parse('pkg|lib/source.fillable.g.part');

  Future<TestBuilderResult> build(String source) async {
    final readerWriter = TestReaderWriter(rootPackage: 'pkg');
    await readerWriter.testing.loadIsolateSources();
    return testBuilder(fillableGenerator(BuilderOptions.empty), {
      'pkg|lib/source.dart': source,
    }, readerWriter: readerWriter);
  }

  /// Reads the generated shared-part output written by the builder.
  Future<String> readOutput(TestBuilderResult result) async {
    final readerWriter = result.readerWriter as dynamic;
    return await readerWriter.readAsString(outputAsset, inArtifactTree: true);
  }

  group('FillableGenerator relation discovery', () {
    test('generates getRelation dispatch for methods and getters', () async {
      final result = await build(_sourceWithRelations);

      expect(result.outputs, contains(outputAsset));
      final output = await readOutput(result);

      // Abstract declarations for the relation members.
      expect(output, contains('HasMany<Post> posts();'));
      expect(output, contains('BelongsTo<Post> get favorite;'));
      expect(output, contains('MorphTo<Model> commentable();'));

      // Dispatch switch.
      expect(output, contains('Relation? getRelation(String name)'));
      expect(output, contains("case 'posts':"));
      expect(output, contains('return posts();'));
      expect(output, contains("case 'favorite':"));
      expect(output, contains('return favorite;'));
      expect(output, contains("case 'commentable':"));
      expect(output, contains('return commentable();'));
      expect(output, contains('return super.getRelation(name);'));
      expect(output, isNot(contains('_privatePosts')));
      expect(output, isNot(contains('_privateFavorite')));
    });

    test('does not emit getRelation when the model has no relations', () async {
      final result = await build(_sourceWithoutRelations);

      expect(result.outputs, contains(outputAsset));
      final output = await readOutput(result);
      expect(output, isNot(contains('getRelation(String name)')));
      expect(output, contains("List<String> get fillable"));
    });

    test(
      'fails with an explicit error for parameterized relation methods',
      () async {
        final result = await build(_sourceWithParameterizedRelation);

        expect(result.outputs, isNot(contains(outputAsset)));
        expect(result.succeeded, isFalse);
        expect(
          result.errors.join('\n'),
          contains('Relation method "posts" has required parameters'),
        );
      },
    );

    test(
      'skips standard timestamp/soft-delete accessors when mixins are present',
      () async {
        final result = await build(_sourceWithMixins);

        expect(result.succeeded, isTrue);
        final output = await readOutput(result);
        expect(output, contains('String get title'));
        expect(output, isNot(contains('DateTime? get createdAt')));
        expect(output, isNot(contains('DateTime? get updatedAt')));
        expect(output, isNot(contains('DateTime? get deletedAt')));
      },
    );

    test('fails when a relation collides with a schema accessor', () async {
      final result = await build(_sourceWithCollision);

      expect(result.succeeded, isFalse);
      expect(
        result.errors.join('\n'),
        contains('collides with a schema column accessor'),
      );
    });

    test('fails when @fillable is applied to a non-class', () async {
      final result = await build(_sourceNonClass);

      expect(result.succeeded, isFalse);
      expect(
        result.errors.join('\n'),
        contains('@fillable works only on classes.'),
      );
    });

    test('supports EnumColumn and respects explicit standard column flags', () async {
      const source = '''
import 'package:bavard/bavard.dart';
import 'package:bavard/schema.dart';

part 'source.fillable.g.dart';

enum UserRole { admin, editor }

@fillable
class Account extends Model with \$AccountFillable {
  static const schema = (
    id: IdColumn('uuid', false, false),
    role: EnumColumn<UserRole>('role'),
    backupRole: EnumColumn<UserRole>('backup_role', isNullable: true),
  );

  Account([super.attributes]);

  @override
  String get table => 'accounts';

  @override
  Account fromMap(Map<String, dynamic> map) => Account(map);
}
''';

      final result = await build(source);
      expect(result.succeeded, isTrue);

      final output = await readOutput(result);
      expect(
        output,
        contains(
          "UserRole get role {\n    return getEnum<UserRole>('role', UserRole.values)!;\n  }",
        ),
      );
      expect(
        output,
        contains(
          "UserRole? get backupRole {\n    return getEnum<UserRole>('backup_role', UserRole.values);\n  }",
        ),
      );
      // Explicit isGuarded: false on IdColumn('uuid', false, false) is respected.
      expect(output, contains("'uuid'"));
      expect(output, contains("List<String> get fillable => const ['uuid',"));
    });
  });
}
