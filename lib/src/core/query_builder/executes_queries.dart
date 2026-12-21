part of '../query_builder.dart';

/// Query execution: retrieval (get/first/find), hydration with eager loading,
/// and write statements (update/delete/insert).
mixin _ExecutesQueries<T extends Model> on _QueryBuilderBase<T> {
  Future<T?> find(dynamic id) {
    final clone = cast<T>(creator, instanceFactory: _instanceFactory);
    return clone.where(_modelInstance.primaryKey, id).first();
  }

  /// Finds a model by ID or throws [ModelNotFoundException].
  Future<T> findOrFail(dynamic id) async {
    final result = await find(id);
    if (result == null) {
      throw ModelNotFoundException(model: table, id: id);
    }
    return result;
  }

  /// Returns the first result or throws [ModelNotFoundException].
  Future<T> firstOrFail() async {
    final result = await first();
    if (result == null) {
      throw ModelNotFoundException(model: table);
    }
    return result;
  }

  Future<T?> first() async {
    final clone = cast<T>(creator, instanceFactory: _instanceFactory);
    clone.limit(1);
    final results = await clone.get();
    return results.isNotEmpty ? results.first : null;
  }

  /// Executes the compiled query and hydrates results.
  Future<List<T>> get() async {
    _applyScopes();
    final dbManager = DatabaseManager();
    final sql = _compileSql();
    final allBindings = _grammar.prepareBindings(_getAllBindings());

    try {
      final resultRows = await dbManager.getAll(sql, allBindings);
      final models = await _hydrate(resultRows);
      return models;
    } catch (e, s) {
      throw QueryException(
        sql: sql,
        bindings: allBindings,
        message: 'Failed to execute query: ${e.toString()}',
        originalError: e,
        stackTrace: s,
      );
    }
  }

  Future<int> update(Map<dynamic, dynamic> values) async {
    _applyScopes();

    if (values.isEmpty) {
      return 0;
    }

    final resolvedValues = values.map((key, value) {
      final colName = _resolveColumnNameForWrite(key);
      _assertIdentifier(colName, dotted: false, what: 'column name');
      return MapEntry(colName, value);
    });

    final sql = _grammar.compileUpdate(this as QueryBuilder, resolvedValues);
    final allBindings = _grammar.prepareBindings([
      ...resolvedValues.values,
      ..._whereBindings,
    ]);

    return await DatabaseManager().execute(table, sql, allBindings);
  }

  Future<int> delete() async {
    _applyScopes();
    final sql = _grammar.compileDelete(this as QueryBuilder);
    final bindings = _grammar.prepareBindings(_whereBindings);

    return await DatabaseManager().execute(table, sql, bindings);
  }

  /// Executes a raw INSERT into the database.
  ///
  /// WARNING: Bypasses the Model lifecycle (no events, automatic timestamps, or casts).
  /// Returns the ID of the inserted record (if supported by the driver, e.g., autoincrement).
  Future<int> insert(Map<dynamic, dynamic> values) async {
    if (values.isEmpty) {
      throw const InvalidQueryException('Insert values cannot be empty');
    }

    final resolvedValues = values.map((key, value) {
      final colName = _resolveColumnNameForWrite(key);
      _assertIdentifier(colName, dotted: false, what: 'column name');
      return MapEntry(colName, value);
    });

    return await DatabaseManager().insert(table, resolvedValues);
  }

  /// Executes a bulk INSERT into the database.
  ///
  /// WARNING: Bypasses the Model lifecycle (no events, automatic timestamps, or casts).
  /// Returns true if the operation was successful.
  Future<bool> insertAll(List<Map<dynamic, dynamic>> values) async {
    if (values.isEmpty) return true;

    final resolvedValues = values.map((map) {
      return map.map((key, value) {
        final colName = _resolveColumnNameForWrite(key);
        _assertIdentifier(colName, dotted: false, what: 'column name');
        return MapEntry(colName, value);
      });
    }).toList();

    final sortedKeys = resolvedValues.first.keys.toList()..sort();
    final expectedKeySet = sortedKeys.toSet();

    final bindings = <dynamic>[];
    for (final map in resolvedValues) {
      if (map.length != expectedKeySet.length ||
          !map.keys.every(expectedKeySet.contains)) {
        throw const InvalidQueryException(
          'All rows passed to insertAll() must contain the same columns.',
        );
      }
      for (final key in sortedKeys) {
        bindings.add(map[key]);
      }
    }

    final sql = _grammar.compileInsert(this as QueryBuilder, resolvedValues);
    final allBindings = _grammar.prepareBindings(bindings);

    final affected = await DatabaseManager().execute(table, sql, allBindings);
    return affected > 0;
  }

  /// Resolves eager loads by delegating to the Model's relation definition.
  ///
  /// Iterates through the result set [models] and matches related records in-memory
  /// or via secondary queries.
  Future<void> _eagerLoad(List<T> models) async {
    if (_eagerLoads.isEmpty || models.isEmpty) return;

    final rootScopes = <String, ScopeCallback?>{};
    final rootNested = <String, Map<String, ScopeCallback?>>{};
    final uniqueRoots = <String>{};

    _eagerLoads.forEach((path, scope) {
      final parts = path.split('.');
      final root = parts[0];
      final nestedPath = parts.length > 1 ? parts.sublist(1).join('.') : null;

      uniqueRoots.add(root);

      if (nestedPath == null) {
        rootScopes[root] = scope;
      } else {
        if (!rootNested.containsKey(root)) {
          rootNested[root] = {};
        }
        rootNested[root]![nestedPath] = scope;
      }
    });

    await Future.wait(
      uniqueRoots.map((relationName) async {
        final relation = models.first.getRelation(relationName);
        if (relation != null) {
          await relation.match(
            models,
            relationName,
            scope: rootScopes[relationName],
            nested: rootNested[relationName] ?? {},
          );
        }
      }),
    );
  }

  /// Maps raw DB rows to concrete Model instances.
  ///
  /// Handles lifecycle initialization:
  /// - Sets [Model.exists] to true.
  /// - Takes a snapshot for dirty checking ([Model.syncOriginal]).
  /// - Triggers eager loading.
  Future<List<T>> _hydrate(List<Map<String, dynamic>> rows) async {
    final models = <T>[];

    for (final row in rows) {
      final model = creator(row);
      model.exists = true;
      model.syncOriginal();
      models.add(model);
    }

    await _eagerLoad(models);
    return models;
  }
}
