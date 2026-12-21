part of '../query_builder.dart';

/// JOIN clauses and eager-load relationship queueing.
mixin _JoinClauses<T extends Model> on _QueryBuilderBase<T> {
  QueryBuilder<T> join(
    String table,
    dynamic one,
    String operator,
    dynamic two,
  ) {
    _assertIdentifier(table, dotted: false, what: 'join table name');
    final targetOne = _resolveColumnName(one);
    final targetTwo = _resolveColumnName(two);

    _assertIdentifier(targetOne, dotted: true, what: 'join lhs');
    _assertIdentifier(targetTwo, dotted: true, what: 'join rhs');

    final op = _normalizeOperator(operator);
    if (!_allowedJoinOps.contains(op)) {
      throw InvalidQueryException('Invalid operator for join: $operator');
    }

    _joinClauses.add(
      'JOIN ${_grammar.wrap(table)} ON ${_grammar.wrap(targetOne)} $op ${_grammar.wrap(targetTwo)}',
    );
    return this as QueryBuilder<T>;
  }

  /// Adds a LEFT JOIN clause.
  QueryBuilder<T> leftJoin(
    String table,
    dynamic one,
    String operator,
    dynamic two,
  ) {
    _assertIdentifier(table, dotted: false, what: 'join table name');
    final targetOne = _resolveColumnName(one);
    final targetTwo = _resolveColumnName(two);

    _assertIdentifier(targetOne, dotted: true, what: 'join lhs');
    _assertIdentifier(targetTwo, dotted: true, what: 'join rhs');

    final op = _normalizeOperator(operator);
    if (!_allowedJoinOps.contains(op)) {
      throw InvalidQueryException('Invalid operator for join: $operator');
    }

    _joinClauses.add(
      'LEFT JOIN ${_grammar.wrap(table)} ON ${_grammar.wrap(targetOne)} $op ${_grammar.wrap(targetTwo)}',
    );
    return this as QueryBuilder<T>;
  }

  /// Adds a RIGHT JOIN clause.
  QueryBuilder<T> rightJoin(
    String table,
    dynamic one,
    String operator,
    dynamic two,
  ) {
    _assertIdentifier(table, dotted: false, what: 'join table name');
    final targetOne = _resolveColumnName(one);
    final targetTwo = _resolveColumnName(two);

    _assertIdentifier(targetOne, dotted: true, what: 'join lhs');
    _assertIdentifier(targetTwo, dotted: true, what: 'join rhs');

    final op = _normalizeOperator(operator);
    if (!_allowedJoinOps.contains(op)) {
      throw InvalidQueryException('Invalid operator for join: $operator');
    }

    _joinClauses.add(
      'RIGHT JOIN ${_grammar.wrap(table)} ON ${_grammar.wrap(targetOne)} $op ${_grammar.wrap(targetTwo)}',
    );
    return this as QueryBuilder<T>;
  }

  /// Queues relationships for eager loading after the main query execution.
  ///
  /// Critical for performance optimization (mitigates N+1 queries).
  ///
  /// Accepts:
  /// - `List<String>`: `['posts', 'posts.comments']`
  /// - `Map<String, ScopeCallback>`: `{'posts': (q) => q.where('active', 1)}`
  QueryBuilder<T> withRelations(dynamic relations) {
    if (relations is List) {
      for (final relation in relations) {
        _eagerLoads[relation.toString()] = null;
      }
    } else if (relations is Map) {
      relations.forEach((key, value) {
        if (value is ScopeCallback) {
          _eagerLoads[key.toString()] = value;
        } else if (value == null) {
          _eagerLoads[key.toString()] = null;
        } else {
          throw ArgumentError('Invalid scope callback for relation $key');
        }
      });
    } else {
      throw ArgumentError('withRelations expects a List or Map.');
    }
    return this as QueryBuilder<T>;
  }
}
