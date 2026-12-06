@TestOn('browser')
library;

import 'package:sqflite_common_ffi_web/sqflite_ffi_web.dart';
import 'package:sqflite_common_test/all_test.dart' as all;
import 'package:sqflite_common_test/sqflite_test.dart';
import 'package:test/test.dart';

import 'encryption_tests.dart';

/// The shared worker loading sqlite3mc.wasm.
var _options = sqlite3mcWebOptions(indexedDbName: 'sqlite3mc_web_test');
var _factory = createDatabaseFactoryFfiWeb(options: _options);

Future<void> main() async {
  if (!await wasmReady(_factory)) return;
  group('encryption', () {
    sqlite3mcTests(_factory, options: _options, prefix: 'web');
  });
  // sqlite3mc.wasm runs the sqflite suite as sqlite3.wasm does.
  all.run(SqfliteLocalTestContext(databaseFactory: _factory));
}
