/// {@canonicalFor sqflite_debug.SqfliteDatabaseFactoryDebug}
/// {@canonicalFor constant.inMemoryDatabasePath}
/// {@canonicalFor constant.sqfliteLogLevelNone}
/// {@canonicalFor constant.sqfliteLogLevelSql}
/// {@canonicalFor constant.sqfliteLogLevelVerbose}
/// {@canonicalFor exception.DatabaseException}
/// {@canonicalFor sql_builder.ConflictAlgorithm}
library;

import 'dart:async';
import 'dart:typed_data';

import 'package:sqflite_common/sql.dart' show ConflictAlgorithm;
import 'package:sqflite_common/src/database.dart';
import 'package:sqflite_common/src/database_mixin.dart';
import 'package:sqflite_common/src/open_options.dart' as impl;
import 'package:sqflite_common/src/transaction.dart';

export 'package:sqflite_common/sql.dart' show ConflictAlgorithm;
export 'package:sqflite_common/src/constant.dart'
    show
        inMemoryDatabasePath,
        sqfliteLogLevelNone,
        sqfliteLogLevelSql,
        sqfliteLogLevelVerbose;
export 'package:sqflite_common/src/database_executor_iterate_ext.dart'
    show SqfliteDatabaseExecutorIterateExt, SqfliteCursorRowCallback;
export 'package:sqflite_common/src/database_ext.dart' show SqfliteDatabaseExt;
export 'package:sqflite_common/src/database_factory_default_open_options.dart'
    show
        DefaultOpenDatabaseOptions,
        SqfliteDatabaseFactoryDefaultOpenOptionsExtension;
export 'package:sqflite_common/src/database_factory_sandbox.dart'
    show SqfliteDatabaseFactorySandboxExtension;
export 'package:sqflite_common/src/exception.dart' show DatabaseException;
export 'package:sqflite_common/src/sqflite_debug.dart'
    show SqfliteDatabaseFactoryDebug, DatabaseFactoryLoggerDebugExt;
export 'package:sqflite_common/src/sql_command.dart'
    show SqfliteSqlCommand, SqliteSqlCommandType;
export 'package:sqflite_common/src/sql_command_executor_ext.dart'
    show SqfliteSqlCommandExecutorExt;

/// Basic databases operations: open, delete, check if a database exists.
///
/// Implementations:
/// * `sqflite` (Flutter, Android/iOS/macOS): the global `databaseFactory`,
///   set by the plugin.
/// * `sqflite_common_ffi` (Windows/Linux/macOS, Dart VM, unit tests):
///   `databaseFactoryFfi`, after calling `sqfliteFfiInit()`.
/// * `sqflite_common_ffi_web` (web): `databaseFactoryFfiWeb`.
///
/// Platform independent code should take a [DatabaseFactory] as a parameter
/// rather than using the global `databaseFactory`.
abstract class DatabaseFactory {
  /// Open a database at [path] with the given [OpenDatabaseOptions]`options`
  ///
  /// A relative [path] is relative to [getDatabasesPath]. Open a database once
  /// and keep the returned [Database], see [OpenDatabaseOptions.new] for the
  /// options and the callbacks.
  ///
  /// ```dart
  /// var path = join(await factory.getDatabasesPath(), 'demo.db');
  /// var db = await factory.openDatabase(
  ///   path,
  ///   options: OpenDatabaseOptions(
  ///     version: 1,
  ///     onCreate: (db, version) async {
  ///       // When creating the db, create the table
  ///       await db.execute(
  ///         'CREATE TABLE Test (id INTEGER PRIMARY KEY, name TEXT, value INTEGER, num REAL)',
  ///       );
  ///     },
  ///   ),
  /// );
  /// ```
  /// Notice, `join` is a part of the [path](https://pub.dev/packages/path) package
  Future<Database> openDatabase(String path, {OpenDatabaseOptions? options});

  /// Get the default databases location path.
  ///
  /// A relative path given to [openDatabase] is relative to this location.
  ///
  /// When using sqflite (Flutter plugin):
  /// * On Android, it is typically `data/data/<package_name>/databases`
  /// * On iOS and MacOS, it is the Documents directory
  ///
  /// With `sqflite_common_ffi`, it is `.dart_tool/sqflite_common_ffi/databases`
  /// in the current directory: fine for tests and scripts, but an
  /// application should use its own location (for example from the
  /// `path_provider` package), absolute paths or [setDatabasesPath].
  ///
  /// With `sqflite_common_ffi_web`, it is `/`: on the web a path is only a
  /// name.
  Future<String> getDatabasesPath();

  /// Set the default databases location path.
  ///
  /// Call it before opening any database, typically in `main()`.
  Future<void> setDatabasesPath(String path);

  /// Delete a database if it exists
  ///
  /// The open instance of [path] is dropped and its `-wal`, `-shm` and
  /// `-journal` files are deleted too. [path] cannot be empty.
  Future<void> deleteDatabase(String path);

  /// Check if a database exists
  Future<bool> databaseExists(String path);

  /// Write database bytes.
  ///
  /// Only the main database file is written: close the database first and
  /// call [deleteDatabase] before, so that the `-wal`, `-shm` or `-journal`
  /// file of the database it replaces (left there by an app killed in
  /// write-ahead logging mode or during a transaction) is not replayed by
  /// SQLite over the new content at the next open.
  Future<void> writeDatabaseBytes(String path, Uint8List bytes);

  /// Read database bytes.
  ///
  /// Only the main database file is read: close the database first (or
  /// checkpoint it, `PRAGMA wal_checkpoint(TRUNCATE)`), otherwise the last
  /// commits still in its `-wal` file (write-ahead logging mode) are missing.
  Future<Uint8List> readDatabaseBytes(String path);
}

/// Common API for [Database] and [Transaction] to execute SQL commands
///
/// Each method runs a single SQL statement. Pass values as arguments
/// (`?` placeholders with `arguments` or `whereArgs`), never by string
/// interpolation in the SQL. Supported value types are `int`, `num`,
/// `String`, `Uint8List` and `null` (store a `bool` as 0/1, a `DateTime` as
/// an `int` or a `String`).
///
/// Inside [Database.transaction], use the [Transaction] object, never the
/// [Database] (deadlock).
abstract class DatabaseExecutor {
  /// Executes a single SQL statement with no return value.
  ///
  /// You cannot have multiple statements (separated by `;` or by line), as this
  /// is not supported.
  /// i.e. you cannot create 2 tables for example. Nothing refuses it: the
  /// plugins (Android, iOS, macOS) run the first statement only, while ffi
  /// runs them all without arguments (the first one only with arguments), so
  /// a unit test on ffi can pass where the app fails. Use one [execute] per
  /// statement, or a [Batch].
  ///
  /// ```
  ///   await db.execute(
  ///   'CREATE TABLE Test (id INTEGER PRIMARY KEY, name TEXT, value INTEGER, num REAL)');
  /// ```
  Future<void> execute(String sql, [List<Object?>? arguments]);

  /// Executes a raw SQL INSERT query and returns the last inserted row ID.
  ///
  /// ```dart
  /// int id1 = await database.rawInsert(
  ///   "INSERT INTO Test(name, value, num) VALUES('some name', 1234, 456.789)",
  /// );
  /// int id2 = await database.rawInsert(
  ///   'INSERT INTO Test(name, value, num) VALUES(?, ?, ?)',
  ///   ['another name', 12345678, 3.1416],
  /// );
  /// ```
  ///
  /// When a conflict algorithm ([ConflictAlgorithm.ignore]) skips the insert,
  /// the id returned is `0`, but `-1` on Android: test `id <= 0`.
  Future<int> rawInsert(String sql, [List<Object?>? arguments]);

  /// This method helps insert a map of [values]
  /// into the specified [table] and returns the
  /// id of the last inserted row.
  ///
  /// ```
  ///    var value = {
  ///      'age': 18,
  ///      'name': 'value'
  ///    };
  ///    int id = await db.insert(
  ///      'table',
  ///      value,
  ///      conflictAlgorithm: ConflictAlgorithm.replace,
  ///    );
  /// ```
  ///
  /// When a conflict algorithm ([ConflictAlgorithm.ignore]) skips the insert,
  /// the id returned is `0`, but `-1` on Android: test `id <= 0`.
  Future<int> insert(
    String table,
    Map<String, Object?> values, {
    String? nullColumnHack,
    ConflictAlgorithm? conflictAlgorithm,
  });

  /// This is a helper to query a table and return the items found. All optional
  /// clauses and filters are formatted as SQL queries
  /// excluding the clauses' names.
  ///
  /// [table] contains the table names to compile the query against.
  ///
  /// [distinct] when set to true ensures each row is unique.
  ///
  /// The [columns] list specify which columns to return. Passing null will
  /// return all columns, which is discouraged.
  ///
  /// [where] filters which rows to return. Passing null will return all rows
  /// for the given URL. '?'s are replaced with the items in the
  /// [whereArgs] field.
  ///
  /// [groupBy] declares how to group rows. Passing null
  /// will cause the rows to not be grouped.
  ///
  /// [having] declares which row groups to include in the cursor,
  /// if row grouping is being used. Passing null will cause
  /// all row groups to be included, and is required when row
  /// grouping is not being used.
  ///
  /// [orderBy] declares how to order the rows,
  /// Passing null will use the default sort order,
  /// which may be unordered.
  ///
  /// [limit] limits the number of rows returned by the query.
  ///
  /// [offset] specifies the starting index.
  ///
  /// ```
  ///  List<Map> maps = await db.query(tableTodo,
  ///      columns: ['columnId', 'columnDone', 'columnTitle'],
  ///      where: 'columnId = ?',
  ///      whereArgs: [id]);
  /// ```
  Future<List<Map<String, Object?>>> query(
    String table, {
    bool? distinct,
    List<String>? columns,
    String? where,
    List<Object?>? whereArgs,
    String? groupBy,
    String? having,
    String? orderBy,
    int? limit,
    int? offset,
  });

  /// Executes a raw SQL SELECT query and returns a list
  /// of the rows that were found.
  ///
  /// The result list and its maps are read-only, copy them to modify them.
  ///
  /// ```dart
  /// var list = await database.rawQuery(
  ///   'SELECT * FROM Test WHERE name = ?',
  ///   ['some name'],
  /// );
  /// ```
  Future<List<Map<String, Object?>>> rawQuery(
    String sql, [
    List<Object?>? arguments,
  ]);

  /// Executes a raw SQL SELECT with a cursor.
  ///
  /// Returns a cursor, that must either be closed when reaching the end or
  /// that must be closed manually. You have to do [QueryCursor.moveNext] to
  /// navigate (forward) in the cursor.
  ///
  /// Since its implementation cache rows for efficiency, [bufferSize] specified the
  /// number of rows to cache (100 being the default)
  ///
  /// ```
  /// var cursor = await database.rawQueryCursor('SELECT * FROM Test');
  /// ```
  Future<QueryCursor> rawQueryCursor(
    String sql,
    List<Object?>? arguments, {
    int? bufferSize,
  });

  /// See [DatabaseExecutor.rawQueryCursor] for details about the argument [bufferSize]
  /// See [DatabaseExecutor.query] for the other arguments.
  Future<QueryCursor> queryCursor(
    String table, {
    bool? distinct,
    List<String>? columns,
    String? where,
    List<Object?>? whereArgs,
    String? groupBy,
    String? having,
    String? orderBy,
    int? limit,
    int? offset,
    int? bufferSize,
  });

  /// Executes a raw SQL UPDATE query and returns
  /// the number of changes made.
  ///
  /// ```
  /// int count = await database.rawUpdate(
  ///   'UPDATE Test SET name = ?, value = ? WHERE name = ?',
  ///   ['updated name', '9876', 'some name']);
  /// ```
  Future<int> rawUpdate(String sql, [List<Object?>? arguments]);

  /// Convenience method for updating rows in the database. Returns
  /// the number of changes made
  ///
  /// Update [table] with [values], a map from column names to new column
  /// values. null is a valid value that will be translated to NULL.
  ///
  /// [where] is the optional WHERE clause to apply when updating.
  /// Passing null will update all rows.
  ///
  /// You may include ?s in the where clause, which will be replaced by the
  /// values from [whereArgs]
  ///
  /// [conflictAlgorithm] (optional) specifies algorithm to use in case of a
  /// conflict. See [ConflictAlgorithm] docs for more details
  ///
  /// ```
  /// int count = await db.update(tableTodo, todo.toMap(),
  ///    where: '$columnId = ?', whereArgs: [todo.id]);
  /// ```
  Future<int> update(
    String table,
    Map<String, Object?> values, {
    String? where,
    List<Object?>? whereArgs,
    ConflictAlgorithm? conflictAlgorithm,
  });

  /// Executes a raw SQL DELETE query and returns the
  /// number of changes made.
  ///
  /// ```
  /// int count = await database
  ///   .rawDelete('DELETE FROM Test WHERE name = ?', ['another name']);
  /// ```
  Future<int> rawDelete(String sql, [List<Object?>? arguments]);

  /// Convenience method for deleting rows in the database.
  ///
  /// Delete from [table]
  ///
  /// [where] is the optional WHERE clause to apply when updating. Passing null
  /// will delete all rows.
  ///
  /// You may include ?s in the where clause, which will be replaced by the
  /// values from [whereArgs]
  ///
  /// Returns the number of rows affected.
  /// ```
  ///  int count = await db.delete(tableTodo, where: 'columnId = ?', whereArgs: [id]);
  /// ```
  Future<int> delete(String table, {String? where, List<Object?>? whereArgs});

  /// Creates a batch, used for performing multiple operation
  /// in a single atomic operation.
  ///
  /// A batch can either be committed atomically with [Batch.commit], or non-
  /// atomically by calling [Batch.apply]. For details on the two methods, see
  /// their documentation.
  /// In general, it is recommended to finish batches with [Batch.commit].
  ///
  /// When committed with [Batch.commit], sqflite will manage a transaction to
  /// execute statements in the batch. If this [batch] method has been called on
  /// a [Transaction], committing the batch is deferred to when the transaction
  /// completes (but [Batch.apply] or [Batch.commit] still need to be called).
  Batch batch();

  /// Get the database.
  Database get database;
}

/// Database transaction, given to the [Database.transaction] callback.
///
/// Inside the callback, run every statement on the transaction object, not
/// on the [Database]: a call on the [Database] waits for the transaction to
/// end and deadlocks.
abstract class Transaction implements DatabaseExecutor {}

/// Database to send sql commands, created during [openDatabase]
///
/// Open a database once and keep this object for the lifetime of the
/// application (or until [close] is called). By default (single instance), a
/// new open of the same path returns the same object and [close] closes it
/// for every holder.
abstract class Database implements DatabaseExecutor {
  /// The path of the database
  String get path;

  /// Close the database. Cannot be accessed anymore
  Future<void> close();

  /// Runs [action] in a transaction.
  ///
  /// The transaction is committed when [action] completes and rolled back
  /// when it throws (the error is then rethrown). Return a value from
  /// [action] to get it as the result.
  ///
  /// Calls in action must only be done using the transaction object
  /// using the database will trigger a dead-lock.
  ///
  /// ```dart
  /// await database.transaction((txn) async {
  ///   // Ok
  ///   await txn.execute('CREATE TABLE Test1 (id INTEGER PRIMARY KEY)');
  ///
  ///   // DON'T  use the database object in a transaction
  ///   // this will deadlock!
  ///   await database.execute('CREATE TABLE Test2 (id INTEGER PRIMARY KEY)');
  /// });
  /// ```
  Future<T> transaction<T>(
    Future<T> Function(Transaction txn) action, {
    bool? exclusive,
  });

  /// Read-only transaction (experimental).
  ///
  /// It runs concurrently with other reads with `sqflite_common_ffi_async`
  /// only. Elsewhere it is a normal transaction rolled back at the end: its
  /// writes are discarded, without an error.
  Future<T> readTransaction<T>(Future<T> Function(Transaction txn) action);

  /// Tell if the database is open, returns false once close has been called
  bool get isOpen;

  /// testing only
  @Deprecated('Dev only')
  Future<T> devInvokeMethod<T>(String method, [Object? arguments]);

  /// testing only
  @Deprecated('Dev only')
  Future<T> devInvokeSqlMethod<T>(
    String method,
    String sql, [
    List<Object?>? arguments,
  ]);
}

/// Helpers
extension SqfliteDatabaseExecutorExt on DatabaseExecutor {
  SqfliteDatabase get _db => (this as SqfliteDatabaseExecutor).db;

  SqfliteTransaction? get _txn => (this as SqfliteDatabaseExecutor).txn;

  /// Set the database inner version
  /// Used internally for open helpers and automatic versioning
  Future<void> setVersion(int version) {
    _db.checkNotClosed();
    return _db.txnSetVersion(_txn, version);
  }

  /// Get the database inner version
  Future<int> getVersion() {
    _db.checkNotClosed();
    return _db.txnGetVersion(_txn);
  }
}

/// Prototype of the function called when the version has changed.
///
/// Schema migration (adding column, adding table, adding trigger...)
/// should happen here.
typedef OnDatabaseVersionChangeFn =
    FutureOr<void> Function(Database db, int oldVersion, int newVersion);

/// Prototype of the function called when the database is created.
///
/// Database intialization (creating tables, views, triggers...)
/// should happen here.
typedef OnDatabaseCreateFn = FutureOr<void> Function(Database db, int version);

/// Prototype of the function called when the database is open.
///
/// Post initialization should happen here.
typedef OnDatabaseOpenFn = FutureOr<void> Function(Database db);

/// Prototype of the function called before calling [OpenDatabaseOptions.onCreate]/[OpenDatabaseOptions.onUpgrade]/[OpenDatabaseOptions.onOpen]
/// when the database is open.
///
/// Post initialization should happen here.
typedef OnDatabaseConfigureFn = FutureOr<void> Function(Database db);

/// to specify during [openDatabase] for [OpenDatabaseOptions.onDowngrade]
/// Downgrading will always fail
Future<void> onDatabaseVersionChangeError(
  Database db,
  int oldVersion,
  int newVersion,
) async {
  throw ArgumentError("can't change version from $oldVersion to $newVersion");
}

Future<void> __onDatabaseDowngradeDelete(
  Database db,
  int oldVersion,
  int newVersion,
) async {
  // Implementation is hidden implemented in openDatabase._onDatabaseDowngradeDelete
}

/// Downgrading will delete the database and open it again.
///
/// To set in [OpenDatabaseOptions.onDowngrade] if you want to delete everything on downgrade.
const OnDatabaseVersionChangeFn onDatabaseDowngradeDelete =
    __onDatabaseDowngradeDelete;

/// Options for opening the database
/// see [OpenDatabaseOptions.new] and [openDatabase] for details
abstract class OpenDatabaseOptions {
  /// Open the database at a given path
  ///
  /// [version] (optional) specifies the schema version of the database being
  /// opened. This is used to decide whether to call [onCreate], [onUpgrade],
  /// and [onDowngrade]. If specified, it must be a 32-bits integer greater than
  /// 0.
  ///
  /// The optional callbacks are called in the following order:
  ///
  /// 1. [onConfigure]
  /// 2. [onCreate] or [onUpgrade] or [onDowngrade]
  /// 3. [onOpen]
  ///
  /// [onConfigure] is the first callback invoked when opening the database. It
  /// allows you to perform database initialization such as enabling foreign keys
  /// or write-ahead logging
  ///
  /// If [version] is specified, [onCreate], [onUpgrade], and [onDowngrade] can
  /// be called. These functions are mutually exclusive — only one of them can be
  /// called depending on the context, although they can all be specified to
  /// cover multiple scenarios. They run in a transaction: use the database they
  /// receive directly (do not start a transaction) and await every call. The
  /// new version is saved when the callback completes.
  ///
  /// [onCreate] is called when the database has no version yet (its
  /// `user_version` is 0): a database that did not exist prior to calling
  /// [openDatabase], or an existing file never opened with a [version] (a
  /// database shipped as an asset or written by another tool: create its
  /// tables with `IF NOT EXISTS` or set its `user_version` when building it).
  /// You can use the opportunity to create the required tables in the
  /// database according to your schema. It is not called for a database that
  /// has a version: a schema change needs a new [version] handled in
  /// [onUpgrade].
  ///
  /// [onUpgrade] is called if either of the following conditions are met:
  ///
  /// 1. [onCreate] is not specified
  /// 2. The database already exists and [version] is higher than the last
  /// database version
  ///
  /// In the first case where [onCreate] is not specified, [onUpgrade] is called
  /// with its [OnDatabaseVersionChangeFn.oldVersion] parameter as `0`. In the second case, you can perform
  /// the necessary migration procedures to handle the differing schema
  ///
  /// [onDowngrade] is called only when [version] is lower than the last database
  /// version. This is a rare case and should only come up if a newer version of
  /// your code has created a database that is then interacted with by an older
  /// version of your code. You should try to avoid this scenario. Without
  /// [onDowngrade] the open succeeds and the lower version is saved: back on
  /// the newer code, [onUpgrade] replays the migrations over a schema that
  /// already has them (and usually fails). Pass [onDatabaseVersionChangeError]
  /// to refuse the open, or [onDatabaseDowngradeDelete] to start again.
  ///
  /// [onOpen] is the last optional callback to be invoked. It is called after
  /// the database version has been set and before [openDatabase] returns
  ///
  /// When [readOnly] (false by default) is true, the database is opened in
  /// read-only mode: the file must exist and any write fails. The other
  /// parameters are not ignored: [onConfigure] and [onOpen] are still called,
  /// and if [version] is specified and differs from the version of the
  /// database, the migration callback is called and saving the new version
  /// fails, making the open fail. Don't specify [version] for a read-only
  /// database.
  ///
  /// When [singleInstance] is true (the default), a single database instance is
  /// returned for a given path. Subsequent calls to [openDatabase] with the
  /// same path will return the same instance, and will discard all other
  /// parameters such as callbacks for that invocation. Closing the database
  /// closes it for every holder.
  ///
  /// This also applies to the in-memory database ([inMemoryDatabasePath],
  /// `:memory:`): opening it again without closing it returns the same
  /// instance (same data); once closed, the next open gives a new empty
  /// database. Set [singleInstance] to false to get a new private in-memory
  /// database at each open. Don't set it to false for a `file:` uri.
  ///
  /// On the web (`sqflite_common_ffi_web`), [singleInstance] must be true
  /// for a persistent database, multiple connections to the same database
  /// file are not supported and an `ArgumentError` is thrown.
  ///
  /// Experimental for sqflite plugin. When [rollbackActiveTransactionOnOpen] is
  /// true and [singleInstance] is true, any active transaction from another
  /// isolate is rolled back when opening the database.
  ///
  /// This is useful when using the same database from multiple isolates.
  /// During hot restart, a transaction may still be active in another isolate,
  /// and rollback may be needed to reopen the database safely.
  ///
  /// By default, this is true in debug mode and false in release mode.
  /// Before this option was added, rollback on open was always enabled and
  /// could not be disabled. This could cause unexpected transaction rollbacks
  /// in release mode.
  ///
  /// If [singleInstance] is true when using multiple isolates, make sure no
  /// background isolate closes the database, since that might close the
  /// database for all isolates.
  ///
  /// Set [rollbackActiveTransactionOnOpen] to false if you do not want an
  /// active transaction to be rolled back when the database is opened,
  /// typically if you explicitly create multiple isolate
  factory OpenDatabaseOptions({
    int? version,
    OnDatabaseConfigureFn? onConfigure,
    OnDatabaseCreateFn? onCreate,
    OnDatabaseVersionChangeFn? onUpgrade,
    OnDatabaseVersionChangeFn? onDowngrade,
    OnDatabaseOpenFn? onOpen,
    bool? readOnly = false,
    bool? singleInstance = true,
    bool? rollbackActiveTransactionOnOpen,
  }) {
    return impl.SqfliteOpenDatabaseOptions(
      version: version,
      onConfigure: onConfigure,
      onCreate: onCreate,
      onUpgrade: onUpgrade,
      onDowngrade: onDowngrade,
      onOpen: onOpen,
      readOnly: readOnly,
      singleInstance: singleInstance,
      rollbackActiveTransactionOnOpen: rollbackActiveTransactionOnOpen,
    );
  }

  /// Specify the expected version.
  int? get version;

  /// called right after opening the database.
  OnDatabaseConfigureFn? get onConfigure;

  /// Called when the database is created.
  OnDatabaseCreateFn? get onCreate;

  /// Called when the database is upgraded.
  OnDatabaseVersionChangeFn? get onUpgrade;

  /// Called when the database is downgraded.
  ///
  /// Use [onDatabaseDowngradeDelete] for re-creating the database, or
  /// [onDatabaseVersionChangeError] to refuse the open. When null, the open
  /// succeeds and the lower version is saved.
  OnDatabaseVersionChangeFn? get onDowngrade;

  /// Called after all other callbacks have been called.
  OnDatabaseOpenFn? get onOpen;

  /// Open the database in read-only mode.
  ///
  /// [onConfigure] and [onOpen] are still called, see
  /// [OpenDatabaseOptions.new].
  bool get readOnly;

  /// True (the default) to share a single [Database] instance per path
  /// (including [inMemoryDatabasePath]), see [OpenDatabaseOptions.new].
  bool get singleInstance;
}

/// A batch is used to perform multiple operation as a single atomic unit.
/// A Batch object can be acquired by calling [Database.batch]. It provides
/// methods for adding operation. None of the operation will be
/// executed (or visible locally) until commit() is called.
///
/// Inside a transaction, create the batch from the [Transaction]
/// (`txn.batch()`), it is then committed with the transaction.
///
/// ```dart
/// var batch = db.batch();
/// batch.insert('Test', {'name': 'item'});
/// batch.update('Test', {'name': 'new_item'}, where: 'name = ?', whereArgs: ['item']);
/// batch.delete('Test', where: 'name = ?', whereArgs: ['item']);
/// // One result per operation: [insertedId, updateCount, deleteCount]
/// var results = await batch.commit();
/// ```
abstract class Batch {
  /// Commits all of the operations in this batch as a single atomic unit
  /// The result is a list of the result of each operation in the same order
  /// if [noResult] is true, the result list is empty (i.e. the id inserted
  /// the count of item changed is not returned.
  ///
  /// The batch is stopped if any operation failed
  /// If [continueOnError] is true, all the operations in the batch are executed
  /// and the failure are ignored (i.e. the result for the given operation will
  /// be a DatabaseException)
  ///
  /// During [OpenDatabaseOptions.onCreate], [OpenDatabaseOptions.onUpgrade],
  /// [OpenDatabaseOptions.onDowngrade] (we are already in a transaction) or if
  /// the batch was created in a transaction it will only be commited when
  /// the transaction is commited. [exclusive] must not be set for a batch
  /// created in a transaction (an [ArgumentError] is thrown); it is ignored
  /// during the open callbacks.
  ///
  /// Otherwise, sqflite will start a transaction to commit this batch. In rare
  /// cases where you don't need an atomic operation, or where you are manually
  /// managing the transaction without using sqflite APIs, you can also use
  /// [apply] to run statements in this batch without a transaction managed by
  /// sqflite.
  Future<List<Object?>> commit({
    bool? exclusive,
    bool? noResult,
    bool? continueOnError,
  });

  /// Runs all statements in this batch non-atomically.
  ///
  /// Unlike [commit], which starts a transaction to commit statements in this
  /// batch atomically, [apply] will simply run the statements without starting
  /// a transaction internally.
  ///
  /// This can be useful in the rare cases where you don't need a sqflite
  /// transaction, for instance because you are manually starting a transaction
  /// or because you simply don't need the batch to be applied atomically.
  ///
  /// In general, prefer [commit] to run batches over this method.
  Future<List<Object?>> apply({bool? noResult, bool? continueOnError});

  /// See [Database.rawInsert]
  void rawInsert(String sql, [List<Object?>? arguments]);

  /// See [Database.insert]
  void insert(
    String table,
    Map<String, Object?> values, {
    String? nullColumnHack,
    ConflictAlgorithm? conflictAlgorithm,
  });

  /// See [Database.rawUpdate]
  void rawUpdate(String sql, [List<Object?>? arguments]);

  /// See [Database.update]
  void update(
    String table,
    Map<String, Object?> values, {
    String? where,
    List<Object?>? whereArgs,
    ConflictAlgorithm? conflictAlgorithm,
  });

  /// See [Database.rawDelete]
  void rawDelete(String sql, [List<Object?>? arguments]);

  /// See [Database.delete]
  void delete(String table, {String? where, List<Object?>? whereArgs});

  /// See [Database.execute];
  void execute(String sql, [List<Object?>? arguments]);

  /// See [Database.query];
  void query(
    String table, {
    bool? distinct,
    List<String>? columns,
    String? where,
    List<Object?>? whereArgs,
    String? groupBy,
    String? having,
    String? orderBy,
    int? limit,
    int? offset,
  });

  /// See [Database.query];
  void rawQuery(String sql, [List<Object?>? arguments]);

  /// Current batch size
  int get length;
}

/// Cursor for query by page cursor.
abstract class QueryCursor {
  /// Move to the next row.
  ///
  /// If false is returned, the cursor is closed and is no longer valid.
  Future<bool> moveNext();

  /// Current row data.
  Map<String, Object?> get current;

  /// Close the current cursor.
  ///
  /// Not needed when reaching the end of the cursor (moveNext returning false.
  Future<void> close();
}
