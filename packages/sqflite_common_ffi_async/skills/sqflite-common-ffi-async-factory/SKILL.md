---
name: sqflite-common-ffi-async-factory
description: >-
  Use when using package:sqflite_common_ffi_async, the experimental sqflite
  DatabaseFactory built on sqlite_async (PowerSync) for desktop and the Dart
  VM: databaseFactoryFfiAsync, databaseFactoryFfiAsyncTest, readTransaction
  and concurrent reads, how it differs from sqflite_common_ffi
  (databaseFactoryFfi), what falls back to plain ffi (in-memory, read-only),
  and its limitations (no logger, WAL files, io only).
---

# sqflite_common_ffi_async: sqflite API on top of sqlite_async

`package:sqflite_common_ffi_async` exposes the sqflite `DatabaseFactory` /
`Database` API backed by `package:sqlite_async` (a connection pool with one
writer and several readers) instead of the single background isolate of
`sqflite_common_ffi`. Use it on Linux, macOS, Windows (Dart VM or Flutter
desktop) when reads must not wait behind writes. It is experimental (1.0.x).

```dart
import 'package:sqflite_common_ffi/sqflite_ffi.dart' show sqfliteFfiInit;
import 'package:sqflite_common_ffi_async/sqflite_ffi_async.dart';

Future<void> main() async {
  sqfliteFfiInit();
  var db = await databaseFactoryFfiAsync.openDatabase('example.db');
  await db.execute('CREATE TABLE IF NOT EXISTS Product (id INTEGER PRIMARY KEY, title TEXT)');
  await db.insert('Product', {'title': 'Product 1'});
  print(await db.query('Product'));
  await db.close();
}
```

## Guidelines

* Depend on both `sqflite_common_ffi_async` and `sqflite_common_ffi` (the
  async package delegates some operations to it). Import
  `package:sqflite_common_ffi_async/sqflite_ffi_async.dart`; it re-exports
  `package:sqflite_common/sqflite.dart` (`Database`, `OpenDatabaseOptions`,
  `inMemoryDatabasePath`, global `databaseFactory`...). `sqfliteFfiInit`
  comes from `package:sqflite_common_ffi/sqflite_ffi.dart`; call it once at
  startup (Windows setup, no-op elsewhere).
* Public API: `databaseFactoryFfiAsync` (tag `ffi_async`) and
  `databaseFactoryFfiAsyncTest` (tag `ffi_async_test`, a second independent
  factory instance for tests). Everything else is under `src/`.
* The `Database` API (`query`, `insert`, `transaction`, `batch`,
  `OpenDatabaseOptions` callbacks) is the standard sqflite one, documented by
  the `sqflite` / `sqflite_common` skills. Code written against
  `DatabaseFactory` works unchanged; only the factory differs.
* What `sqlite_async` adds:
  * `db.readTransaction((txn) async { ... })` runs on a read connection
    concurrently with writes. Only reads are allowed inside: a write through
    that `txn` throws a `DatabaseException` ("read transaction cannot be used
    for write"). On the other sqflite implementations `readTransaction` is a
    normal transaction rolled back at the end: same code, but no concurrency.
  * Calling a `db` method (instead of `txn`) inside a transaction throws a
    `DatabaseException` (sqlite_async `LockError`) at once, where the other
    implementations wait forever.
  * `db.transaction(...)` is a `sqlite_async` write transaction. Several
    `transaction` calls from different callers are queued by the pool, not by
    sqflite, so reads issued outside a transaction are not blocked by a
    running write transaction.
* Falls back to `databaseFactoryFfi` (regular ffi, separate isolate):
  * `openDatabase(inMemoryDatabasePath)` (or `file::memory:`): in-memory
    databases come from `sqflite_common_ffi` (mainly for tests).
  * `openDatabase(path, options: OpenDatabaseOptions(readOnly: true))`.
  * `deleteDatabase(path)` and `getDatabasesPath()` (default is
    `<cwd>/.dart_tool/sqflite_common_ffi/databases`, relative paths resolve
    there).
* `singleInstance` (default true) works as elsewhere: the same `Database`
  for the same path. `deleteDatabase` of an open database closes it first
  (sqlite_async shares its connection pool by path in the process).
* The databases use WAL mode (`-wal` and `-shm` files next to the database,
  deleted by `deleteDatabase`); `readDatabaseBytes` of an open database
  checkpoints it first, so the bytes hold the last committed changes.
* The parent directory of a database file is created on open and on
  `writeDatabaseBytes`. Prefer absolute paths in applications.
* Limitations (from the package README and source):
  * No logger support (`SqfliteDatabaseFactoryLogger` wrappers are not
    wired in).
  * `queryCursor` / `rawQueryCursor` load the whole result set, no paging.
  * io only (`platforms: linux, macos, windows, android, ios`); no web: the
    web factory is unfinished (`getDatabasesPath`, `deleteDatabase`,
    `databaseExists` throw `UnimplementedError`).
  * After `close()`, any call fails with a `database_closed` error.
  * Each call made outside `transaction()` runs in a transaction of its own:
    `execute('BEGIN')` fails ("cannot start a transaction within a
    transaction"), a `SAVEPOINT` outside `transaction()` is released at once
    (the next `ROLLBACK TO` fails with "no such savepoint"; savepoints inside
    `transaction()` work), `PRAGMA foreign_keys = ON` has no effect (in
    `onConfigure` too), `onDatabaseDowngradeDelete` is not supported.
  * One statement per `execute`: two fail ("unexpected trailing statement"),
    nothing runs.
  * When SQLite rolls back the transaction itself (`INSERT OR ROLLBACK`,
    `RAISE(ROLLBACK)`), the next call and `transaction()` fail with
    "Transaction rolled back by earlier statement" (elsewhere: the next call
    fails with `transaction_closed`, `transaction()` completes).
  * The comparison with the other implementations:
    [transactions and savepoints](https://github.com/tekartik/sqflite/blob/master/sqflite/doc/transactions.md).
* For unit tests prefer `databaseFactoryFfi` from `sqflite_common_ffi` (see
  `sqflite-common-ffi-testing`) unless the test exercises `readTransaction`
  or concurrency behavior; then use `databaseFactoryFfiAsyncTest` with a
  file path and `deleteDatabase` in `setUp`.

## Examples

### Concurrent read during a long write transaction

```dart
import 'package:sqflite_common_ffi/sqflite_ffi.dart' show sqfliteFfiInit;
import 'package:sqflite_common_ffi_async/sqflite_ffi_async.dart';

Future<void> main() async {
  sqfliteFfiInit();
  var factory = databaseFactoryFfiAsync;
  await factory.deleteDatabase('concurrent.db'); // start empty
  var db = await factory.openDatabase(
    'concurrent.db',
    options: OpenDatabaseOptions(
      version: 1,
      onCreate: (db, _) => db.execute(
        'CREATE TABLE Item (id INTEGER PRIMARY KEY, name TEXT)',
      ),
    ),
  );

  var write = db.transaction((txn) async {
    await txn.insert('Item', {'name': 'slow'});
    await Future<void>.delayed(const Duration(milliseconds: 500));
    await txn.insert('Item', {'name': 'write'});
  });
  // Runs on a reader connection while the write transaction is open.
  var count = await db.readTransaction((txn) async {
    var rows = await txn.rawQuery('SELECT COUNT(*) AS c FROM Item');
    return rows.first['c'] as int;
  });
  await write;
  print(count); // 0: the write transaction had not committed yet
  await db.close();
}
```

### Test with the dedicated test factory

```dart
@TestOn('vm')
library;

import 'package:sqflite_common_ffi/sqflite_ffi.dart' show sqfliteFfiInit;
import 'package:sqflite_common_ffi_async/sqflite_ffi_async.dart';
import 'package:test/test.dart';

void main() {
  sqfliteFfiInit();
  final factory = databaseFactoryFfiAsyncTest;
  const path = 'ffi_async_test.db';

  setUp(() => factory.deleteDatabase(path));

  test('version and insert', () async {
    var db = await factory.openDatabase(
      path,
      options: OpenDatabaseOptions(
        version: 1,
        onCreate: (db, _) => db.execute('CREATE TABLE Test (id INTEGER PRIMARY KEY)'),
      ),
    );
    expect(await db.getVersion(), 1);
    expect(await db.insert('Test', {'id': 1}), 1);
    await db.close();
  });
}
```

### Selecting the factory per platform

```dart
import 'dart:io';

import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:sqflite_common_ffi_async/sqflite_ffi_async.dart';

DatabaseFactory pickFactory() {
  sqfliteFfiInit();
  if (Platform.isLinux || Platform.isMacOS || Platform.isWindows) {
    return databaseFactoryFfiAsync;
  }
  return databaseFactoryFfi;
}
```

## Common mistakes

* Writing inside `readTransaction`: throws. Use `transaction` for writes.
* Running `BEGIN` / `COMMIT` with `execute` (it fails here, and is a mistake
  with every implementation): use `transaction`.
* Expecting concurrent reads from `readTransaction` with `databaseFactoryFfi`
  or the `sqflite` plugin: there it is a normal transaction, run after the
  current one.
* Copying the database file of an open database: the last changes may still
  be in the `-wal` file, use `readDatabaseBytes`.
* Forgetting `sqfliteFfiInit()` on Windows.
* Using it on the web: use `sqflite_common_ffi_web` instead.
* Depending only on `sqflite_common_ffi_async` and importing
  `sqflite_common_ffi/sqflite_ffi.dart` transitively; declare both.
