import 'dart:async';
import 'dart:collection';
//import 'dart:io';

import 'package:meta/meta.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:sqflite_common_ffi_async/src/sqflite_ffi_async_transaction.dart';
import 'package:sqlite3/common.dart' as sqlite3;
import 'package:sqlite_async/sqlite_async.dart' as sqlite_async;

import 'import.dart';

/// Ffi async database interface
abstract class SqfliteDatabaseFfiAsync implements SqfliteDatabase {}

/// Ffi async database base implementation.
abstract class SqfliteDatabaseFfiAsyncBase extends SqfliteDatabaseBase {
  /// Ffi async database implementation.
  SqfliteDatabaseFfiAsyncBase(super.openHelper, super.path);
  static int _id = 0;

  /// This db id, generated on start
  late final ffiAsyncId = ++_id;

  /// The underlying database
  @protected
  late sqlite_async.SqliteDatabase ffiAsyncDatabase;

  /// The calls in progress, close waits for them.
  final _pendingCalls = <Future<void>>{};

  /// Zone value key: the database whose transaction action runs.
  static final _transactionZoneKey = Object();

  /// True when called from a transaction action of this database.
  bool get _inTransactionAction => Zone.current[_transactionZoneKey] == this;

  @override
  Future<T> transaction<T>(
    Future<T> Function(Transaction txn) action, {
    bool? exclusive,
  }) async {
    checkNotClosed();
    if (openTransaction is SqfliteFfiAsyncTransaction) {
      // During open, in its transaction.
      return await action(openTransaction as SqfliteFfiAsyncTransaction);
    }
    return _runTransaction(
      action,
      (callback) => ffiAsyncDatabase.writeTransaction(
        (wc) => callback(SqfliteFfiAsyncTransaction(this, wc)),
      ),
    );
  }

  @override
  Future<T> readTransaction<T>(
    Future<T> Function(Transaction txn) action,
  ) async {
    checkNotClosed();
    if (openTransaction is SqfliteFfiAsyncTransaction) {
      // During open, in its transaction.
      return await action(openTransaction as SqfliteFfiAsyncTransaction);
    }
    return _runTransaction(
      action,
      (callback) => ffiAsyncDatabase.readTransaction(
        (rc) => callback(SqfliteFfiAsyncReadTransaction(this, rc)),
      ),
      keepResult: true,
    );
  }

  /// Runs [action] in the transaction of [runTransaction], which calls its
  /// callback with the transaction.
  ///
  /// As the other implementations, an error thrown by [action] reaches the
  /// caller as is (a ROLLBACK failing after it, as the action ended the
  /// transaction itself, is ignored by sqlite_async), the errors of the
  /// transaction itself (BEGIN, COMMIT) are database exceptions.
  ///
  /// With [keepResult] (read transaction, nothing to commit), the result of
  /// [action] is returned even when ending the transaction fails (the action
  /// ended it itself).
  Future<T> _runTransaction<T>(
    Future<T> Function(Transaction txn) action,
    Future<T> Function(Future<T> Function(SqfliteTransaction txn) callback)
    runTransaction, {
    bool keepResult = false,
  }) async {
    Object? actionError;
    StackTrace? actionStackTrace;
    var actionDone = false;
    T? actionResult;
    try {
      return await runTransaction((txn) async {
        try {
          var result = await runZoned(
            () => action(txn),
            zoneValues: {_transactionZoneKey: this},
          );
          actionResult = result;
          actionDone = true;
          return result;
        } catch (e, st) {
          actionError = e;
          actionStackTrace = st;
          rethrow;
        }
      });
    } catch (e, st) {
      if (actionError != null) {
        Error.throwWithStackTrace(actionError!, actionStackTrace!);
      }
      if (keepResult && actionDone) {
        return actionResult as T;
      }
      Error.throwWithStackTrace(ffiWrapAnyException(e), st);
    }
  }

  Future<List<Map<String, Object?>>> _select(
    sqlite_async.SqliteReadContext wc,
    String sql,
    List<Object?>? arguments,
  ) async {
    var resultSet = await wc.getAll(sql, _fixArguments(arguments));
    return SqfliteResultSet(resultSet);
  }

  @override
  Future<List<Map<String, Object?>>> txnRawQuery(
    SqfliteTransaction? txn,
    String sql,
    List<Object?>? arguments,
  ) async {
    return _wrapFfiAsyncCall(
      () {
        return _select(_readContext(txn), sql, arguments);
      },
      sql: sql,
      arguments: arguments,
    );
  }

  /// Execute a raw SELECT command by page.
  /// TODO not supported yet
  @override
  Future<SqfliteQueryCursor> txnRawQueryCursor(
    SqfliteTransaction? txn,
    String sql,
    List<Object?>? arguments,
    int pageSize,
  ) {
    // Errors wrapped like txnRawQuery.
    return _wrapFfiAsyncCall(
      () async {
        var results = await _select(_readContext(txn), sql, arguments);
        return SqfliteQueryCursor(this, txn, null, results);
      },
      sql: sql,
      arguments: arguments,
    );
  }

  List<Object?> _fixArguments(List<Object?>? arguments) {
    return arguments ?? const <Object?>[];
  }

  /// Runs [action], its error as a database exception, with [sql] and
  /// [arguments] when given (as the other implementations).
  Future<T> _wrapFfiAsyncCall<T>(
    Future<T> Function() action, {
    String? sql,
    List<Object?>? arguments,
  }) async {
    var pending = Completer<void>();
    _pendingCalls.add(pending.future);
    try {
      return await action();
    } catch (e, st) {
      var exception = ffiWrapAnyException(e);
      if (sql != null) {
        exception.sql ??= sql;
        exception.sqlArguments ??= arguments;
      }
      Error.throwWithStackTrace(exception, st);
    } finally {
      _pendingCalls.remove(pending.future);
      pending.complete();
    }
  }

  sqlite_async.SqliteWriteContext _writeContext(SqfliteTransaction? txn) {
    if (txn is SqfliteFfiAsyncReadTransaction) {
      throw SqfliteFfiException(
        code: internalErrorCode,
        message: 'read transaction cannot be used for write',
      );
    }
    return (txn as SqfliteFfiAsyncTransaction?)?.writeContext ??
        ffiAsyncDatabase;
  }

  sqlite_async.SqliteReadContext _readContext(SqfliteTransaction? txn) {
    if (txn is SqfliteFfiAsyncReadTransaction) {
      return txn.readContext;
    }
    return _writeContext(txn);
  }

  Future<T> _writeTransaction<T>(
    SqfliteTransaction? txn,
    Future<T> Function(sqlite_async.SqliteWriteContext writeContext) action, {
    String? sql,
    List<Object?>? arguments,
  }) {
    if (txn == null) {
      return _wrapFfiAsyncCall(
        () async {
          return await ffiAsyncDatabase.writeTransaction(action);
        },
        sql: sql,
        arguments: arguments,
      );
    } else {
      return _wrapFfiAsyncCall(
        () async {
          return await action(_writeContext(txn));
        },
        sql: sql,
        arguments: arguments,
      );
    }
  }

  @override
  Future<T> txnExecute<T>(
    SqfliteTransaction? txn,
    String sql,
    List<Object?>? arguments, {
    bool? beginTransaction,
  }) {
    // devPrint('txnExecute $sql $arguments');
    if (txn is SqfliteFfiAsyncReadTransaction) {
      // On its read-only connection: a write fails (SQLITE_READONLY), a
      // pragma or a ROLLBACK runs.
      return _wrapFfiAsyncCall(
        () async {
          var result = await txn.readContext.getAll(
            sql,
            _fixArguments(arguments),
          );
          return result as T;
        },
        sql: sql,
        arguments: arguments,
      );
    }
    return _writeTransaction<T>(
      txn,
      (wc) async {
        var result = await wc.execute(sql, _fixArguments(arguments));
        return result as T;
      },
      sql: sql,
      arguments: arguments,
    );
  }

  //}

  Future<int> _insert(
    sqlite_async.SqliteWriteContext wc,
    String sql,
    List<Object?>? arguments,
  ) async {
    // Result is empty list
    await wc.execute(sql, _fixArguments(arguments));

    var result = await wc.get(
      'SELECT last_insert_rowid() as rowid, changes() as count',
    );
    // devPrint('insert $result');
    var count = result['count'] as int;
    if (count > 0) {
      return result['rowid'] as int;
    } else {
      return 0;
    }
  }

  @override
  Future<int> txnRawInsert(
    SqfliteTransaction? txn,
    String sql,
    List<Object?>? arguments,
  ) async {
    // devPrint('txnRawInsert $sql $arguments');
    return _writeTransaction<int>(
      txn,
      (wc) async {
        return _insert(wc, sql, arguments);
      },
      sql: sql,
      arguments: arguments,
    );
  }

  @override
  Future<List<Object?>> txnApplyBatch(
    SqfliteTransaction? txn,
    SqfliteBatch batch, {
    bool? noResult,
    bool? continueOnError,
  }) {
    return _writeTransaction(txn, (wc) async {
      var results = <Object?>[];

      void addResult(Object? result) {
        if (noResult != true) {
          results.add(result);
        }
      }

      for (var operation in batch.operations) {
        try {
          switch (operation.type) {
            case SqliteSqlCommandType.insert:
              addResult(await _insert(wc, operation.sql, operation.arguments));
              break;
            case SqliteSqlCommandType.update:
              addResult(
                await _updateOrDelete(wc, operation.sql, operation.arguments),
              );
              break;

            case SqliteSqlCommandType.delete:
              addResult(
                await _updateOrDelete(wc, operation.sql, operation.arguments),
              );
              break;
            case SqliteSqlCommandType.execute:
              await wc.execute(
                operation.sql,
                _fixArguments(operation.arguments),
              );
              addResult(null);
            case SqliteSqlCommandType.query:
              addResult(await _select(wc, operation.sql, operation.arguments));
              break;
          }
        } catch (e) {
          if (continueOnError ?? false) {
            addResult(ffiWrapAnyException(e));
            continue;
          } else {
            rethrow;
          }
        }
      }
      return results;
    });
  }

  /// for Update sql query
  /// returns the update count
  @override
  Future<int> txnRawUpdate(
    SqfliteTransaction? txn,
    String sql,
    List<Object?>? arguments,
  ) => _txnRawUpdateOrDelete(txn, sql, arguments);

  /// for Delete sql query
  /// returns the delete count
  @override
  Future<int> txnRawDelete(
    SqfliteTransaction? txn,
    String sql,
    List<Object?>? arguments,
  ) => _txnRawUpdateOrDelete(txn, sql, arguments);

  Future<int> _txnRawUpdateOrDelete(
    SqfliteTransaction? txn,
    String sql,
    List<Object?>? arguments,
  ) {
    return _writeTransaction<int>(
      txn,
      (wc) async {
        // Result is empty list
        return await _updateOrDelete(wc, sql, arguments);
      },
      sql: sql,
      arguments: arguments,
    );
  }

  Future<int> _updateOrDelete(
    sqlite_async.SqliteWriteContext wc,
    String sql,
    List<Object?>? arguments,
  ) async {
    // Result is empty list
    await wc.execute(sql, _fixArguments(arguments));

    var result = await wc.get('SELECT changes() as count');
    // devPrint('insert $result');
    return result['count'] as int;
  }

  /// Copies the committed changes of the WAL file into the database file,
  /// so that the file alone holds the whole database (`readDatabaseBytes`).
  Future<void> checkpoint() {
    checkNotClosed();
    return _wrapFfiAsyncCall(() async {
      await ffiAsyncDatabase.writeLock((wc) async {
        await wc.execute('PRAGMA wal_checkpoint(FULL)');
      });
    });
  }

  /// Called by the base close implementation (which marks the database as
  /// closed first so that any later access fails with a database_closed error
  /// instead of reaching the underlying sqlite_async database while it is
  /// shutting down).
  ///
  /// As the other implementations, the calls made before close complete first
  /// (sqlite_async would abort them), but when closing from a transaction
  /// action, which they could wait for.
  @override
  Future<void> invokeCloseDatabase(int databaseId) async {
    if (!_inTransactionAction) {
      await Future.wait(_pendingCalls.toList());
    }
    await ffiAsyncDatabase.close();
  }
}

/// Result set implementation.
class SqfliteResultSet extends ListBase<Map<String, Object?>> {
  /// Result set implementation.
  SqfliteResultSet(this.resultSet);

  /// Result set data.
  final sqlite3.ResultSet resultSet;

  @override
  int get length => resultSet.length;

  @override
  Map<String, Object?> operator [](int index) {
    return resultSet[index];
  }

  @override
  void operator []=(int index, Map<String, Object?> value) {
    throw UnsupportedError('Read-only');
  }

  @override
  set length(int newLength) {
    throw UnsupportedError('Read-only');
  }
}
