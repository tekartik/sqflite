---
name: sqflite-common-ffi-web-options
description: >-
  Use when customizing or debugging sqflite on the web with
  package:sqflite_common_ffi_web beyond the default factory:
  createDatabaseFactoryFfiWeb, SqfliteFfiWebOptions (sqlite3WasmUri and
  encryption with sqlite3mc.wasm and sqfliteFfiWebEncryptedDatabasePath,
  sharedWorkerUri, indexedDbName, inMemory, opfs, forceAsBasicWorker), OPFS
  storage (databaseFactoryFfiWebOpfs, sqfliteFfiWebOpfsSupported), serving
  sqlite3.wasm and sqflite_sw.js from another location or name, the
  sw_js_file pubspec override, several isolated IndexedDB stores,
  sqfliteFfiWebLoadSqlite3Wasm and sqfliteFfiWebStartSharedWorker,
  SqfliteFfiWebContext, sqliteFfiWebDebugWebWorker, and inspecting the worker
  in Chrome (chrome://inspect/#workers).
---

# sqflite_common_ffi_web: custom factories, options and debugging

The default `databaseFactoryFfiWeb` loads `sqflite_sw.js` and `sqlite3.wasm`
relative to the page and stores everything in the IndexedDB database
`sqflite_databases`. `createDatabaseFactoryFfiWeb` builds a factory with other
locations, another store name or no worker. Basic setup is covered by
`sqflite-common-ffi-web-setup`.

```dart
import 'package:sqflite_common_ffi_web/sqflite_ffi_web.dart';

final databaseFactoryCustomWeb = createDatabaseFactoryFfiWeb(
  options: SqfliteFfiWebOptions(
    sharedWorkerUri: Uri.parse('/assets/sqflite_sw.js'),
    sqlite3WasmUri: Uri.parse('/assets/sqlite3.wasm'),
    indexedDbName: 'my_app_databases',
  ),
);
```

## Guidelines

### createDatabaseFactoryFfiWeb

* Signature: `createDatabaseFactoryFfiWeb({SqfliteFfiWebOptions? options,
  bool noWebWorker = false, String? tag})`. Web only; on io it throws
  `UnsupportedError`.
* Create the factory once (top-level `final` or a singleton). Each factory
  starts its own worker connection / wasm instance on first use, guarded by a
  lock, and keeps it for the life of the page.
* `noWebWorker: true` loads the wasm in the main thread using the same
  options (`sqlite3WasmUri`, `indexedDbName`, `inMemory`); `sharedWorkerUri`
  is ignored. `databaseFactoryFfiWebNoWebWorker` is this with default
  options. The factories of a page share the sqflite state (the open
  databases by path, the handler of the last initialized no worker
  factory): use one no worker configuration per page, not mixed with worker
  factories.
* `tag` (default `ffi_web`) only labels the factory in logs and
  `toString()`.
* Options are sent to the worker before the first database call
  (`setWebOptions`) and the worker loads the wasm and opens the IndexedDB
  store once, at its first database call. A shared worker is keyed by its
  script URL and serves every tab and every factory using that URL, so
  options arriving later (another tab, a second factory with the same
  `sharedWorkerUri`) do not change a running worker. Use one option set per
  worker script; for a different `indexedDbName` or `sqlite3WasmUri` use a
  different `sharedWorkerUri` (a copy of the worker file, or the same file
  with a query: `sqflite_sw.js?wasm=sqlite3mc`) or `noWebWorker: true`.

### SqfliteFfiWebOptions

* `sqlite3WasmUri` (default `sqlite3.wasm` relative to the page in
  no-worker mode, and relative to the worker script otherwise). Use an
  absolute path (`/sqlite3.wasm`) when the app is served from nested routes.
  `Uri.parse('sqlite3mc.wasm')` (fetched by `setup --sqlite3mc`) encrypts:
  open `sqfliteFfiWebEncryptedDatabasePath('my.db', options: options)`
  (`file:my.db?vfs=multipleciphers-indexeddb`, `multipleciphers-sqflite-opfs`
  with `opfs: true`, `multipleciphers-dart-memory` with `inMemory: true`;
  `databaseFactoryFfiWebOpfs` loads `sqlite3.wasm`, so set `opfs: true` in
  these options) and run
  `PRAGMA key = '...'` in `onConfigure`. Without the `vfs` parameter
  `PRAGMA key` fails (`Encryption is not supported by the VFS`); with
  `sqlite3.wasm` the `vfs` fails (`no such vfs`) but a `PRAGMA key` alone is
  ignored and the database is stored in clear. A wrong password fails the
  open (`file is not a database`); double the quotes of the password
  (an SQL string). `PRAGMA rekey = '...'` changes the password of the
  open database (`''` removes it, and it encrypts a plain one opened on
  the cipher `vfs`). The helpers (`deleteDatabase`,
  `databaseExists`, `read/writeDatabaseBytes`) take the name or the uri.
* `sharedWorkerUri` (default `sqflite_sw.js`): the worker script produced by
  setup. Rename or version it (`sqflite_sw_v2.js`) to force browsers to
  reload the worker after a package upgrade; the setup output name can be
  fixed in the app `pubspec.yaml`:

  ```yaml
  sqflite:
    sqflite_common_ffi_web:
      sw_js_file: sqflite_sw_v2.js
  ```

  then re-run `dart run sqflite_common_ffi_web:setup` and pass the same name
  in `sharedWorkerUri`.
* `indexedDbName` (default `sqflite_databases`): the IndexedDB database
  hosting the virtual file system. Factories with different names and
  different worker files (see above) are isolated stores, for example
  production data vs. a scratch store (not two no worker factories of the
  same page).
* `inMemory: true`: nothing is persisted, the databases live in memory until
  the page (or the worker) goes away; `indexedDbName` is ignored (up to
  1.2.0+1 the option was ignored and the databases went to IndexedDB). For a
  single temporary database, `inMemoryDatabasePath` as the path is enough.
* `opfs: true` (1.3.0, also the ready-made `databaseFactoryFfiWebOpfs`): each
  database is stored in its own directory of the origin private file system
  instead of IndexedDB, on disk rather than as an in-memory image. The page's
  OPFS factories then share a dedicated worker, kept across hot restarts
  (OPFS synchronous access handles only exist in dedicated workers), so not
  with `noWebWorker: true` (`ArgumentError`), and a database opened in one
  tab cannot be opened in another until it is closed there or that tab's
  worker goes away (`NoModificationAllowedError`).
  `ATTACH DATABASE` of a database the factory has not opened fails, and
  `indexedDbName` is ignored. A `sqflite_sw.js` built before 1.3.0 is
  rejected with a hint to run setup again.
  * Choose the factory with `await sqfliteFfiWebOpfsSupported()` (pass the
    same `options:` for a custom worker url): asked to the worker, false in an
    insecure context, without synchronous access handles or when OPFS is
    refused (private browsing). No synchronous check exists: the page does
    not see the synchronous access handles. Decide once: never fall back to
    the IndexedDB factory after a failed open or a locked database, it holds
    other databases (nothing is migrated; `readDatabaseBytes()` /
    `writeDatabaseBytes()` to move one).
  * Chrome bug: leaving or reloading a page while a database is being written
    can freeze the tab a few times in a hundred (headless Chrome 157); the
    data stays intact and the database opens again once the tab is closed.
* `forceAsBasicWorker` is `@visibleForTesting` (used by
  `databaseFactoryFfiWebBasicWebWorker`): forces a dedicated `Worker`
  instead of a `SharedWorker`. Do not set it in application code.
* `SqfliteFfiWebOptionsExt.toMap()` serializes options (useful for logging).

### Lower-level entry points

* `sqfliteFfiWebLoadSqlite3Wasm(options)` opens the IndexedDB file system
  (an in-memory one with `inMemory: true`),
  fetches the wasm and returns a `SqfliteFfiWebContext` (main thread, what
  `noWebWorker` does). `sqfliteFfiWebStartSharedWorker(options)` spawns the
  shared (or basic) worker and returns a context that forwards messages.
  Both are only needed to build a custom worker or to preload; normal code
  uses the factories.
* `SqfliteFfiWebContext` exposes `options`; the web-only extension adds `fs`
  (`VirtualFileSystem` from `package:sqlite3/wasm.dart`), `wasmSqlite3`,
  `sharedWorker` and `sendRawMessage(message)`. The extension lives in
  `src/` and is not part of the public export; treat it as unstable.

### Debugging

* Set `sqliteFfiWebDebugWebWorker = true` (setter is `@Deprecated('testing
  only')`; ignore the warning in a debug build) before the first call to log
  every message sent to and received from the worker (`main_send:` /
  `main_recv:`) and worker start-up steps.
* Inspect the shared worker (console, breakpoints, network) in Chrome at
  `chrome://inspect/#workers`. Application > IndexedDB shows the
  `sqflite_databases` store. The wasm a worker loaded: in its console,
  `performance.getEntriesByType('resource').map(e => e.name)` (its
  Network tab only shows the requests made once opened); from the app,
  `PRAGMA cipher` returns a row only with `sqlite3mc.wasm`.
* The database is tied to the origin including the port: keep the same dev
  server port between runs.
* A failure at the first call with the console error "An error occurred
  while initializing the web worker" means the worker script could not be
  loaded (wrong `sharedWorkerUri`, setup not run, file not deployed); the
  message names the URL tried.
* A missing, wrong or outdated `sqlite3.wasm` fails the database call with
  an error naming the wasm url and the IndexedDB name (up to 1.2.0+1 the
  worker answered `null`: `unsupported result null`); re-run setup with
  `--force` or `--sqlite3-wasm-url` for the wasm matching the resolved
  `sqlite3` version.

## Examples

### App served under a sub path with versioned worker

```dart
import 'package:sqflite_common/sqlite_api.dart';
import 'package:sqflite_common_ffi_web/sqflite_ffi_web.dart';

// Files deployed as /app/sqflite_sw_v2.js and /app/sqlite3.wasm
final DatabaseFactory appDatabaseFactory = createDatabaseFactoryFfiWeb(
  options: SqfliteFfiWebOptions(
    sharedWorkerUri: Uri.parse('/app/sqflite_sw_v2.js'),
    sqlite3WasmUri: Uri.parse('/app/sqlite3.wasm'),
  ),
);

Future<Database> openAppDatabase() =>
    appDatabaseFactory.openDatabase('app.db');
```

### Separate IndexedDB store for tests or scratch data

```dart
import 'package:sqflite_common/sqlite_api.dart';
import 'package:sqflite_common_ffi_web/sqflite_ffi_web.dart';

// web/sqflite_sw_scratch.js is a copy of web/sqflite_sw.js: a distinct
// worker URL gives a distinct worker, so it can use its own store.
final DatabaseFactory scratchFactory = createDatabaseFactoryFfiWeb(
  options: SqfliteFfiWebOptions(
    sharedWorkerUri: Uri.parse('sqflite_sw_scratch.js'),
    indexedDbName: 'scratch_databases',
  ),
  tag: 'ffi_web_scratch',
);

Future<void> resetScratch() async {
  // Same name as production but a different store: no collision.
  await scratchFactory.deleteDatabase('app.db');
}
```

### Main thread factory with a custom wasm location

```dart
import 'package:sqflite_common_ffi_web/sqflite_ffi_web.dart';

final toolFactory = createDatabaseFactoryFfiWeb(
  noWebWorker: true,
  options: SqfliteFfiWebOptions(sqlite3WasmUri: Uri.parse('/wasm/sqlite3.wasm')),
);
```

### Enabling worker message logging in debug builds

```dart
import 'package:flutter/foundation.dart' show kDebugMode, kIsWeb;
import 'package:sqflite_common_ffi_web/sqflite_ffi_web.dart';

void enableSqfliteWebLogs() {
  if (kIsWeb && kDebugMode) {
    // ignore: deprecated_member_use
    sqliteFfiWebDebugWebWorker = true;
  }
}
```

## Common mistakes

* Creating a new factory per call: each one spins up its own worker
  connection; keep one instance.
* Opening the same database with `singleInstance: false`: not supported on
  the web (`ArgumentError`), the virtual file system has no locking between
  connections (see the setup skill, Limitations).
* Changing `indexedDbName` after users have data: the old store is
  orphaned, data appears lost.
* Two factories with different `indexedDbName` but the same worker script:
  both talk to the same running worker and the same store.
* Setting `sharedWorkerUri` without deploying a file at that URL, or
  changing the setup output name without updating the option (or the
  reverse).
* Expecting `inMemory: true` on a shared worker already started by another
  factory or tab with other options: the worker keeps its first options.
* Using `forceAsBasicWorker` in production code.
* Reading `SqfliteFfiWebContext.fs` from application code (unstable, `src/`).
