part of '../query_builder.dart';

/// Compound queries: UNION, UNION ALL, INTERSECT and EXCEPT.
mixin _UnionClauses<T extends Model> on _QueryBuilderBase<T> {
  /// Combines the result with another query using UNION.
  QueryBuilder<T> union(QueryBuilder query) {
    _unionQueries.add({'type': 'UNION', 'query': query});
    return this as QueryBuilder<T>;
  }

  /// Combines the result with another query using UNION ALL.
  QueryBuilder<T> unionAll(QueryBuilder query) {
    _unionQueries.add({'type': 'UNION ALL', 'query': query});
    return this as QueryBuilder<T>;
  }

  /// Combines the result with another query using INTERSECT.
  QueryBuilder<T> intersect(QueryBuilder query) {
    _unionQueries.add({'type': 'INTERSECT', 'query': query});
    return this as QueryBuilder<T>;
  }

  /// Combines the result with another query using EXCEPT.
  QueryBuilder<T> except(QueryBuilder query) {
    _unionQueries.add({'type': 'EXCEPT', 'query': query});
    return this as QueryBuilder<T>;
  }
}
