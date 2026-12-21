# Changelog

All notable changes to this project will be documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/),
and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [0.1.1] - 2026-12-21

### Fixed

- `HasCasts.getAttribute<DateTime>()` now falls back to `DateTime.tryParse()`
  when the raw attribute is an ISO-8601 `String` and no explicit `datetime`
  cast or schema column was declared (fixing `HasSoftDeletes.deletedAt`,
  `HasTimestamps.createdAt`/`updatedAt`, and `date()` on models without
  explicit timestamp casts).
- Fixed missing `as Task?` cast in `example/shared_test_suite` soft-delete
  integration test.

## [0.1.0] - 2026-12-21

### Added

- Eloquent-style fluent query builder with SQLite, PostgreSQL and PowerSync
  support, relationships (including polymorphic), soft deletes, timestamps,
  casts, global scopes, reactive `watch()` streams and runtime migrations.
- **Generated `getRelation` dispatch**: models annotated with `@fillable` now get a
  `getRelation` override generated from the signature of every public method or
  getter returning a `Relation` subtype. Eager loading works without manual
  registration; the runtime-first manual override remains fully supported (and
  takes precedence). Relation members with required parameters fail code
  generation with an explicit error instead of silently breaking dispatch.
- `cursor()` now uses **keyset pagination** instead of offset pagination: after the
  first batch it resumes via a `(key > last) OR (key = last AND id > lastId)`
  predicate, with the primary key always appended as an ordering tiebreaker.
  This keeps iteration O(1) per batch on indexed keys and makes streaming stable
  under concurrent inserts/deletes. An initial `offset` is honored for the first
  batch only.
- CI: formatting check (`dart format --set-exit-if-changed`), `--fatal-infos`
  analysis, test coverage artifacts, and a dedicated job running the codegen
  example suite (`example/builder_usage`) with `build_runner`.
- `CONTRIBUTING.md` for contributors.
- **Compound operators in `where()`**: `where()` now accepts `IN`, `NOT IN` and
  `BETWEEN` directly (e.g. `where('role', ['admin'], 'IN')`), with strict value
  validation: `IN`/`NOT IN` require a `List`, `BETWEEN` requires a `[min, max]`
  list, and passing a `List` to a scalar operator throws. `IS` and `IS NOT`
  operators with a `null` value are normalized to `whereNull`/`whereNotNull`.
- **QueryBuilder restructured into private part mixins**: the monolithic query
  builder is now split into thematic library-private mixins under
  `src/core/query_builder/` (`part`/`part of`), keeping internal clause buffers
  and helpers out of the public API. No public API changes.
- Minimal standalone `example/main.dart` included in the published package
  (Docker/integration suites remain excluded via `.pubignore`).
- `HasGuardsAttributes.unguarded(...)` scoped helper that always restores the
  previous guard state even when an exception is thrown.
- `BelongsToMany.orWherePivotNull()` and `orWherePivotNotNull()`, plus
  `Migrator(..., logger: ...)` custom logger support and `EnumColumn<T>`
  support in the `@fillable` code generator.
- Multi-column `orderBy()` chaining and multi-column lexicographic keyset
  pagination (plus `limit()` support) in `cursor()`.

### Changed

- Consolidated the former multi-package repository into a **single package**:
  the repository root is now `package:bavard` (core, schema, migrations,
  relations and code generators together).
- Documentation site (VitePress) moved under `utility/documentation`, excluded
  from the published package via `.pubignore`.
- Removed `build_runner` and `meta` from runtime `dependencies` (`build_runner`
  is only needed as a dev dependency in consumer projects that use code
  generation; `meta` was only used for `@protected` on internal QueryBuilder
  helpers).
- `make release v=X.Y.Z` now skips the version-bump commit if `pubspec.yaml` is
  already at `X.Y.Z`.
- `whereColumn` validates operators against a dedicated whitelist
  (`=`, `!=`, `<>`, `>`, `<`, `>=`, `<=`): compound operators such as `IN` or
  `BETWEEN` now throw an `InvalidQueryException` instead of being accepted.
- QueryBuilder validation error messages are now in English (previously Italian).
- Aggregate helpers (`count`, `sum`, `avg`, `min`, `max`) use a dedicated generic
  parameter for the scalar result instead of shadowing the builder's model type.
- Updated codegen dependency constraints to support `analyzer >=13.0.0 <15.0.0`,
  `build >=4.0.3 <6.0.0`, and `source_gen ^4.3.0`.
- `DatabaseManager` now scopes active transactions via Dart `Zone`s to isolate
  concurrent async operations and defers `watch()` table-change notifications
  until the outermost transaction commits.
- `BoolColumn.isTrue()` / `isFalse()` now emit native `bool` values so
  `SQLiteGrammar` prepares `1`/`0` while `PostgresGrammar` keeps `BOOLEAN`
  values; `HasCasts.dehydrateAttributes()` encodes JSON collections via
  `jsonEncode`.
- `QueryBuilder.insertAll()` now accepts `Column` keys (consistent with
  `insert`/`update`) and validates that all rows share the same column set.

### Fixed

- `BelongsToMany.match` no longer duplicates related models when a typed pivot is
  configured via `.using(...)`: each matched model is added exactly once to the
  relation result.
- `cursor()` now extracts the unqualified attribute name from `orderByColumn`
  when sorting by a `Column` object or qualified `table.column` identifier, and
  qualifies the primary key tiebreaker when joins are present.
- `where(..., [], 'NOT IN')` and `column.notInList([])` now generate `1 = 1`
  instead of `1 = 0`.
- `@fillable` relation discovery skips private methods and getters.
- Fixed VitePress `config.mts` path to root `pubspec.yaml` after moving docs
  under `utility/documentation`, and untracked stale `.vitepress/cache` files.
- `select()` followed by `selectRaw()` no longer throws a `TypeError` when
  appending a `RawExpression` to the selection list.
- `Migrator.runDown` no longer masks `StateError` thrown by a migration's
  `down()` as "migration not found locally".
- Fixed CI `coverage:format_coverage` flag (`--lcov-out` -> `--lcov --in=coverage --out=coverage/lcov.info --check-ignore`).
- Excluded `coverage/` from `.pubignore` so test coverage artifacts are not
  published to pub.dev.
- Hardened SQL identifier and DDL literal handling: `update()`, `select()`,
  aggregates, `boolean` combinators (`AND`/`OR`), foreign key actions
  (`ON DELETE`/`ON UPDATE`), and `having*()` aggregate/column expressions are
  strictly validated; `wrap()` escapes embedded double quotes;
  `Schema.dropIfExists` quotes the table name; and `enumCol`, `to_tsvector`
  language, `defaultTo` (both SQLite and PostgreSQL), and `JsonPathColumn`
  escape single quotes.
- Fixed `BelongsToMany.match` double-wrapping pivot select columns when
  `.withPivot()` or `.using()` was configured, and routed eager pivot queries
  through `DatabaseManager` so they participate in active transactions and
  honor `wherePivot*` constraints.
- Fixed `PostgresGrammar` emitting `DEFAULT ?` in `CREATE TABLE` and
  `ALTER TABLE ... SET DEFAULT` DDL statements instead of formatted SQL
  literals.
- Fixed `HasSoftDeletes.restore()` being blocked by the `soft_delete` global
  scope during update, and fixed `HasSoftDeletes.deletedAt` throwing a
  `TypeError` when `deleted_at` is stored as an ISO-8601 string.
- Fixed `QueryBuilder.find()` (and `Model.save()`/`refresh()`) hardcoding `'id'`
  instead of using `Model.primaryKey`.
- Fixed `JsonPathColumn` being rejected by identifier validation in
  `QueryBuilder.where()` and corrected `ArrayColumn.index()` JSONPath syntax
  (`$[n]` instead of `$.[n]`).
- Fixed `QueryBuilder.count()` skipping global scopes on grouped/unioned
  queries, `cast()` re-applying already-applied global scopes and aliasing
  `_selectColumns`, `whereExists()` dropping `HAVING`/`UNION` subquery
  bindings, `whereColumn()` skipping column resolution, and
  `printQueryAndBindings()` skipping global scopes.
- Fixed `HasManyThrough` losing polymorphic `hasManyThroughPolymorphic` filters
  during eager loading and hardcoding `'id'` instead of the intermediate model's
  `primaryKey`; fixed `MorphMany` stringifying `parent.id` and `MorphToMany`
  hardcoding `'id'` / bypassing transactions.
- Fixed `Model` dirty checking for `Map`/`List`/`Uint8List` attributes using
  structural deep equality, null-safe `AttributeCast` invocation,
  `Schema.table()` support for `unique()`, `foreign()`, and PostgreSQL
  `dropUnique`/`dropPrimary`, `Migrator.runUp()` crashing on unmodifiable lists,
  `BavardException.toString()` legacy prefix, and `QueryException` preserving
  `stackTrace`.
- Fixed `example/shared_test_suite` exiting with code `0` on integration test
  failures, and aligned VitePress documentation, CI workflows, and examples
  with the v0.1.0 API.

## [0.0.28] - 2026-02-12

### Added
- **Schema:** Added support for table alterations (`Schema.table(...)`) and column modifications via the new `Blueprint` and `Grammar` updates.
- **Schema:** Added `change()` method to `ColumnDefinition` for modifying existing columns.
- **Grammar:** Enhanced `SQLiteGrammar` and `PostgresGrammar` to generate DDL for schema changes (`ADD COLUMN`, `ALTER COLUMN`, `DROP COLUMN`).
- **Migrations:** Exposed necessary internals to support the `bavard_migration` package.
- **CLI:** Introduced `dart run bavard` CLI tool for scaffolding models and pivots without code generation.
    - `make:model`: Generates a Model class with schema, accessors, and casts.
    - `make:pivot`: Generates a Pivot class with accessors and columns list.

## [0.0.27] - 2026-01-07

### Added
- **Core:** Added `stackTrace` support to `BavardException` and all its subclasses. This ensures that when database errors or transaction failures are caught and rethrown, the original stack trace is preserved for easier debugging.
- **Core:** Added `formatBoolForDebug()` to `Grammar` to support dialect-specific boolean formatting (e.g., `TRUE/FALSE` for Postgres vs `1/0` for SQLite) in debug SQL output.
- **Testing:** Updated `MockDatabaseSpy` constructor to accept an optional `Grammar`, enabling better testing of dialect-specific behaviors in unit tests.

### Changed
- **Generator:** Migrated to `SharedPartBuilder` for code generation.
- **Pivots:** Standardized the `Pivot` constructor pattern to `UserRole([Map<String, dynamic> attributes = const {}]) : super(Map.from(attributes))`. This ensures better isolation of pivot data and supports parameterless instantiation.

### Documentation
- **Theme:** Applied glassmorphism style to the navigation bar for better readability.
- **Fun:** Added a surprise "quack" on the homepage for curious clickers. 🪿
- **Reference:** Updated "Error Handling" guide to document the new `stackTrace` property and how to use it for debugging.

### Fixed
- **Core:** Improved SQL generation for `HasSoftDeletes` and relationships (`BelongsTo`, `HasMany`, etc.) by fully qualifying column names with their table aliases (e.g. `users.deleted_at` instead of `deleted_at`). This prevents "ambiguous column name" errors in complex queries involving joins.
- **Core:** Fixed `QueryBuilder.toSql()` and `toRawSql()` to correctly apply global scopes (like soft deletes) before compiling the SQL.
- **Core:** Fixed a bug in `QueryBuilder.toRawSql()` where placeholder replacement (`?`) was incorrectly applied to question marks inside string literals. It now uses a safer parser that respects string boundaries.

## [0.0.26] - 2026-01-05

### Added
- **Core:** Added `insertAll()` method to `QueryBuilder` for high-performance bulk record insertion. It generates a single SQL query (`VALUES (...), (...)`) and bypasses model events for efficiency.
- **Core:** Added `cursor({int batchSize})` method to `QueryBuilder` for lazy streaming of large datasets using offset-based pagination. This allows iterating over thousands of records without loading them all into memory at once.
- **Core:** Added support for SQL Set Operations: `union()`, `unionAll()`, `intersect()`, and `except()`. These methods allow combining results from multiple queries with automatic binding aggregation and proper SQL generation.
- **Relations:** Added support for **Conditional Eager Loading**. `withRelations` now accepts a `Map<String, ScopeCallback>` where the value is a callback to apply constraints (e.g. `where`) to the eager loading query.

## [0.0.25] - 2025-12-31

### Documentation
- **Reference:** Updated "Database Adapters" guide to reflect the new simplified `DatabaseAdapter` interface and explained that `watch` logic is now handled by the core.
- **Readme:** Enhanced the project README with a comprehensive "Quick Start" guide, database initialization steps, and a dedicated "Relationships" section.

## [0.0.24] - 2025-12-31

### Refactor
- **Core:** Implemented database-agnostic `watch()` functionality. The logic for tracking table changes and notifying listeners has been moved from individual adapters to the central `DatabaseManager`.
- **Core:** `DatabaseManager` now handles notification buffering during transactions. Table changes are only emitted to `watch` streams after a transaction is successfully committed, preventing dirty reads.
- **Adapters:** Simplified `DatabaseAdapter` interface by removing watch-specific methods, making it easier to implement new database drivers.

### Added
- **Testing:** Added comprehensive tests for `watch` behavior within transactions (commit/rollback scenarios) in `transaction_test.dart` and `watch_test.dart`.

## [0.0.23] - 2025-12-27

### Added
- **Core:** Support for **Custom Attribute Casts** via the `AttributeCast<T, R>` interface.
- **Core:** Added smart **Dirty Checking for Timestamps**. `updated_at` is now only updated if the model has other dirty attributes, preventing redundant queries.
- **Schema:** Standard columns (`IdColumn`, `CreatedAtColumn`, etc.) now have **default names**, enabling zero-config automatic casting.
- **Testing:** New **Shared Integration Test Suite** in `example/shared_test_suite`.
- **Testing:** Added 5 new integration scenarios: Concurrency, Blob support, Unique constraints, UTC Date handling, and Dirty Checking optimization.
- **Tooling:** Added `make test-all` to the `Makefile` for a full one-shot test execution (Unit + SQLite + Postgres).

### Improved
- **Adapters:** Enhanced `PostgresAdapter` to handle binary data (Blobs) using `TypedValue` and fixed SQL placeholder interpolation.
- **Core:** Refactored `HasTimestamps` to use the internal casting system instead of raw attribute access.

## [0.0.22] - 2025-12-27

### Added
- **Core:** Refactored `HasCasts` to automatically derive casting rules from the `columns` list (Schema), eliminating the need for a manual `casts` map in most cases.
- **Documentation:** Updated "Type Casting" and "Model" guides to prioritize schema-driven casting and added examples for manual implementations.

### Improved
- **Core:** Enhanced internal type mapping between SQL schema types (`integer`, `boolean`, `doubleType`) and Dart runtime types (`int`, `bool`, `double`).

## [0.0.21] - 2025-12-27

### Added
- **Core:** Added `distinct()` method to `QueryBuilder` to support `SELECT DISTINCT` queries.

### Fixed
- **Core:** Fixed `HasSoftDeletes` mixin to correctly handle `deletedAt` type compatibility (getter `DateTime?`, setter `DateTime?`) and corrected internal key typo (`delete_at` -> `deleted_at`).

## [0.0.20] - 2025-12-26

### Fixed
- **Core:** Fixed type created_at, updated_at

## [0.0.19] - 2025-12-26

### Fixed
- **Core:** Fixed type created_at, updated_at and cancel_at

## [0.0.18] - 2025-12-26

### Added
- **Schema:** Added `IdColumn`, `CreatedAtColumn`, `UpdatedAtColumn`, and `DeletedAtColumn` to enable fully type-safe queries on standard fields.
- **Mixins:** Added typed getters/setters (`createdAt`, `updatedAt`, `deletedAt`) directly to `HasTimestamps` and `HasSoftDeletes` mixins.
- **QueryBuilder:** Implemented dynamic column name resolution. Standard columns in the schema (e.g. `User.schema.id`) now automatically resolve to the model's actual configuration (e.g. `primaryKey`) at runtime.

### Improved
- **Generator:** The `@fillable` generator now intelligently ignores standard columns if the corresponding mixins are present, preventing code duplication and conflicts.
- **Schema:** Refactored `Column` hierarchy to support polymorphic column lists via `SchemaColumn` interface, fixing type variance issues in many-to-many pivots.
- **Documentation:** Updated code generation guide to showcase the new concise schema definition style and explained standard column behavior.

### Documentation
- **Core:** Clarified that code generation is completely optional; Bavard is designed to work entirely at runtime using standard Dart syntax.
- **Guides:** Added comprehensive instructions for manual model and pivot class implementation (without `build_runner`).
- **Home:** Updated features list to highlight "Zero boilerplate", "Offline-first", and "Smart Data Casting".
- **API Reference:** Reorganized documentation to distinguish between core (included) and optional mixins.

## [0.0.17] - 2025-12-24

### Added
- **Relations:** Added `attach()` and `detach()` methods to `BelongsToMany` for easy management of many-to-many relationships.
- **Examples:** Added a comprehensive **PostgreSQL + Docker integration test suite** in `example/postgresql-docker`.
- **Core:** Allow `Column` objects as keys in `insert` and `update` methods.
- **Tests:** Added dedicated unit tests for `BelongsToMany` attach/detach operations.

### Improved
- **Core:** Enhanced `QueryBuilder.avg()` to robustly handle numeric string results, improving compatibility with PostgreSQL numeric types.
- **Examples:** Refactored `sqlite-docker` and `postgresql-docker` examples to eliminate raw SQL queries in favor of ORM-native methods.

### Fixed
- **Core:** Quote table and column names in SQL queries to prevent syntax errors.

### Changed
- **Dependencies:** Update project dependencies.
- **Tests:** Update mocks for database grammar wrap.

## [0.0.16] - 2025-12-24

### Changed
- **Dependencies:** Update dependencies

## [0.0.15] - 2025-12-24

### Changed
- **Dependencies:** Update dependencies

## [0.0.14] - 2025-12-24

### Changed
- **Dependencies:** Update dependencies

## [0.0.13] - 2025-12-24

### Changed
- **Dependencies:** Update dependencies

## [0.0.12] - 2025-12-24

### Changed
- **Dependencies:** Update dependencies

## [0.0.11] - 2025-12-24

### Changed
- **Dependencies:** Update dependencies

## [0.0.10] - 2025-12-24

### Added
- **Core:** Enhanced `QueryBuilder` with comprehensive support for `Column` objects across all methods (`select`, `where`, `groupBy`, `orderBy`, `count`, `sum`, etc.), enabling fully type-safe queries.
- **Core:** Added automatic table prefixing (e.g., `"users"."id"`) when using `Column` objects to prevent column ambiguity during joins.
- **Core:** Added `whereColumn` and `orWhereColumn` methods for comparing two columns.
- **Core:** Added `whereBetween`, `orWhereBetween`, `whereNotBetween`, and `orWhereNotBetween` methods.
- **Relations:** Added support for `Column` objects in `BelongsToMany` pivot filters (`wherePivot`, `withPivot`, etc.) with automatic pivot table prefixing.
- **Security:** Added strict validation and helpful error messages when passing invalid arguments (like `WhereCondition`) to `QueryBuilder` methods.

### Fixed
- **Documentation:** Fixed 404 error on API index page and improved navigation.
- **Core:** Fixed identifier quoting in aggregate functions for better dialect compatibility.

## [0.0.9] - 2025-12-24

### Changed
- **Documentation:** Update doc.

## [0.0.8] - 2025-12-24

### Changed
- **Documentation:** Update doc.
- **Examples:** Change locations.

## [0.0.7] - 2025-12-24

### Added
- **Core:** Added **Dirty Checking** support to `Model` (`isDirty()`, `getDirty()`) for optimized updates.
- **Relations:** Added `hasManyThroughPolymorphic` to natively support distant polymorphic relations.
- **Utils:** Improved `singularize` utility to handle common English rules (e.g. `-es`, `-ies`, irregulars) without external dependencies.
- **Examples:** Added a comprehensive **SQLite + Docker integration test suite** in `examples/sqlite-docker`.
- **Documentation:** Added detailed guides for "Constraining Relations", "Polymorphic HasManyThrough", and "Dirty Checking".

## [0.0.6] - 2025-12-23

### Added
- **Relations:** Added support for nested relations (e.g., `user.posts.comments`) in eager loading and querying.

## [0.0.5] - 2025-12-23

### Changed
- **Documentation:** Updated import examples in guide and index page.
- **Core:** Removed unused imports and cleaned up code.

## [0.0.4] - 2025-12-23

### Added
- **Pivots:** Added typed pivot support for many-to-many relations, allowing type-safe access to pivot data.
- **Pivots:** Allowed retrieving extra pivot columns without requiring a custom pivot class definition.
- **Documentation:** Added reference implementations for database adapters.

### Changed
- **Core:** Reworked attribute casting and hydration logic for better performance and reliability.
- **Core:** Refactored code generation annotations and logic for consistency.
- **Pivots:** Improved pivot type casting and added setter support.
- **Pivots:** Updated pivot schema definitions to use static records for cleaner syntax.

## [0.0.3] - 2025-12-23

### Added
- **Core:** Introduced `Grammar` strategy pattern for SQL dialect abstraction, supporting SQLite and Postgres.
- **Core:** Implemented AST-based schema parser for fillable generator.
- **Documentation:** Added initial project documentation with VitePress.
- **CI:** Added GitHub Actions workflow to deploy documentation.

### Changed
- **Core:** Overhauled `where` clause with typed column objects and conditions.
- **Core:** Refactored imports and exports for cleaner library structure.
