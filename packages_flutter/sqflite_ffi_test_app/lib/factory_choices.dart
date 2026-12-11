// ignore: implementation_imports
import 'package:sqflite_common/src/database.dart' show SqfliteDatabase;
import 'package:sqflite_example_common/main.dart';
import 'package:sqflite_ffi/sqflite_ffi.dart';

/// Sets the write-ahead logging mode of a database being opened.
///
/// Not for a read-only database, where the pragma fails unless the file is
/// already in this mode, nor for an in-memory one.
Future<void> _walOnConfigure(Database db) async {
  if (db.path == inMemoryDatabasePath ||
      (db is SqfliteDatabase && db.options?.readOnly == true)) {
    return;
  }
  await db.setJournalMode('WAL');
}

/// [sqfliteDatabaseFactoryFfi] opening its databases in write-ahead logging
/// (WAL) mode: `PRAGMA journal_mode = WAL` at each open, before the
/// `onConfigure` of the open. A read-only or an in-memory database is opened
/// as [sqfliteDatabaseFactoryFfi] does.
///
/// It shares the sqflite isolate, the databases and the databases path of
/// [sqfliteDatabaseFactoryFfi], which `databaseFactoryFfiWal` (built on the
/// plain `databaseFactoryFfi`) does not.
final DatabaseFactory sqfliteDatabaseFactoryFfiWal = sqfliteDatabaseFactoryFfi
    .withDefaultOpenOptions(
      const DefaultOpenDatabaseOptions(onConfigure: _walOnConfigure),
    );

/// The factories of sqflite_ffi the example app can run on: the first page
/// of the app lists them.
final sqfliteFfiFactoryChoices = <ExampleFactoryChoice>[
  ExampleFactoryChoice(
    title: 'sqflite_ffi',
    description: 'sqfliteDatabaseFactoryFfi, the default',
    factory: () => sqfliteDatabaseFactoryFfi,
  ),
  ExampleFactoryChoice(
    title: 'sqflite_ffi WAL',
    description:
        'sqfliteDatabaseFactoryFfi with default open options: write-ahead '
        'logging set at each open',
    factory: () => sqfliteDatabaseFactoryFfiWal,
  ),
];
