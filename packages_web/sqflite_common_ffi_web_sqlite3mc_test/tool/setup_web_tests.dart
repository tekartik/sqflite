import 'package:sqflite_common_ffi_web/setup.dart';

/// Builds `test/sqflite_sw.js` and fetches `test/sqlite3.wasm` and
/// `test/sqlite3mc.wasm` for the browser tests, which skip without them.
Future<void> main() async {
  await setupWebTests();
}

/// Setup of the browser tests, [force] rebuilds the worker.
Future<void> setupWebTests({bool? force}) async {
  await setupSqfliteWebBinaries(
    options: SqfliteWebSetupOptions(
      verbose: true,
      dir: 'test',
      force: force,
      sqlite3mc: true,
    ),
  );
}
