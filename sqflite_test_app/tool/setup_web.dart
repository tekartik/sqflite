import 'package:sqflite_common_ffi_web/setup.dart';

/// web/sqflite_sw.js, sqlite3.wasm and sqlite3mc.wasm (lib/main_mc_web*.dart).
Future<void> main() async {
  await setupSqfliteWebBinaries(
    options: SqfliteWebSetupOptions(verbose: true, sqlite3mc: true),
  );
}
