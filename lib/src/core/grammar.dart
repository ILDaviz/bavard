import '../schema/blueprint.dart';
import 'exceptions.dart';
import 'query_builder.dart';

class RawExpression {
  final String value;
  const RawExpression(this.value);
  @override
  String toString() => value;
}

abstract class Grammar {
  /// Compiles a SELECT query into a SQL string.
  String compileSelect(QueryBuilder query);

  /// Compiles an INSERT query into a SQL string.
  String compileInsert(QueryBuilder query, List<Map<String, dynamic>> values);

  /// Compiles an UPDATE query into a SQL string.
  String compileUpdate(QueryBuilder query, Map<String, dynamic> values);

  /// Compiles a DELETE query into a SQL string.
  String compileDelete(QueryBuilder query);

  /// Compiles a CREATE TABLE statement. (Migration tool)
  String compileCreateTable(Blueprint blueprint);

  /// Compiles a DROP TABLE statement. (Migration tool)
  String compileDropTable(String table);

  /// Compiles the index/constraint creation statements for a blueprint. (Migration tool)
  List<String> compileIndexes(Blueprint blueprint);

  /// Compiles the statements to add columns to an existing table. (Migration tool)
  List<String> compileAdd(Blueprint blueprint);

  /// Compiles the statements to change columns in an existing table. (Migration tool)
  List<String> compileChange(Blueprint blueprint);

  /// Compiles the statements to drop columns from an existing table. (Migration tool)
  List<String> compileDropColumn(Blueprint blueprint);

  /// Compiles the statements to rename a column. (Migration tool)
  List<String> compileRenameColumn(Blueprint blueprint);

  /// Compiles the statements to drop an index. (Migration tool)
  List<String> compileDropIndex(Blueprint blueprint);

  /// Compiles the statements to drop a foreign key constraint. (Migration tool)
  List<String> compileDropForeign(Blueprint blueprint);

  /// Compiles statements to add UNIQUE constraints/indexes on an existing table.
  List<String> compileAddUnique(Blueprint blueprint) => const [];

  /// Compiles statements to add foreign key constraints on an existing table.
  List<String> compileAddForeign(Blueprint blueprint) => const [];

  static const Set<String> _allowedForeignKeyActions = {
    'CASCADE',
    'SET NULL',
    'SET DEFAULT',
    'RESTRICT',
    'NO ACTION',
  };

  /// Validates a foreign key ON DELETE / ON UPDATE referential action.
  String validateForeignKeyAction(String action) {
    final normalized = action.trim().toUpperCase().replaceAll(
      RegExp(r'\s+'),
      ' ',
    );
    if (!_allowedForeignKeyActions.contains(normalized)) {
      throw InvalidQueryException('Invalid foreign key action: $action');
    }
    return action.trim();
  }

  /// Wraps a value (table or column name) in quotes.
  String wrap(String value);

  /// Wraps an array of values.
  List<String> wrapArray(List<String> values) => values.map(wrap).toList();

  /// Returns a parameter placeholder.
  String parameter(dynamic value);

  /// Normalizes bindings for the specific database driver.
  List<dynamic> prepareBindings(List<dynamic> bindings);

  /// Formats a boolean value for debug SQL output.
  String formatBoolForDebug(bool value) => value ? '1' : '0';

  /// Concatenates components of a SELECT query.
  String concatenate(List<String> components) {
    return components.where((component) => component.isNotEmpty).join(' ');
  }

  /// Compiles components for a SELECT query.
  /// Subclasses can override this to change the order or components.
  List<String> compileComponents(QueryBuilder query) {
    return [
      'SELECT',
      if (query.distinctValue) 'DISTINCT',
      compileColumns(query, query.columns),
      'FROM',
      wrap(query.table),
      ...compileJoins(query, query.joins),
      compileWheres(query),
      compileGroups(query, query.groups),
      compileHavings(query),
      compileUnions(query),
      compileOrders(query, query.orders),
      compileLimit(query, query.limitValue),
      compileOffset(query, query.offsetValue),
    ];
  }

  String compileUnions(QueryBuilder query) {
    if (query.unions.isEmpty) return '';

    return query.unions
        .map((union) {
          final type = union['type'];
          final childQuery = union['query'] as QueryBuilder;
          final sql = childQuery.toSql();
          return '$type $sql';
        })
        .join(' ');
  }

  String compileColumns(QueryBuilder query, List<dynamic> columns) {
    final needsPrefixing = query.joins.isNotEmpty;

    return columns
        .map((column) {
          if (column is RawExpression) return column.value;

          final colStr = column.toString();
          if (colStr == '*') return '${wrap(query.table)}.*';

          if (colStr.toLowerCase().contains(' as ')) {
            final parts = colStr.split(
              RegExp(r'\s+as\s+', caseSensitive: false),
            );
            if (parts.length == 2) {
              final lhs = parts[0].trim();
              final rhs = parts[1].trim();
              final compiledLhs = lhs.contains('(') ? lhs : wrap(lhs);
              return '$compiledLhs AS ${wrap(rhs)}';
            }
          }

          if (colStr.contains('(')) {
            return colStr;
          }

          if (needsPrefixing &&
              !colStr.contains('.') &&
              !colStr.contains('(')) {
            return wrap('${query.table}.$colStr');
          }

          return wrap(colStr);
        })
        .join(', ');
  }

  List<String> compileJoins(QueryBuilder query, List<String> joins) {
    return joins;
  }

  String compileWheres(QueryBuilder query) {
    if (query.wheres.isEmpty) return '';

    final sql = query.wheres
        .map((where) {
          final boolean = where['type'];
          final querySql = where['sql'];
          return '$boolean $querySql';
        })
        .join(' ');

    return 'WHERE ${sql.replaceFirst(RegExp(r'^(AND|OR)\s+'), '')}';
  }

  String compileGroups(QueryBuilder query, List<String> groups) {
    if (groups.isEmpty) return '';
    return 'GROUP BY ${groups.map(wrap).join(', ')}';
  }

  String compileHavings(QueryBuilder query) {
    if (query.havings.isEmpty) return '';

    final sql = query.havings
        .map((having) {
          final boolean = having['type'];
          final querySql = having['sql'];
          return '$boolean $querySql';
        })
        .join(' ');

    return 'HAVING ${sql.replaceFirst(RegExp(r'^(AND|OR)\s+'), '')}';
  }

  String compileOrders(QueryBuilder query, String? orderBy) {
    if (orderBy == null) return '';
    return 'ORDER BY $orderBy';
  }

  String compileLimit(QueryBuilder query, int? limit) {
    if (limit == null) return '';
    return 'LIMIT $limit';
  }

  String compileOffset(QueryBuilder query, int? offset) {
    if (offset == null) return '';
    return 'OFFSET $offset';
  }
}
