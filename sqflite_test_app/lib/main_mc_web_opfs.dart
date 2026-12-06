import 'package:flutter/foundation.dart';
import 'package:sqflite/sqflite.dart';
import 'package:sqflite_test_app/src/sqlite3mc_web.dart';

import 'main_ffi.dart';

/// The example app on `sqlite3mc.wasm` (encryption) storing in OPFS, after
/// an encrypted database check (printed).
Future<void> main() async {
  if (!kIsWeb) {
    await mainFfi();
    return;
  }
  final options = sqlite3mcWebOptions(opfs: true);
  await initFfi(webOptions: options);
  await sqlite3mcWebCheck(databaseFactory, options);
  await runFfi();
}
