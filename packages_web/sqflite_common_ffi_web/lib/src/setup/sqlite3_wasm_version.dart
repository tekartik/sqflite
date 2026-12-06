import 'package:sqflite_common_ffi_web/src/constant.dart';

/// The sqlite3.dart release the wasm files are downloaded from: it must
/// match the sqlite3 package of the worker (the lower bound of its
/// constraint in pubspec.yaml).
var sqlite3WasmReleaseTag = 'sqlite3-3.9.3';

/// Downloaded wasm version.
var sqlite3WasmRelease = '$sqlite3WasmReleaseTag/$sqlite3WasmFile';

/// Downloaded SQLite3 Multiple Ciphers wasm (encryption), from the same
/// release as [sqlite3WasmRelease].
var sqlite3mcWasmRelease = '$sqlite3WasmReleaseTag/$sqlite3mcWasmFile';
