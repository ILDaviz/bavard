import 'package:bavard/bavard.dart';
import 'package:bavard/schema.dart';
import 'package:bavard/testing.dart';

/// Minimal runtime-first example (no code generation required).
///
/// Uses [MockDatabaseSpy] so it runs without a database driver; replace it
/// with your SQLite, PostgreSQL, or PowerSync [DatabaseAdapter] in an app.
class User extends Model {
  static const schema = (
    id: IdColumn(),
    name: TextColumn('name'),
    age: IntColumn('age'),
  );

  User([super.attributes]);

  @override
  String get table => 'users';

  @override
  User fromMap(Map<String, dynamic> map) => User(map);

  @override
  List<String> get fillable => const ['name', 'age'];

  String? get name => getAttribute<String>('name');
  int? get age => getAttribute<int>('age');

  HasMany<Post> posts() => hasMany(Post.new);

  @override
  Relation? getRelation(String name) {
    if (name == 'posts') return posts();
    return super.getRelation(name);
  }
}

class Post extends Model {
  static const schema = (
    id: IdColumn(),
    userId: IntColumn('user_id'),
    title: TextColumn('title'),
  );

  Post([super.attributes]);

  @override
  String get table => 'posts';

  @override
  Post fromMap(Map<String, dynamic> map) => Post(map);

  String? get title => getAttribute<String>('title');
}

Future<void> main() async {
  final db = MockDatabaseSpy([], {
    'FROM "users"': [
      {'id': 1, 'name': 'Ada', 'age': 32},
    ],
    'FROM "posts"': [
      {'id': 10, 'user_id': 1, 'title': 'Hello Bavard'},
    ],
  });
  DatabaseManager().setDatabase(db);

  final query = User()
      .query()
      .where(User.schema.age.greaterThan(18))
      .withRelations(['posts']);

  print('SQL: ${query.toRawSql()}');

  final users = await query.get();
  for (final user in users) {
    final posts = user.getRelationList<Post>('posts');
    print('${user.name}: ${posts.map((p) => p.title).join(', ')}');
  }
}
