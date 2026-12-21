import 'relation.dart';
import '../core/utils.dart';
import '../core/model.dart';
import '../core/query_builder.dart';

/// Defines a distant one-to-many relationship linking a Parent to a Target via an Intermediate model.
///
/// e.g. A `Country` has many `Post`s through `User`:
/// Country (Parent) -> User (Intermediate, holds `country_id`) -> Post (Target, holds `user_id`).
class HasManyThrough<R extends Model, I extends Model> extends Relation<R> {
  final I Function(Map<String, dynamic>) intermediateCreator;

  /// Foreign key on the Intermediate table pointing to the Parent.
  final String? firstKey;

  /// Foreign key on the Target table pointing to the Intermediate model.
  final String? secondKey;

  /// Optional polymorphic type column/value applied to both lazy and eager queries.
  final String? morphTypeColumn;
  final String? morphTypeValue;

  HasManyThrough(
    super.parent,
    super.creator,
    this.intermediateCreator,
    this.firstKey,
    this.secondKey, {
    this.morphTypeColumn,
    this.morphTypeValue,
  }) {
    addConstraints();
  }

  String get _intermediateTable => intermediateCreator({}).table;

  String get _intermediatePrimaryKey => intermediateCreator({}).primaryKey;

  /// Resolves the foreign key pointing to Parent, defaulting to snake_case convention if null.
  String get _firstKey => firstKey ?? Utils.foreignKey(parent.table);

  /// Resolves the foreign key pointing to Intermediate, defaulting to snake_case convention if null.
  String get _secondKey => secondKey ?? Utils.foreignKey(_intermediateTable);

  /// Configures the query for a single parent instance.
  ///
  /// Performs an INNER JOIN between the Target and Intermediate tables (`target.second_key = intermediate.pk`)
  /// so that results can be filtered by the Parent's ID (`intermediate.first_key = parent.id`).
  @override
  void addConstraints() {
    join(
      _intermediateTable,
      '$_intermediateTable.$_intermediatePrimaryKey',
      '=',
      '$table.$_secondKey',
    );
    where('$_intermediateTable.$_firstKey', parent.id);
    if (morphTypeColumn != null && morphTypeValue != null) {
      where('$table.$morphTypeColumn', morphTypeValue);
    }
  }

  /// Eagerly loads relationships for a list of parents to avoid N+1 queries.
  @override
  Future<void> match(
    List<Model> models,
    String relationName, {
    ScopeCallback? scope,
    Map<String, ScopeCallback?> nested = const {},
  }) async {
    final parentIds = getKeys(
      models,
      parent.primaryKey,
    ).where((id) => id != null).toList();

    if (parentIds.isEmpty) {
      for (final model in models) {
        model.relations[relationName] = <R>[];
      }
      return;
    }

    final intermediatePk = _intermediatePrimaryKey;
    final intermediateResults = await intermediateCreator({})
        .newQuery()
        .select([intermediatePk, _firstKey])
        .whereIn(_firstKey, parentIds)
        .get();

    final intermediateMap = {
      for (var r in intermediateResults)
        normKey(r.attributes[intermediatePk]): normKey(r.attributes[_firstKey]),
    };

    final intermediateIds = intermediateResults
        .map((r) => r.attributes[intermediatePk])
        .where((id) => id != null)
        .toSet()
        .toList();

    if (intermediateIds.isEmpty) {
      for (final model in models) {
        model.relations[relationName] = <R>[];
      }
      return;
    }

    final query = creator({}).newQuery();
    query.withRelations(nested);
    query.whereIn(_secondKey, intermediateIds);

    if (morphTypeColumn != null && morphTypeValue != null) {
      query.where(morphTypeColumn!, morphTypeValue);
    }

    if (scope != null) {
      scope(query);
    }

    final targets = (await query.get()).cast<R>();

    for (var model in models) {
      final myParentId = normKey(model.id);

      final relevantIntermediateIds = intermediateMap.entries
          .where((e) => e.value == myParentId)
          .map((e) => e.key)
          .toSet();

      model.relations[relationName] = targets
          .where(
            (t) => relevantIntermediateIds.contains(
              normKey(t.attributes[_secondKey]),
            ),
          )
          .toList();
    }
  }
}
