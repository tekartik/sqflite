import 'dart:typed_data';

import 'package:sqflite_common/sqlite_api.dart';
import 'package:sqflite_common_ffi_web/sqflite_ffi_web.dart';
import 'package:test/test.dart';

/// The header of a plain (not encrypted) SQLite file.
const sqliteHeader = 'SQLite format 3';

/// Whether [bytes] are a plain SQLite file.
bool isPlainSqlite(Uint8List bytes) =>
    String.fromCharCodes(bytes.take(sqliteHeader.length)) == sqliteHeader;

/// [value] as an SQL string literal: quoted, its quotes doubled.
String sqlString(String value) => "'${value.replaceAll("'", "''")}'";

/// The statement setting the [password] of the database just opened.
String keyPragma(String password) => 'PRAGMA key = ${sqlString(password)}';

/// The statement changing the password of an open database to [password]
/// (an empty one removes the encryption, a plain database gets encrypted).
String rekeyPragma(String password) => 'PRAGMA rekey = ${sqlString(password)}';

/// Options opening a database with [password] (none when null), creating its
/// table `t`.
OpenDatabaseOptions passwordOptions(String? password) => OpenDatabaseOptions(
  version: 1,
  onConfigure: password == null
      ? null
      : (db) => db.execute(keyPragma(password)),
  onCreate: (db, _) =>
      db.execute('CREATE TABLE t (id INTEGER PRIMARY KEY, v TEXT)'),
);

/// The error of a wrong or missing password.
final throwsNotADatabase = throwsA(
  isA<DatabaseException>().having(
    (e) => e.toString(),
    'message',
    contains('file is not a database'),
  ),
);

/// Checks that [factory] can load its wasm, declares a skipped test and
/// returns false when it cannot (setup not run).
Future<bool> wasmReady(DatabaseFactory factory) async {
  try {
    final db = await factory.openDatabase(inMemoryDatabasePath);
    await db.close();
    return true;
  } catch (e) {
    print('Please run tool/setup_web_tests.dart first ($e)');
    test('Please run tool/setup_web_tests.dart first', () {}, skip: true);
    return false;
  }
}

/// The tests of [factory] loading `sqlite3mc.wasm` with its [options]: its
/// databases are named after [prefix].
void sqlite3mcTests(
  DatabaseFactory factory, {
  required SqfliteFfiWebOptions options,
  required String prefix,
}) {
  String encrypted(String name) =>
      sqfliteFfiWebEncryptedDatabasePath(name, options: options);

  /// The rows of table `t` of the database at [path], opened with [password],
  /// once `PRAGMA integrity_check` found it well formed.
  Future<List<Map<String, Object?>>> readRows(
    String path,
    String? password,
  ) async {
    final db = await factory.openDatabase(
      path,
      options: passwordOptions(password),
    );
    try {
      expect(await db.rawQuery('PRAGMA integrity_check'), [
        {'integrity_check': 'ok'},
      ]);
      return await db.query('t');
    } finally {
      await db.close();
    }
  }

  /// Creates the database [name] (deleted first) at [path] with [password],
  /// holding one row `v`.
  Future<void> create(
    String name,
    String path,
    String? password, {
    String v = 'secret',
  }) async {
    await factory.deleteDatabase(name);
    final db = await factory.openDatabase(
      path,
      options: passwordOptions(password),
    );
    await db.insert('t', {'v': v});
    await db.close();
  }

  Future<bool> isEncrypted(String name) async {
    final bytes = await factory.readDatabaseBytes(name);
    expect(bytes, isNotEmpty);
    return !isPlainSqlite(bytes) &&
        !String.fromCharCodes(bytes).contains('secret');
  }

  test('sqlite3mc.wasm is loaded', () async {
    final db = await factory.openDatabase(inMemoryDatabasePath);
    try {
      // A pragma of SQLite3 Multiple Ciphers, nothing with sqlite3.wasm.
      expect(await db.rawQuery('PRAGMA cipher'), isNotEmpty);
    } finally {
      await db.close();
    }
  });

  group('password', () {
    test('a database opened with a password is encrypted', () async {
      final name = '${prefix}_encrypted.db';
      final uri = encrypted(name);
      await create(name, uri, 'my password');

      final bytes = await factory.readDatabaseBytes(name);
      expect(await isEncrypted(name), isTrue);
      // The helpers take the file name or the uri.
      expect(await factory.databaseExists(name), isTrue);
      expect(await factory.databaseExists(uri), isTrue);
      expect(await factory.readDatabaseBytes(uri), bytes);

      expect(await readRows(uri, 'my password'), [
        {'id': 1, 'v': 'secret'},
      ]);

      // Copied as is, it opens with its password.
      final copy = encrypted('${prefix}_copy.db');
      await factory.writeDatabaseBytes(copy, bytes);
      expect(await readRows(copy, 'my password'), [
        {'id': 1, 'v': 'secret'},
      ]);
      await factory.deleteDatabase(copy);
      expect(await factory.databaseExists('${prefix}_copy.db'), isFalse);

      await factory.deleteDatabase(uri);
      expect(await factory.databaseExists(name), isFalse);
    });

    test('a wrong or missing password fails', () async {
      final name = '${prefix}_wrong.db';
      final uri = encrypted(name);
      await create(name, uri, 'my password');
      for (final password in ['My password', 'my password ', '', null]) {
        await expectLater(
          readRows(uri, password),
          throwsNotADatabase,
          reason: 'password $password',
        );
      }
      // Still readable with its password: a failed open changes nothing.
      expect(await readRows(uri, 'my password'), hasLength(1));
      await factory.deleteDatabase(name);
    });

    test('a password with quotes and other characters', () async {
      final name = '${prefix}_chars.db';
      final uri = encrypted(name);
      const password = 'it\'s a "pass"; -- é 密码 🔑 \\ %';
      await create(name, uri, password);
      expect(await isEncrypted(name), isTrue);
      expect(await readRows(uri, password), hasLength(1));
      await expectLater(
        readRows(uri, password.replaceAll('🔑', '')),
        throwsNotADatabase,
      );
      await factory.deleteDatabase(name);
    });

    test('changing the password', () async {
      final name = '${prefix}_rekey.db';
      final uri = encrypted(name);
      await create(name, uri, 'old password');
      final before = await factory.readDatabaseBytes(name);

      final db = await factory.openDatabase(
        uri,
        options: passwordOptions('old password'),
      );
      await db.execute(rekeyPragma('new password'));
      // The open database goes on.
      await db.insert('t', {'v': 'secret 2'});
      await db.close();

      expect(await isEncrypted(name), isTrue);
      expect(await factory.readDatabaseBytes(name), isNot(before));
      expect(await readRows(uri, 'new password'), [
        {'id': 1, 'v': 'secret'},
        {'id': 2, 'v': 'secret 2'},
      ]);
      await expectLater(readRows(uri, 'old password'), throwsNotADatabase);
      await factory.deleteDatabase(name);
    });

    test('removing the password', () async {
      final name = '${prefix}_decrypt.db';
      final uri = encrypted(name);
      await create(name, uri, 'my password');

      final db = await factory.openDatabase(
        uri,
        options: passwordOptions('my password'),
      );
      await db.execute(rekeyPragma(''));
      await db.close();

      expect(isPlainSqlite(await factory.readDatabaseBytes(name)), isTrue);
      // A plain database: on the cipher vfs or not, without a password.
      expect(await readRows(uri, null), hasLength(1));
      expect(await readRows(name, null), hasLength(1));
      await factory.deleteDatabase(name);
    });

    test('encrypting a plain database', () async {
      final name = '${prefix}_encrypt.db';
      // Created plain, out of the cipher vfs.
      await create(name, name, null);
      expect(isPlainSqlite(await factory.readDatabaseBytes(name)), isTrue);

      // On the cipher vfs, a plain database opens without a password.
      final uri = encrypted(name);
      final db = await factory.openDatabase(
        uri,
        options: passwordOptions(null),
      );
      await db.execute(rekeyPragma('my password'));
      await db.close();

      expect(await isEncrypted(name), isTrue);
      expect(await readRows(uri, 'my password'), hasLength(1));
      await expectLater(readRows(uri, null), throwsNotADatabase);
      await factory.deleteDatabase(name);
    });

    test('two databases open with their own password', () async {
      final name1 = '${prefix}_one.db';
      final name2 = '${prefix}_two.db';
      await factory.deleteDatabase(name1);
      await factory.deleteDatabase(name2);
      final db1 = await factory.openDatabase(
        encrypted(name1),
        options: passwordOptions('password one'),
      );
      final db2 = await factory.openDatabase(
        encrypted(name2),
        options: passwordOptions('password two'),
      );
      await db1.insert('t', {'v': 'secret 1'});
      await db2.insert('t', {'v': 'secret 2'});
      expect(await db1.query('t'), [
        {'id': 1, 'v': 'secret 1'},
      ]);
      expect(await db2.query('t'), [
        {'id': 1, 'v': 'secret 2'},
      ]);
      await db1.close();
      await db2.close();

      await expectLater(
        readRows(encrypted(name1), 'password two'),
        throwsNotADatabase,
      );
      await expectLater(
        readRows(encrypted(name2), 'password one'),
        throwsNotADatabase,
      );
      await factory.deleteDatabase(name1);
      await factory.deleteDatabase(name2);
    });
  });

  test('checking the file name keeps the database open by its uri', () async {
    final name = '${prefix}_open.db';
    final uri = encrypted(name);
    await factory.deleteDatabase(name);
    final db = await factory.openDatabase(
      uri,
      options: passwordOptions('my password'),
    );
    try {
      await db.insert('t', {'v': 'a'});
      // On OPFS, the worker released the files of the open database (1.3.2-wip
      // before the fix).
      expect(await factory.databaseExists(name), isTrue);
      await db.insert('t', {'v': 'b'});
      expect(await db.query('t'), hasLength(2));
    } finally {
      await db.close();
    }
    await factory.deleteDatabase(name);
  });

  test('a database opened without the vfs parameter is plain', () async {
    final plain = '${prefix}_plain.db';
    await create(plain, plain, null, v: 'clear');
    expect(isPlainSqlite(await factory.readDatabaseBytes(plain)), isTrue);
    await factory.deleteDatabase(plain);
  });

  test('a password without the vfs parameter fails', () async {
    final plain = '${prefix}_plain_key.db';
    await factory.deleteDatabase(plain);
    await expectLater(
      factory.openDatabase(plain, options: passwordOptions('my password')),
      throwsA(
        isA<DatabaseException>().having(
          (e) => e.toString(),
          'message',
          contains('Encryption is not supported by the VFS'),
        ),
      ),
    );
    await factory.deleteDatabase(plain);
  });
}

/// Web options loading `sqlite3mc.wasm`.
///
/// [sharedWorkerUri] gets a query naming the wasm: a shared worker is one
/// per url, and the one loading `sqlite3.wasm` must not be reused.
SqfliteFfiWebOptions sqlite3mcWebOptions({bool? opfs, String? indexedDbName}) =>
    SqfliteFfiWebOptions(
      sqlite3WasmUri: Uri.parse('sqlite3mc.wasm'),
      sharedWorkerUri: Uri.parse('sqflite_sw.js?wasm=sqlite3mc'),
      opfs: opfs,
      indexedDbName: indexedDbName,
    );
