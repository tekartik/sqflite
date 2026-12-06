# sqflite_common_ffi_web

The [sqflite](https://pub.dev/packages/sqflite) API on the web: SQLite
compiled to WebAssembly ([sqlite3](https://pub.dev/packages/sqlite3), thanks
Simon Binder), the databases stored in IndexedDB.

[![pub package](https://img.shields.io/pub/v/sqflite_common_ffi_web.svg)](https://pub.dev/packages/sqflite_common_ffi_web)

- Same API as `sqflite` (`openDatabase`, `Database`, `Transaction`, `Batch`...),
  see the [sqflite documentation](https://pub.dev/packages/sqflite) for the API
  and its common pitfalls.
- Persistent (IndexedDB) and cross-tab safe (SQLite runs in a shared worker).
- Flutter web and Dart web apps, dart2js and dart2wasm
  (`flutter build web --wasm`).
- Web only: on Android, iOS and macOS use the `sqflite` plugin, on Linux,
  Windows and the Dart VM use
  [sqflite_common_ffi](https://pub.dev/packages/sqflite_common_ffi).

## Getting started

From the project folder (the one containing the `web` folder, also for a
Flutter app):

```bash
dart pub add sqflite_common_ffi_web
# Creates web/sqlite3.wasm and web/sqflite_sw.js
dart run sqflite_common_ffi_web:setup
```

The app needs these 2 files next to its `index.html`: `sqlite3.wasm` (SQLite)
and `sqflite_sw.js` (the shared worker running it). Put them in source control,
or run the setup in your build/CI before building the web app.

```dart
import 'package:sqflite_common/sqlite_api.dart';
import 'package:sqflite_common_ffi_web/sqflite_ffi_web.dart';

Future<void> main() async {
  var factory = databaseFactoryFfiWeb;
  var db = await factory.openDatabase(
    'my_db.db',
    options: OpenDatabaseOptions(
      version: 1,
      onCreate: (db, version) async {
        await db.execute('CREATE TABLE Test (id INTEGER PRIMARY KEY, name TEXT)');
      },
    ),
  );
  await db.insert('Test', {'name': 'hello'});
  print(await db.query('Test')); // in the browser console
  await db.close();
}
```

On the web a database path is only a name: there is no file system and
`getDatabasesPath()` returns `/`. `my_db.db`, `./my_db.db` and `/my_db.db` are
the same database (`db.path` is `/my_db.db`).

A `file:` uri is opened as a uri, as `sqflite_common_ffi` does on io, so its
parameters apply (`file:my_db.db?vfs=...`, see [Encryption](#encryption)).
`file:my_db.db` is the same file as `my_db.db` but another `db.path` (the
uri): open a database under one of them only, both at the same time are two
connections (see
[One connection per database](#one-connection-per-database-singleinstance-false-not-supported)).

### Flutter: the same code on mobile and on the web

Set the default factory once in `main()`, before opening any database; the
rest of the `sqflite` code is unchanged:

```dart
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:sqflite/sqflite.dart';
import 'package:sqflite_common_ffi_web/sqflite_ffi_web.dart';

Future<void> main() async {
  if (kIsWeb) {
    databaseFactory = databaseFactoryFfiWeb;
  }
  runApp(const SizedBox());
}

/// Anywhere in your app: relative to getDatabasesPath() on mobile, a name on
/// the web.
Future<Database> openMyDatabase() {
  return openDatabase(
    'my_db.db',
    version: 1,
    onCreate: (db, version) async {
      await db.execute('CREATE TABLE Test (id INTEGER PRIMARY KEY, name TEXT)');
    },
  );
}
```

For Windows and Linux too, see
[one code base for mobile, desktop and web](https://github.com/tekartik/sqflite/blob/master/sqflite/README.md#one-code-base-for-mobile-desktop-and-web).

## Which factory

| Factory | SQLite runs | Files needed | Use it for |
|---|---|---|---|
| `databaseFactoryFfiWeb` | in a shared worker (a basic worker when shared workers are not available, Android Chrome) | `sqlite3.wasm`, `sqflite_sw.js` | apps (default) |
| `databaseFactoryFfiWebOpfs` | in a dedicated worker, databases on disk (OPFS) | `sqlite3.wasm`, `sqflite_sw.js` | large databases, one tab at a time per database, see [OPFS storage](#opfs-storage-opt-in) |
| `databaseFactoryFfiWebNoWebWorker` | in the page | `sqlite3.wasm` | tools, demos, tests: a long query blocks the page, not safe across tabs |
| `createDatabaseFactoryFfiWeb(options: ...)` | as above | as above | other file locations or names, another IndexedDB name, an in memory store, [encryption](#encryption) (`SqfliteFfiWebOptions`) |

## Setup options

```bash
dart run sqflite_common_ffi_web:setup --help
```

- `--force`: rebuild the worker. The setup caches the worker per version of
  `sqflite_common_ffi_web`: after upgrading `sqflite_common_ffi`,
  `sqflite_common` or `sqlite3` alone, run it with `--force` to get their fixes
  in the worker.
- `--sqlite3-wasm-url <url>`: download another `sqlite3.wasm`
  ([releases](https://github.com/simolus3/sqlite3.dart/releases)), for example
  the one matching a newer `sqlite3` package. By default the setup downloads
  the release known to work with this version.
- `--sqlite3mc`: fetch `sqlite3mc.wasm` too, for [encryption](#encryption).
- `--dir <dir>` (default `web`), `--no-sqlite3-wasm`, `--verbose`, and the
  project path as argument.

The same from Dart (io only): `setupSqfliteWebBinaries()` from
`package:sqflite_common_ffi_web/setup.dart`.

## Common mistakes

- Setup not run, or the files not deployed: the first database call fails,
  the browser console says `An error occurred while initializing the web
  worker` (missing `sqflite_sw.js`), or the error names the `sqlite3.wasm` url
  that could not be loaded.
- Debugging on a different port each time: the IndexedDB storage is per origin,
  port included (`localhost:8080` is not `localhost:8081`). Use
  `flutter run -d chrome --web-port 8080`.
- `OpenDatabaseOptions(singleInstance: false)` for a persistent database: not
  supported, `openDatabase` throws an `ArgumentError` (see below).
- Using `databaseFactoryFfiWeb` outside the web: it throws an
  `UnsupportedError`, guard it with `kIsWeb`.
- Importing only `sqflite_ffi_web.dart`: `Database` and `OpenDatabaseOptions`
  come from `package:sqflite_common/sqlite_api.dart` (or `sqflite`).

## Encryption

`sqlite3mc.wasm` (SQLite3 Multiple Ciphers, from the same
[sqlite3 release](https://github.com/simolus3/sqlite3.dart/releases) as
`sqlite3.wasm`) encrypts the databases. The setup fetches it next to
`sqlite3.wasm`:

```bash
dart run sqflite_common_ffi_web:setup --sqlite3mc
```

Once there, each later setup fetches it again, so that it matches the worker.

Load it instead of `sqlite3.wasm` and open the database on the cipher wrapper
of the file system, `multipleciphers-<vfs>`, named in a `file:` uri that
`sqfliteFfiWebEncryptedDatabasePath` builds for the storage of the options.
Set the password with `PRAGMA key` in `onConfigure`, before any other
statement:

```dart
var options = SqfliteFfiWebOptions(sqlite3WasmUri: Uri.parse('sqlite3mc.wasm'));
var factory = createDatabaseFactoryFfiWeb(options: options);
var db = await factory.openDatabase(
  // file:my.db?vfs=multipleciphers-indexeddb
  sqfliteFfiWebEncryptedDatabasePath('my.db', options: options),
  options: OpenDatabaseOptions(
    onConfigure: (db) => db.execute("PRAGMA key = 'my password'"),
  ),
);
```

| Storage | `vfs` parameter |
| --- | --- |
| IndexedDB (default, `noWebWorker: true` too) | `multipleciphers-indexeddb` |
| OPFS (`opfs: true` in the same options; `databaseFactoryFfiWebOpfs` loads `sqlite3.wasm`) | `multipleciphers-sqflite-opfs` |
| Memory (`inMemory: true`) | `multipleciphers-dart-memory` |

- Without the `vfs` parameter the database is opened on the plain file system
  and `PRAGMA key` fails with `Encryption is not supported by the VFS`.
- With `sqlite3.wasm` instead, the `vfs` parameter fails with `no such vfs`,
  but a `PRAGMA key` alone is ignored and the database is stored in clear:
  always name the `vfs`.
- A wrong or missing password fails the open with `file is not a database`.
- The password is an SQL string: double its quotes (`it''s`).
- `PRAGMA rekey = 'new password'` on the open database changes its
  password, `PRAGMA rekey = ''` removes it (the file is plain again), and
  on a plain database opened on the cipher `vfs` without a password, it
  encrypts it.
- `deleteDatabase`, `databaseExists`, `readDatabaseBytes` and
  `writeDatabaseBytes` take the file name (`my.db`) or the uri.
- A shared worker keeps the `sqlite3WasmUri` of its first use (see
  [One configuration per page or per worker](#one-configuration-per-page-or-per-worker)):
  an app that also opens databases with `sqlite3.wasm` gives the encrypted
  factory its own worker url, the same file with a query:
  `sharedWorkerUri: Uri.parse('sqflite_sw.js?wasm=sqlite3mc')`.
- `PRAGMA cipher` returns a row (the cipher, `chacha20` by default) with
  `sqlite3mc.wasm`, none with `sqlite3.wasm`. In Chrome, to see the wasm a
  shared worker loaded: `chrome://inspect/#workers`, inspect the worker and
  run `performance.getEntriesByType('resource').map(e => e.name)` in its
  console.
- Encryption on the web is experimental in `package:sqlite3`.
- Example page and tests (both wasm files):
  [sqflite_common_ffi_web_sqlite3mc_test](https://github.com/tekartik/sqflite/tree/master/packages_web/sqflite_common_ffi_web_sqlite3mc_test).

## Limitations

### One connection per database (`singleInstance: false` not supported)

All the databases of a factory are opened in a single sqlite3 (wasm) instance
using a single virtual file system (an in-memory image persisted in IndexedDB).
This virtual file system has no locking between connections, so two connections
to the same database file could each write their own version of the pages and
corrupt the database.

For this reason `OpenDatabaseOptions(singleInstance: false)` is not supported
for a persistent database and `openDatabase` throws an `ArgumentError`. Open
the database once (default `singleInstance: true`): subsequent calls to
`openDatabase` with the same path return the same instance. Only in-memory
databases (`inMemoryDatabasePath`) can be opened multiple times with
`singleInstance: false`, each connection being a private database.

### One configuration per page or per worker

The factories of a page share the sqflite state. Create each factory once,
and in a page use a single no worker configuration (`noWebWorker: true`), not
mixed with worker factories: two no worker factories with different
`indexedDbName` see the same databases. A shared worker keeps the options of
its first use: for another `indexedDbName` or `sqlite3.wasm`, use another worker
url (`sharedWorkerUri`): another file name, or the same file with a query
(`sqflite_sw.js?wasm=sqlite3mc`).

### Basic worker

When shared workers are not supported (Android Chrome), a basic web worker is
used. In this case it is not cross-tab safe.

### Hot restart

The worker (shared, or the OPFS one) outlives a hot restart, with the open
databases and a transaction left in progress. Since 1.3.1, when the page
opens such a database again after a hot restart, the transaction its previous
run left is rolled back, as the sqflite plugin does
(`OpenDatabaseOptions(rollbackActiveTransactionOnOpen: ...)`, true by default
in debug). Before, the database never opened again until every tab of the
site was closed. Another tab, or another factory of the page, never rolls it
back: its calls wait for the end of the transaction. The worker must be the
one of 1.3.1 or later (run the setup again).

### OPFS storage (opt-in)

New in 1.3.0. By default the databases live in an in-memory image persisted in
IndexedDB, so a database takes its size in memory, and more while the image
grows. `databaseFactoryFfiWebOpfs` stores each database in its own directory of
the origin private file system (OPFS) instead, on disk. Check that the browser
supports it, and fall back to the default factory only when it does not:

```dart
final factory = await sqfliteFfiWebOpfsSupported()
    ? databaseFactoryFfiWebOpfs
    : databaseFactoryFfiWeb;
```

`sqfliteFfiWebOpfsSupported()` asks the worker, the only place where OPFS
synchronous access handles exist (the page cannot see them, so there is no
synchronous check). It answers false in an insecure context (http other than
`localhost`), in a browser without synchronous access handles, or when the
browser refuses OPFS (some private browsing modes). It throws when
`sqflite_sw.js` is missing or was built before 1.3.0: run
`dart run sqflite_common_ffi_web:setup` again.

For other worker or `sqlite3.wasm` locations, use
`createDatabaseFactoryFfiWeb(options: SqfliteFfiWebOptions(opfs: true, ...))`
and check with `sqfliteFfiWebOpfsSupported(options: ...)`.

Before choosing it:

- **The two factories store different databases.** Decide once and keep the
  choice: do not switch to the IndexedDB factory after a failed open or a
  database locked by another tab, the app would see another, empty, set of
  databases. The databases of the IndexedDB store are not moved: export them
  with `readDatabaseBytes()` and import them with `writeDatabaseBytes()` if
  needed. `indexedDbName` is ignored.
- **One tab at a time per database.** A database is locked by the worker that
  opened it until it is closed or deleted, or the worker goes away with its
  page: opening it from another tab meanwhile fails with
  `NoModificationAllowedError`. The default factory shares one worker between
  tabs instead.
- **Chrome: leaving or reloading a page while it writes can freeze the tab.**
  A Chrome bug with OPFS synchronous access handles, not specific to sqflite:
  in our tests (headless Chrome 157), a few times in a hundred the next page
  never ran. The data stays intact, and the database opens again once the
  frozen tab is closed.
- The databases are handled by a dedicated worker, shared by the OPFS
  factories of the page and kept across hot restarts. It does not work with
  `noWebWorker: true` (`ArgumentError`).
- Deleting a database removes its directory. Only databases opened through the
  factory are stored: attaching any other database with `ATTACH DATABASE`
  fails.

### No file access

Use `databaseFactory.writeDatabaseBytes()` / `readDatabaseBytes()` to import or
export a database (see
[opening an asset database on the web](https://github.com/tekartik/sqflite/blob/master/packages_web/sqflite_common_ffi_web/doc/opening_asset_db_web.md)).
Relative names are always at the root (`setDatabasesPath()` does not apply to
them on the web).

## Status

This is still experimental: slower than native, not fully tested. See also
[sqlite3 versions](https://github.com/tekartik/sqflite/blob/master/packages_web/sqflite_common_ffi_web/doc/troubleshooting.md)
and [why a separate package](https://github.com/tekartik/sqflite/blob/master/packages_web/sqflite_common_ffi_web/doc/why_yet_another_package.md).
