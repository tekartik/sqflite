import 'dart:async';
import 'dart:typed_data';

import 'package:sqflite_common/sqlite_api.dart';
// ignore: implementation_imports
import 'package:sqflite_common/src/database.dart';
// ignore: implementation_imports
import 'package:sqflite_common/src/factory.dart';
// ignore: implementation_imports
import 'package:sqflite_common/src/open_options.dart';
// ignore: implementation_imports
import 'package:sqflite_common/src/path_utils.dart';

/// A factory opening the databases of [delegate] in write-ahead logging
/// (WAL) mode: `PRAGMA journal_mode = WAL` at each open, before the
/// `onConfigure` of the open, the other calls being those of [delegate].
///
/// A factory of sqflite as [delegate] is, so that it can be the global
/// `databaseFactory`: the databases are created by [delegate], whose
/// internal calls are forwarded as is.
class DatabaseFactoryFfiWal implements SqfliteDatabaseFactory {
  /// The databases of [delegate], in write-ahead logging mode.
  DatabaseFactoryFfiWal({required this.delegate});

  /// The databases of [factory], an ffi factory, in write-ahead logging mode.
  DatabaseFactoryFfiWal.of(DatabaseFactory factory)
    : delegate = factory as SqfliteDatabaseFactory;

  /// The wrapped factory.
  final SqfliteDatabaseFactory delegate;

  @override
  Future<Database> openDatabase(String path, {OpenDatabaseOptions? options}) {
    // Not for a read-only database, where the pragma fails unless the file is
    // already in this mode, nor for an in-memory one.
    if (options?.readOnly == true || isInMemoryDatabasePath(path)) {
      return delegate.openDatabase(path, options: options);
    }
    var openOnConfigure = options?.onConfigure;
    return delegate.openDatabase(
      path,
      // A SqfliteOpenDatabaseOptions, which the factory expects, keeping
      // every field of the options of the open.
      options: SqfliteOpenDatabaseOptions(
        version: options?.version,
        onConfigure: (db) async {
          await db.setJournalMode('WAL');
          await openOnConfigure?.call(db);
        },
        onCreate: options?.onCreate,
        onUpgrade: options?.onUpgrade,
        onDowngrade: options?.onDowngrade,
        onOpen: options?.onOpen,
        readOnly: options?.readOnly,
        singleInstance: options?.singleInstance,
        rollbackActiveTransactionOnOpen: options is SqfliteOpenDatabaseOptions
            ? options.rollbackActiveTransactionOnOpen
            : null,
      ),
    );
  }

  @override
  Future<String> getDatabasesPath() => delegate.getDatabasesPath();

  @override
  Future<void> setDatabasesPath(String path) => delegate.setDatabasesPath(path);

  @override
  Future<void> deleteDatabase(String path) => delegate.deleteDatabase(path);

  @override
  Future<bool> databaseExists(String path) => delegate.databaseExists(path);

  @override
  Future<void> writeDatabaseBytes(String path, Uint8List bytes) =>
      delegate.writeDatabaseBytes(path, bytes);

  @override
  Future<Uint8List> readDatabaseBytes(String path) =>
      delegate.readDatabaseBytes(path);

  @override
  Future<T> invokeMethod<T>(String method, [Object? arguments]) =>
      delegate.invokeMethod<T>(method, arguments);

  @override
  Future<T> wrapDatabaseException<T>(Future<T> Function() action) =>
      delegate.wrapDatabaseException<T>(action);

  @override
  SqfliteDatabase newDatabase(
    SqfliteDatabaseOpenHelper openHelper,
    String path,
  ) => delegate.newDatabase(openHelper, path);

  @override
  void removeDatabaseOpenHelper(String path) =>
      delegate.removeDatabaseOpenHelper(path);

  @override
  Future<void> closeDatabase(SqfliteDatabase database) =>
      delegate.closeDatabase(database);

  @override
  String toString() => 'wal($delegate)';
}
