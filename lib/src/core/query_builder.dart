import 'dart:async';

import '../schema/columns.dart';
import 'concerns/has_timestamps.dart';
import 'database_manager.dart';
import 'exceptions.dart';
import 'grammar.dart';
import 'model.dart';

part 'query_builder/aggregate_queries.dart';
part 'query_builder/base.dart';
part 'query_builder/dumps_query.dart';
part 'query_builder/executes_queries.dart';
part 'query_builder/having_clauses.dart';
part 'query_builder/identifiers.dart';
part 'query_builder/join_clauses.dart';
part 'query_builder/select_clauses.dart';
part 'query_builder/streams_results.dart';
part 'query_builder/union_clauses.dart';
part 'query_builder/where_clauses.dart';

typedef ScopeCallback = void Function(QueryBuilder builder);

/// Fluent interface for constructing type-safe SQL queries and hydrating results into [Model] instances.
///
/// Abstracts raw SQL generation, manages parameter binding for security (SQL injection prevention),
/// and handles the object lifecycle (hydration, dirty checking initialization) and eager loading.
///
/// The implementation is composed from private thematic part mixins under
/// `src/core/query_builder/`, mirroring the `concerns/` pattern used by [Model]:
/// - Where clauses: conditions, groups, IN/BETWEEN, EXISTS, raw fragments.
/// - Having clauses: GROUP BY and HAVING clauses.
/// - Join clauses: JOIN clauses and eager-load queueing (`withRelations`).
/// - Select clauses: projection, ordering, limits and DISTINCT.
/// - Union clauses: UNION/INTERSECT/EXCEPT compound queries.
/// - Aggregate queries: COUNT/SUM/AVG/MAX/MIN and existence checks.
/// - Query execution: get/first/find plus UPDATE/DELETE/INSERT and hydration.
/// - Result streaming: reactive `watch` and keyset-paginated `cursor`.
/// - Query dumping: raw SQL debugging output.
class QueryBuilder<T extends Model> extends _QueryBuilderBase<T>
    with
        _WhereClauses<T>,
        _HavingClauses<T>,
        _JoinClauses<T>,
        _SelectClauses<T>,
        _UnionClauses<T>,
        _AggregateQueries<T>,
        _ExecutesQueries<T>,
        _StreamsResults<T>,
        _DumpsRawSql<T> {
  /// Validates [table] immediately to prevent identifier injection attacks.
  QueryBuilder(super.table, super.creator, {super.instanceFactory});
}
