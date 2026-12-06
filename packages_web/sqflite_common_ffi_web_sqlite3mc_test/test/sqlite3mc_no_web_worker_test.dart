@TestOn('browser')
library;

import 'package:sqflite_common_ffi_web/sqflite_ffi_web.dart';
import 'package:test/test.dart';

import 'encryption_tests.dart';

/// sqlite3mc.wasm loaded in the page.
var _options = sqlite3mcWebOptions(
  indexedDbName: 'sqlite3mc_no_web_worker_test',
);
var _factory = createDatabaseFactoryFfiWeb(
  noWebWorker: true,
  options: _options,
);

Future<void> main() async {
  if (!await wasmReady(_factory)) return;
  sqlite3mcTests(_factory, options: _options, prefix: 'no_web_worker');
}
