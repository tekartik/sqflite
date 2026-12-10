import 'dart:async';
import 'dart:typed_data';

import 'package:sqflite_common/sqlite_api.dart';
// ignore: implementation_imports
import 'package:sqflite_common/src/open_options.dart';
// ignore: implementation_imports
import 'package:sqflite_common/src/path_utils.dart';

/// A factory opening the databases of [delegate] in write-ahead logging
/// (WAL) mode: `PRAGMA journal_mode = WAL` at each open, before the
/// `onConfigure` of the open, the other calls being those of [delegate].
class DatabaseFactoryFfiWal implements DatabaseFactory {
  /// The databases of [delegate], in write-ahead logging mode.
  DatabaseFactoryFfiWal({required this.delegate});

  /// The wrapped factory.
  final DatabaseFactory delegate;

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
  String toString() => 'wal($delegate)';
}
