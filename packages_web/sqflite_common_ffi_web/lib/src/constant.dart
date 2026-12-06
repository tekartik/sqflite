/// Options for wasm Url
const optionsKeySqlite3WasmUrl = 'sqlite3WasmUrl';

/// Built default service shared worker file name.
const sqfliteSharedWorkerJsFile = 'sqflite_sw.js';

/// sqlite3 wasm file name.
const sqlite3WasmFile = 'sqlite3.wasm';

/// SQLite3 Multiple Ciphers wasm file name (encryption), fetched by
/// `setup --sqlite3mc`.
const sqlite3mcWasmFile = 'sqlite3mc.wasm';

/// Name of the sqlite virtual file system storing in IndexedDB (default).
const sqfliteWebIndexedDbVfsName = 'indexeddb';

/// Name of the sqlite virtual file system storing in OPFS (`opfs: true`).
const sqfliteWebOpfsVfsName = 'sqflite-opfs';

/// Name of the sqlite virtual file system storing in memory
/// (`inMemory: true`).
const sqfliteWebInMemoryVfsName = 'dart-memory';

/// Prefix of the name of the cipher wrapper that `sqlite3mc.wasm` registers
/// for each virtual file system (`multipleciphers-indexeddb`).
const sqlite3mcVfsPrefix = 'multipleciphers-';
