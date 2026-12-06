// https://github.com/simolus3/sqlite3.dart/releases
import 'package:path/path.dart';

import 'sqlite3_wasm_version.dart';

/// sqlite3 wasm release
var sqlite3WasmReleaseUri = Uri.parse(
  'https://github.com/simolus3/sqlite3.dart/releases/download/$sqlite3WasmRelease',
);

/// sqlite3mc wasm release (SQLite3 Multiple Ciphers, encryption).
var sqlite3mcWasmReleaseUri = Uri.parse(
  'https://github.com/simolus3/sqlite3.dart/releases/download/$sqlite3mcWasmRelease',
);

/// Setup options.
class SqfliteWebSetupOptions {
  /// Setup options.
  ///
  /// [sqlite3mc] also fetches `sqlite3mc.wasm` (encryption) from
  /// [sqlite3mcWasmUri] (the release matching sqlite3 by default), next to
  /// `sqlite3.wasm`.
  SqfliteWebSetupOptions({
    String? path,
    String? dir,
    bool? force,
    bool? verbose,
    Uri? sqlite3WasmUri,
    bool? noSqlite3Wasm,
    this.sqlite3WasmFilename,
    this.sqfliteWebWorkerFilename,
    bool? sqlite3mc,
    Uri? sqlite3mcWasmUri,
  }) {
    this.dir = dir ?? 'web';
    this.path = normalize(absolute(path ?? '.'));
    this.force = force ?? false;
    this.verbose = verbose ?? false;
    this.noSqlite3Wasm = noSqlite3Wasm ?? false;
    this.sqlite3WasmUri = sqlite3WasmUri ?? sqlite3WasmReleaseUri;
    this.sqlite3mc = sqlite3mc ?? false;
    this.sqlite3mcWasmUri = sqlite3mcWasmUri ?? sqlite3mcWasmReleaseUri;
    assert(isRelative(this.dir));
  }

  /// Project path (current directory by default). absolute
  late final String path;

  /// Directory (web by default). relative
  late final String dir;

  /// If true a clean build is made.
  late final bool force;

  /// Verbose mode.
  late final bool verbose;

  /// Don't fetch sqlite3 wasm
  late final bool noSqlite3Wasm;

  /// Sqlite3 wasm uri
  late final Uri sqlite3WasmUri;

  /// Sqlite3 wasm local file (default to sqlite3.wasm)
  final String? sqlite3WasmFilename;

  /// Web worker local file (default to sqflite_sw.js or read from pubspec)
  final String? sqfliteWebWorkerFilename;

  /// Fetch `sqlite3mc.wasm` (SQLite3 Multiple Ciphers, encryption) too.
  ///
  /// Without it, a `sqlite3mc.wasm` already in the output directory is
  /// fetched again anyway (unless [noSqlite3Wasm]), so that it matches the
  /// worker.
  late final bool sqlite3mc;

  /// sqlite3mc wasm uri (the release matching sqlite3 by default).
  late final Uri sqlite3mcWasmUri;
}

/// Exported for setup, compat
typedef SetupOptions = SqfliteWebSetupOptions;
