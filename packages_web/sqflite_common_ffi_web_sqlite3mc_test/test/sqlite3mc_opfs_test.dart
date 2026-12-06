@TestOn('browser')
library;

import 'package:sqflite_common_ffi_web/sqflite_ffi_web.dart';
import 'package:test/test.dart';

import 'encryption_tests.dart';

/// The OPFS worker loading sqlite3mc.wasm.
var _options = sqlite3mcWebOptions(opfs: true);
var _factory = createDatabaseFactoryFfiWeb(options: _options);

Future<void> main() async {
  if (!await wasmReady(_factory)) return;
  test('opfs is supported in Chrome', () async {
    expect(await sqfliteFfiWebOpfsSupported(options: _options), isTrue);
  });
  sqlite3mcTests(_factory, options: _options, prefix: 'opfs');
}
