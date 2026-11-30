import 'setup_web_tests.dart';

/// Run by `run_ci` (dev_build) before the tests: builds `test/sqflite_sw_v1.js`
/// and fetches `test/sqlite3.wasm` for the browser tests, which skip without
/// them.
///
/// Not forced: the setup caches the worker per version of
/// sqflite_common_ffi_web, a fresh checkout (CI) builds it from the working
/// tree. Locally, after changing the worker code without a version change,
/// rebuild it with `dart run tool/setup_web_tests_force.dart`.
Future<void> main() async {
  await setupWebTests();
}
