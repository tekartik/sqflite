@TestOn('browser')
library;

import 'package:sqflite_common/sqlite_api.dart';
import 'package:sqflite_common_ffi_web/sqflite_ffi_web.dart';
import 'package:test/test.dart';

import 'encryption_tests.dart';

/// The shared worker loading sqlite3.wasm (no encryption), the default.
var _factory = createDatabaseFactoryFfiWeb(
  options: SqfliteFfiWebOptions(
    sharedWorkerUri: Uri.parse('sqflite_sw.js?wasm=sqlite3'),
    indexedDbName: 'sqlite3_web_test',
  ),
);

Future<void> main() async {
  if (!await wasmReady(_factory)) return;

  test('sqlite3.wasm is loaded', () async {
    final db = await _factory.openDatabase(inMemoryDatabasePath);
    try {
      expect(await db.rawQuery('PRAGMA cipher'), isEmpty);
    } finally {
      await db.close();
    }
  });

  test('a plain database', () async {
    const name = 'sqlite3_plain.db';
    await _factory.deleteDatabase(name);
    var db = await _factory.openDatabase(name, options: passwordOptions(null));
    await db.insert('t', {'v': 'clear'});
    await db.close();

    db = await _factory.openDatabase('file:$name');
    expect(await db.query('t'), [
      {'id': 1, 'v': 'clear'},
    ]);
    await db.close();
    expect(isPlainSqlite(await _factory.readDatabaseBytes(name)), isTrue);
    await _factory.deleteDatabase(name);
  });

  test('the cipher vfs does not exist: the wrong wasm is caught', () async {
    await expectLater(
      _factory.openDatabase(
        sqfliteFfiWebEncryptedDatabasePath('sqlite3_cipher.db'),
        options: passwordOptions('my password'),
      ),
      throwsA(
        isA<DatabaseException>().having(
          (e) => e.toString(),
          'message',
          contains('no such vfs'),
        ),
      ),
    );
  });

  test('a password alone is ignored: the database stays plain', () async {
    const name = 'sqlite3_key_ignored.db';
    await _factory.deleteDatabase(name);
    final db = await _factory.openDatabase(
      name,
      options: passwordOptions('my password'),
    );
    await db.insert('t', {'v': 'clear'});
    await db.close();
    expect(isPlainSqlite(await _factory.readDatabaseBytes(name)), isTrue);
    await _factory.deleteDatabase(name);
  });
}
