import 'package:sqflite_common_ffi_web/setup.dart';

/// Builds `web/sqflite_sw.js` and fetches `web/sqlite3.wasm` and
/// `web/sqlite3mc.wasm` for the example, as
/// `dart run sqflite_common_ffi_web:setup --sqlite3mc` does in an app.
Future<void> main() async {
  await setupSqfliteWebBinaries(
    options: SqfliteWebSetupOptions(verbose: true, sqlite3mc: true),
  );
}
