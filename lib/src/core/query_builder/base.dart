part of '../query_builder.dart';

/// Shared state and core plumbing behind [QueryBuilder].
///
/// Holds every mutable clause buffer (wheres, joins, bindings...) plus the
/// helpers each concern mixin builds upon: column resolution, global scope
/// application, SQL compilation, eager-load bookkeeping and state cloning via
/// [cast]. Public getters expose a read-only view consumed by [Grammar].
///
/// Concrete behavior is composed by [QueryBuilder] through the thematic
/// mixins under `src/core/query_builder/`, mirroring the `concerns/` pattern
/// used by [Model].
abstract class _QueryBuilderBase<T extends Model> {
  final String table;

  /// This create empty instance of the model.
  /// Example : creator({}).newQuery()
  final T Function(Map<String, dynamic>) creator;

  /// Internal factory for empty instances (used during generic casting or hydration).
  final T Function() _instanceFactory;

  late final T _modelInstance;
  final List<Map<String, dynamic>> _whereClauses = [];
  final List<dynamic> _whereBindings = [];
  final List<String> _joinClauses = [];
  final Map<String, ScopeCallback?> _eagerLoads = {};
  List<dynamic> _selectColumns = ['*'];
  final List<String> _groupByColumns = [];
  final List<Map<String, dynamic>> _havingClauses = [];
  final List<dynamic> _havingBindings = [];
  final List<Map<String, dynamic>> _unionQueries = [];
  bool _isDistinct = false;
  final Map<String, ScopeCallback> _globalScopes = {};
  bool _ignoreGlobalScopes = false;
  bool _scopesApplied = false;
  int? _queryOffset;
  final List<String> _orderByClauses = [];

  /// Resolved sort specifications behind [_orderByClauses], tracked separately
  /// so `cursor()` can build keyset pagination predicates on stable sort keys.
  final List<({String column, String direction})> _orderBySpecs = [];
  int? _queryLimit;

  /// Validates [table] immediately to prevent identifier injection attacks.
  _QueryBuilderBase(this.table, this.creator, {T Function()? instanceFactory})
    : _instanceFactory =
          instanceFactory ?? (() => creator(const {}).newInstance() as T) {
    _assertIdentifier(table, dotted: false, what: 'table name');
    _modelInstance = _instanceFactory();
  }

  /// Helper to access the current database grammar.
  Grammar get _grammar => DatabaseManager().db.grammar;

  List<Map<String, dynamic>> get wheres => _whereClauses;
  List<dynamic> get columns => _selectColumns;
  List<String> get joins => _joinClauses;
  List<String> get groups => _groupByColumns;
  List<Map<String, dynamic>> get havings => _havingClauses;
  List<Map<String, dynamic>> get unions => _unionQueries;
  bool get distinctValue => _isDistinct;
  String? get orders =>
      _orderByClauses.isEmpty ? null : _orderByClauses.join(', ');
  int? get limitValue => _queryLimit;
  int? get offsetValue => _queryOffset;

  /// Returns the raw SQL string compiled from current state.
  String toSql() {
    _applyScopes();
    return _compileSql();
  }

  // ---------------------------------------------------------------------------
  // GLOBAL SCOPES
  // ---------------------------------------------------------------------------

  QueryBuilder<T> withGlobalScope(String name, ScopeCallback scope) {
    _globalScopes[name] = scope;
    return this as QueryBuilder<T>;
  }

  QueryBuilder<T> withoutGlobalScopes() {
    _ignoreGlobalScopes = true;
    return this as QueryBuilder<T>;
  }

  QueryBuilder<T> withoutGlobalScope(String name) {
    _globalScopes.remove(name);
    return this as QueryBuilder<T>;
  }

  void _applyScopes() {
    if (_ignoreGlobalScopes || _scopesApplied) return;

    _globalScopes.forEach((name, scope) {
      scope(this as QueryBuilder);
    });

    _scopesApplied = true;
  }

  // ---------------------------------------------------------------------------
  // COLUMN RESOLUTION
  // ---------------------------------------------------------------------------
  String _resolveColumnNameForWrite(dynamic column) {
    if (column is WhereCondition) {
      throw ArgumentError(
        'You passed a WhereCondition to a method expecting a Column or String name. '
        'Did you mean to use the column directly (e.g. User.schema.field)?',
      );
    }
    if (column is Column) {
      return column.name ?? column.toString();
    }
    return column.toString();
  }

  String _resolveColumnName(dynamic column) {
    if (column is WhereCondition) {
      throw ArgumentError(
        'You passed a WhereCondition to a method expecting a Column or String name. '
        'Did you mean to use the column directly (e.g. User.schema.field)?',
      );
    }
    if (column is Column) {
      final name = column.name ?? _resolveDefaultColumnName(column);

      if (!name.contains('.') && !name.contains('(')) {
        return '$table.$name';
      }
      return name;
    }
    return column.toString();
  }

  String _resolveDefaultColumnName(Column column) {
    if (column is IdColumn) {
      return _modelInstance.primaryKey;
    } else if (column is CreatedAtColumn) {
      if (_modelInstance is HasTimestamps) {
        return (_modelInstance as HasTimestamps).createdAtColumn;
      }
      return 'created_at';
    } else if (column is UpdatedAtColumn) {
      if (_modelInstance is HasTimestamps) {
        return (_modelInstance as HasTimestamps).updatedAtColumn;
      }
      return 'updated_at';
    } else if (column is DeletedAtColumn) {
      return 'deleted_at';
    }
    return '';
  }

  // ---------------------------------------------------------------------------
  // CLONING & COMPILATION
  // ---------------------------------------------------------------------------

  /// Transitions the builder to a new Model type [U] while preserving query constraints.
  ///
  /// Used when query logic (like a generic scope or mixin) needs to operate on a subclass
  /// or a different entity that shares the same table/structure.
  QueryBuilder<U> cast<U extends Model>(
    U Function(Map<String, dynamic>) newCreator, {
    U Function()? instanceFactory,
  }) {
    final qb = QueryBuilder<U>(
      table,
      newCreator,
      instanceFactory: instanceFactory,
    );

    qb._selectColumns = List<dynamic>.from(_selectColumns);
    qb._whereClauses.addAll(_whereClauses);
    qb._whereBindings.addAll(_whereBindings);
    qb._joinClauses.addAll(_joinClauses);
    qb._eagerLoads.addAll(_eagerLoads);
    qb._groupByColumns.addAll(_groupByColumns);
    qb._havingClauses.addAll(_havingClauses);
    qb._havingBindings.addAll(_havingBindings);
    qb._unionQueries.addAll(_unionQueries);
    qb._globalScopes.addAll(_globalScopes);
    qb._ignoreGlobalScopes = _ignoreGlobalScopes;
    qb._scopesApplied = _scopesApplied;
    qb._orderByClauses.addAll(_orderByClauses);
    qb._orderBySpecs.addAll(_orderBySpecs);
    qb._queryLimit = _queryLimit;
    qb._queryOffset = _queryOffset;
    qb._isDistinct = _isDistinct;

    return qb;
  }

  /// Assembles the SQL string.
  ///
  /// Note: bindings remain separate to be passed to the driver's prepared statement.
  String _compileSql() {
    return _grammar.compileSelect(this as QueryBuilder);
  }

  /// Recursively collects bindings from this query and all attached unions.
  List<dynamic> _getAllBindings() {
    final bindings = [..._whereBindings, ..._havingBindings];
    for (final union in _unionQueries) {
      final query = union['query'] as QueryBuilder;
      bindings.addAll(query._getAllBindings());
    }
    return bindings;
  }
}
