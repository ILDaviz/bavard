import '../model.dart';
import '../query_builder.dart';

/// Implements the "Soft Delete" pattern using a `deleted_at` timestamp.
///
/// Modifies the model's behavior so that "deletion" updates a timestamp rather
/// than removing the row. Automatically filters out these rows from standard queries.
mixin HasSoftDeletes on Model {
  bool get trashed => attributes['deleted_at'] != null;

  DateTime? get deletedAt => getAttribute<DateTime>('deleted_at');
  set deletedAt(DateTime? value) => setAttribute('deleted_at', value);

  @override
  void registerGlobalScopes(QueryBuilder<Model> builder) {
    super.registerGlobalScopes(builder);

    builder.withGlobalScope('soft_delete', (b) {
      b.whereNull('$table.deleted_at');
    });
  }

  /// Bypasses the default soft-delete scope to retrieve all records (active + deleted).
  QueryBuilder<Model> withTrashed() {
    return newQuery().withoutGlobalScope('soft_delete');
  }

  /// Scopes the query to retrieve **only** soft-deleted records.
  QueryBuilder<Model> onlyTrashed() {
    return newQuery()
        .withoutGlobalScope('soft_delete')
        .whereNotNull('$table.deleted_at');
  }

  /// Overrides physical deletion to perform an `UPDATE` operation.
  ///
  /// Sets `deleted_at` to the current time instead of removing the row.
  /// Maintains standard lifecycle hooks ([onDeleting] / [onDeleted]).
  @override
  Future<void> delete() async {
    if (id != null && await onDeleting()) {
      setAttribute('deleted_at', DateTime.now());

      await save();
      await onDeleted();
    }
  }

  /// Reverses a soft-delete by resetting `deleted_at` to null.
  ///
  /// Bypasses the `soft_delete` global scope so the trashed row can actually
  /// be matched and updated in the database.
  Future<void> restore() async {
    if (id == null) return;
    setAttribute('deleted_at', null);

    if (!await onSaving()) return;

    final dataToSave = dehydrateAttributes();
    final dirtyAttributes = <String, dynamic>{};
    dataToSave.forEach((key, value) {
      if (key != primaryKey && value != original[key]) {
        dirtyAttributes[key] = value;
      }
    });

    if (dirtyAttributes.isEmpty) {
      return;
    }

    await newQuery()
        .withoutGlobalScope('soft_delete')
        .where(primaryKey, id)
        .update(dirtyAttributes);

    await refresh();
    await onSaved();
  }

  /// Permanently removes the record from the database (SQL DELETE).
  ///
  /// **Warning:** Data loss is irreversible.
  /// Still triggers standard [onDeleting] and [onDeleted] hooks for consistency.
  Future<void> forceDelete() async {
    if (id != null && await onDeleting()) {
      await newQuery().withoutGlobalScopes().where(primaryKey, id).delete();
      await onDeleted();
    }
  }
}
