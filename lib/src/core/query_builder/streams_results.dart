part of '../query_builder.dart';

/// Reactive and lazy result streaming (`watch` and `cursor`).
mixin _StreamsResults<T extends Model> on _QueryBuilderBase<T> {
  /// Satisfied by query execution once the mixins are composed into
  /// [QueryBuilder]; declared abstract so this mixin can re-run the query.
  Future<List<T>> get();

  /// Returns a reactive stream that emits updated results when the table changes.
  ///
  /// Essential for Flutter reactive UIs (StreamBuilder).
  Stream<List<T>> watch() {
    _applyScopes();
    final manager = DatabaseManager();
    StreamSubscription<String>? subscription;
    var latestGeneration = 0;

    late final StreamController<List<T>> controller;

    Future<void> fetchAndEmit() async {
      final generation = ++latestGeneration;
      try {
        final data = await get();
        if (!controller.isClosed && generation == latestGeneration) {
          controller.add(data);
        }
      } catch (e, s) {
        if (!controller.isClosed && generation == latestGeneration) {
          controller.addError(e, s);
        }
      }
    }

    controller = StreamController<List<T>>(
      onListen: () {
        subscription = manager.tableChanges.where((t) => t == table).listen((
          _,
        ) {
          fetchAndEmit();
        });
        fetchAndEmit();
      },
      onCancel: () async {
        await subscription?.cancel();
        subscription = null;
        if (!controller.isClosed) {
          await controller.close();
        }
      },
    );

    return controller.stream;
  }

  /// Lazily streams results in chunks to minimize memory usage for large datasets.
  ///
  /// Uses **keyset pagination** to fetch [batchSize] records at a time: after the
  /// first batch, every subsequent query resumes strictly after the last row
  /// already yielded, via a `(key > last) OR (key = last AND id > lastId)`
  /// predicate. Unlike offset pagination this stays O(1) per batch on indexed
  /// keys (no repeated table scan) and never skips or duplicates rows when rows
  /// are inserted or deleted while streaming.
  ///
  /// Ordering is always deterministic: any `orderBy` clauses on the query are
  /// kept and the primary key is appended as a tiebreaker; without an explicit
  /// `orderBy`, results stream in ascending primary key order.
  ///
  /// An `offset` set on the query is honored for the first batch only, after
  /// which iteration continues by keyset. A `limit` set on the query caps the
  /// total number of yielded models.
  ///
  /// Note: when an explicit `orderBy` targets a nullable column, rows holding
  /// `NULL` in it cannot be ordered reliably across batches — prefer a
  /// non-nullable sort key.
  ///
  /// Example:
  /// ```dart
  /// await for (final user in User().query().cursor(batchSize: 50)) {
  ///   print(user.name);
  /// }
  /// ```
  Stream<T> cursor({int batchSize = 100}) async* {
    if (batchSize <= 0) {
      throw ArgumentError.value(
        batchSize,
        'batchSize',
        'Must be greater than 0',
      );
    }

    final primaryKey = _modelInstance.primaryKey;
    final pkColumn = _joinClauses.isNotEmpty && !primaryKey.contains('.')
        ? '$table.$primaryKey'
        : primaryKey;
    final pkWrapped = _grammar.wrap(pkColumn);

    // Deterministic ordering: all user sort columns plus the primary key as a
    // final ascending tiebreaker to guarantee a total, stable order.
    final sortSpecs = <({String column, String direction})>[
      ..._orderBySpecs,
      (column: pkColumn, direction: 'ASC'),
    ];
    final orderClauses = <String>[..._orderByClauses, '$pkWrapped ASC'];

    // Composite cursor position aligned with [sortSpecs].
    List<dynamic>? cursorPosition;
    var isFirstBatch = true;
    int? remaining = _queryLimit;

    while (remaining == null || remaining > 0) {
      final fetchSize = remaining != null && remaining < batchSize
          ? remaining
          : batchSize;

      // Create a fresh clone for each batch to ensure isolation.
      final batchQuery = cast<T>(creator, instanceFactory: _instanceFactory);
      batchQuery._orderByClauses
        ..clear()
        ..addAll(orderClauses);
      batchQuery.limit(fetchSize);

      if (isFirstBatch) {
        isFirstBatch = false;
        // The initial offset is inherited from the clone; honor it once.
      } else {
        // Keyset position replaces the offset: keeping it would re-skip rows
        // on every batch (and can loop forever on stable result sets).
        batchQuery._queryOffset = null;

        if (cursorPosition != null) {
          _applyKeysetPredicate(
            batchQuery,
            sortSpecs: sortSpecs,
            position: cursorPosition,
          );
        }
      }

      final batch = await batchQuery.get();

      if (batch.isEmpty) {
        break;
      }

      for (final model in batch) {
        yield model;
      }

      if (remaining != null) {
        remaining -= batch.length;
        if (remaining <= 0) break;
      }

      if (batch.length < fetchSize) {
        break;
      }

      final last = batch.last;
      cursorPosition = sortSpecs.map((spec) {
        final attrName = spec.column.split('.').last;
        return last.attributes[attrName];
      }).toList();
    }
  }

  /// Adds the lexicographic keyset predicate resuming strictly after [position]:
  /// for `[c0, c1, ...]`, generates `(c0 OP0 p0) OR (c0 = p0 AND (c1 OP1 p1 ...))`.
  void _applyKeysetPredicate(
    QueryBuilder<T> batchQuery, {
    required List<({String column, String direction})> sortSpecs,
    required List<dynamic> position,
  }) {
    void buildLevel(QueryBuilder<T> q, int index) {
      final spec = sortSpecs[index];
      final value = position[index];
      final op = spec.direction == 'DESC' ? '<' : '>';

      q.where(spec.column, value, op);

      if (index + 1 < sortSpecs.length) {
        q.orWhereGroup((nested) {
          nested.where(spec.column, value, '=');
          if (index + 2 == sortSpecs.length) {
            final lastSpec = sortSpecs[index + 1];
            final lastOp = lastSpec.direction == 'DESC' ? '<' : '>';
            nested.where(lastSpec.column, position[index + 1], lastOp);
          } else {
            nested.whereGroup((deeper) => buildLevel(deeper, index + 1));
          }
        });
      }
    }

    batchQuery.whereGroup((q) => buildLevel(q, 0));
  }
}
