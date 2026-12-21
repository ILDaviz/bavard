part of '../query_builder.dart';

/// Projection (SELECT), ordering, limiting and DISTINCT control.
mixin _SelectClauses<T extends Model> on _QueryBuilderBase<T> {
  QueryBuilder<T> select(List<dynamic> columns) {
    _selectColumns = columns.map<dynamic>(_resolveColumnName).toList();
    return this as QueryBuilder<T>;
  }

  /// Adds aggregate columns to the selection without replacing existing columns.
  ///
  /// Convenience method for adding COUNT, SUM, etc. to the query.
  QueryBuilder<T> selectRaw(String expression) {
    if (_selectColumns.length == 1 && _selectColumns.first == '*') {
      _selectColumns = [RawExpression(expression)];
    } else {
      _selectColumns.add(RawExpression(expression));
    }
    return this as QueryBuilder<T>;
  }

  QueryBuilder<T> orderBy(dynamic column, {String direction = 'ASC'}) {
    final targetColumn = _resolveColumnName(column);
    _assertIdentifier(targetColumn, dotted: true, what: 'orderBy column');

    final dirUpper = direction.toUpperCase();
    if (dirUpper != 'ASC' && dirUpper != 'DESC') {
      throw InvalidQueryException('Invalid direction for orderBy: $direction');
    }

    _orderByColumn = targetColumn;
    _orderByDirection = dirUpper;
    _orderBySql = '${_grammar.wrap(targetColumn)} $dirUpper';
    return this as QueryBuilder<T>;
  }

  QueryBuilder<T> limit(int limit) {
    _queryLimit = limit;
    return this as QueryBuilder<T>;
  }

  QueryBuilder<T> offset(int offset) {
    _queryOffset = offset;
    return this as QueryBuilder<T>;
  }

  /// Forces the query to return distinct results.
  QueryBuilder<T> distinct() {
    _isDistinct = true;
    return this as QueryBuilder<T>;
  }
}
