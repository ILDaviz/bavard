part of '../query_builder.dart';

/// Debugging helpers that render the compiled SQL with inlined bindings.
mixin _DumpsRawSql<T extends Model> on _QueryBuilderBase<T> {
  String toRawSql() {
    _applyScopes();
    final sql = _compileSql();
    final allBindings = _grammar.prepareBindings(_getAllBindings());

    int index = 0;
    final result = StringBuffer();
    bool inString = false;
    String? quoteChar;

    for (int i = 0; i < sql.length; i++) {
      final char = sql[i];

      // Handle SQL string/identifier literals (`''` / `""` doubled quotes)
      // to avoid replacing '?' inside them.
      if (char == "'" || char == '"') {
        if (!inString) {
          inString = true;
          quoteChar = char;
          result.write(char);
        } else if (char == quoteChar) {
          if (i + 1 < sql.length && sql[i + 1] == quoteChar) {
            // Escaped doubled quote inside literal
            result.write(char);
            result.write(sql[++i]);
          } else {
            inString = false;
            quoteChar = null;
            result.write(char);
          }
        } else {
          result.write(char);
        }
      } else if (char == '?' && !inString) {
        if (index < allBindings.length) {
          result.write(_formatValueForDebug(allBindings[index++]));
        } else {
          result.write('?');
        }
      } else {
        result.write(char);
      }
    }
    return result.toString();
  }

  String _formatValueForDebug(dynamic value) {
    if (value == null) return 'NULL';
    if (value is num) return value.toString();
    if (value is bool) return _grammar.formatBoolForDebug(value);
    if (value is DateTime) return "'${value.toIso8601String()}'";
    return "'${value.toString().replaceAll("'", "''")}'";
  }

  QueryBuilder<T> printRawSql() {
    print('\x1B[35m[RAW SQL]\x1B[0m ${toRawSql()}');
    return this as QueryBuilder<T>;
  }

  QueryBuilder<T> printQueryAndBindings() {
    _applyScopes();
    print('\x1B[34m[QUERY]\x1B[0m ${_compileSql()}');
    print('\x1B[33m[BINDINGS]\x1B[0m ${_getAllBindings()}');
    return this as QueryBuilder<T>;
  }

  void printAndDieRawSql() {
    printRawSql();
    throw Exception('🛑 DIE PRINT RAW SQL EXECUTED');
  }
}
