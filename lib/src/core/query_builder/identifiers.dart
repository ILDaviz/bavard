part of '../query_builder.dart';

/// Strict identifier patterns guarding against SQL injection in identifiers
/// (tables, columns), which cannot be parameterized.
final RegExp _tableIdentifier = RegExp(r'^[A-Za-z_][A-Za-z0-9_]*$');

final RegExp _dottedIdentifier = RegExp(
  r'^[A-Za-z_][A-Za-z0-9_]*(\.[A-Za-z_][A-Za-z0-9_]*)*$',
);

/// Whitelisted aggregate expression pattern for HAVING / SELECT clauses
/// (e.g., `COUNT(*)`, `SUM(total)`, `COUNT(DISTINCT users.id)`).
final RegExp _allowedAggregateExpr = RegExp(
  r'^(COUNT|SUM|AVG|MIN|MAX)\(\s*(DISTINCT\s+)?(\*|[A-Za-z_][A-Za-z0-9_]*(\.[A-Za-z_][A-Za-z0-9_]*)*)\s*\)$',
  caseSensitive: false,
);

/// Whitelisted wildcard / numeric select tokens (e.g., `*`, `users.*`, `1`).
final RegExp _selectWildcardOrLiteral = RegExp(
  r'^(\*|[A-Za-z_][A-Za-z0-9_]*\.\*|[0-9]+)$',
);

/// Allowed boolean combinators for WHERE and HAVING clauses.
const Set<String> _allowedBooleans = {'AND', 'OR'};

/// Normalizes and validates a boolean combinator (`AND` / `OR`).
String _normalizeBoolean(String boolean) {
  final normalized = boolean.trim().toUpperCase();
  if (!_allowedBooleans.contains(normalized)) {
    throw InvalidQueryException('Invalid boolean operator: $boolean');
  }
  return normalized;
}

/// Validates a single SELECT expression (identifier, `table.*`, `*`, literal
/// integer like `1`, or whitelisted aggregate, with optional `AS alias`).
void _assertSelectItem(String item) {
  final trimmed = item.trim();
  if (trimmed.isEmpty) {
    throw InvalidQueryException('Invalid select column: $item');
  }

  final aliasSplit = trimmed.split(RegExp(r'\s+as\s+', caseSensitive: false));
  if (aliasSplit.length > 2) {
    throw InvalidQueryException('Invalid select column: $item');
  }

  final expr = aliasSplit[0].trim();
  if (aliasSplit.length == 2) {
    final alias = aliasSplit[1].trim();
    _assertIdentifier(alias, dotted: false, what: 'select alias');
  }

  if (_selectWildcardOrLiteral.hasMatch(expr) ||
      _dottedIdentifier.hasMatch(expr) ||
      _allowedAggregateExpr.hasMatch(expr)) {
    return;
  }

  throw InvalidQueryException('Invalid select column: $item');
}

/// Operators accepted in WHERE value comparisons (logic-injection whitelist).
///
/// Includes the compound operators handled by dedicated branches in
/// `where()`: IN/NOT IN require a List value, BETWEEN requires a
/// [min, max] pair. Column-to-column comparisons use [_allowedColumnOps]
/// instead.
const Set<String> _allowedWhereOps = {
  '=',
  '!=',
  '<>',
  '>',
  '<',
  '>=',
  '<=',
  'LIKE',
  'NOT LIKE',
  'IN',
  'NOT IN',
  'BETWEEN',
};

/// Operators accepted in column-to-column comparisons (`whereColumn`).
///
/// Compound operators (IN, BETWEEN) are excluded on purpose: they require
/// value lists and have no column-to-column semantics.
const Set<String> _allowedColumnOps = {'=', '!=', '<>', '>', '<', '>=', '<='};

/// Operators accepted in JOIN ... ON clauses.
const Set<String> _allowedJoinOps = {'=', '!=', '<>', '>', '<', '>=', '<='};

/// Operators accepted in HAVING clauses.
const Set<String> _allowedHavingOps = {'=', '!=', '<>', '>', '<', '>=', '<='};

/// Normalizes an operator (trim + uppercase) for whitelist comparison.
String _normalizeOperator(String op) => op.trim().toUpperCase();

/// Security Check: Ensures identifiers (tables, columns) match a strict regex.
///
/// Necessary because identifiers cannot be parameterized in SQL, making them
/// vulnerable to injection if not sanitized.
void _assertIdentifier(String v, {required bool dotted, required String what}) {
  final ok = dotted
      ? _dottedIdentifier.hasMatch(v)
      : _tableIdentifier.hasMatch(v);
  if (!ok) {
    throw InvalidQueryException('Invalid $what: $v');
  }
}
