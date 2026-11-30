import 'package:sqflite_common/sqlite_api.dart';

import 'database_factory_web.dart';
import 'web/load_sqlite_common.dart' show SqfliteFfiWebOptions;

/// The sqflite database factory for the web, using `package:sqlite3`
/// compiled to WebAssembly.
///
/// SQLite runs in a shared worker (a basic web worker when shared workers
/// are not available) and the databases are stored in IndexedDB.
///
/// It requires 2 files in the web folder, created by
/// `dart run sqflite_common_ffi_web:setup`: `sqlite3.wasm` and
/// `sqflite_sw.js`.
///
/// A database path is only a name (for example `my_db.db`). Use the factory
/// directly or set it as the global factory used by `openDatabase()`, once,
/// before opening any database:
///
/// ```dart
/// if (kIsWeb) {
///   databaseFactory = databaseFactoryFfiWeb;
/// }
/// var db = await openDatabase('my_db.db');
/// ```
///
/// `singleInstance: false` is not supported for a persistent database.
///
/// Web only.
DatabaseFactory get databaseFactoryFfiWeb => databaseFactoryFfiWebImpl;

/// The database factory to use for ffi web without web worker.
///
/// Only `sqlite3.wasm` is needed (no `sqflite_sw.js`).
///
/// Run in the main ui thread so long query could potentially hang. Not safe
/// when several tabs use the same database.
DatabaseFactory get databaseFactoryFfiWebNoWebWorker =>
    databaseFactoryFfiWebNoWebWorkerImpl;

/// Testing only.
DatabaseFactory get databaseFactoryFfiWebBasicWebWorker =>
    databaseFactoryFfiWebBasicWorkerImpl;

/// The sqflite database factory for the web keeping each database in the
/// origin private file system (OPFS), on disk, instead of an in-memory image
/// saved in IndexedDB: `createDatabaseFactoryFfiWeb` with
/// `SqfliteFfiWebOptions(opfs: true)`.
///
/// SQLite runs in a dedicated worker (`sqflite_sw.js`, built by
/// `dart run sqflite_common_ffi_web:setup` 1.3.0 or later), shared by the
/// OPFS factories of the page. A database can be open in one tab at a time:
/// another tab gets a `NoModificationAllowedError` until it is closed.
///
/// Check [sqfliteFfiWebOpfsSupported] first, and fall back to
/// [databaseFactoryFfiWeb] only when it answers false: the two factories
/// store different databases.
///
/// Web only.
DatabaseFactory get databaseFactoryFfiWebOpfs => databaseFactoryFfiWebOpfsImpl;

/// Whether this browser can store databases in OPFS, as
/// [databaseFactoryFfiWebOpfs] does: asked to its dedicated worker (or the
/// worker of [options], with `opfs: true`), the only place where OPFS
/// synchronous access handles exist. False in an insecure context (http
/// other than localhost), in a browser without synchronous access handles,
/// or when OPFS is refused (some private browsing modes).
///
/// Decide once and keep the choice: a database locked by another tab or a
/// failed open is not a reason to switch factories, which would show
/// another, empty, set of databases.
///
/// ```dart
/// final factory = await sqfliteFfiWebOpfsSupported()
///     ? databaseFactoryFfiWebOpfs
///     : databaseFactoryFfiWeb;
/// ```
///
/// Throws when the worker cannot start: `sqflite_sw.js` missing, or built
/// before OPFS support (run `dart run sqflite_common_ffi_web:setup` again).
///
/// Always false on io.
Future<bool> sqfliteFfiWebOpfsSupported({SqfliteFfiWebOptions? options}) =>
    sqfliteFfiWebOpfsSupportedImpl(options: options);
