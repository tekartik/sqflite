// ignore_for_file: avoid_print

@TestOn('vm')
library;

import 'dart:io';
import 'dart:typed_data';

import 'package:path/path.dart' show join;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart' as ffi;
import 'package:test/test.dart';

void main() {
  // Set sqflite ffi support in test
  sqfliteFfiInit();

  var databaseFactory = databaseFactoryFfi; //.debugQuickLoggerWrapper();

  test('simple sqflite example', () async {
    var db = await databaseFactory.openDatabase(inMemoryDatabasePath);
    expect(await db.getVersion(), 0);
    await db.close();

    db = await databaseFactory.openDatabase(
      inMemoryDatabasePath,
      options: OpenDatabaseOptions(version: 1),
    );
    expect(await db.getVersion(), 1);
    await db.close();

    db = await databaseFactory.openDatabase(
      'simple_version_1.db',
      options: OpenDatabaseOptions(version: 1),
    );
    expect(await db.getVersion(), 1);
    await db.close();
  });
  test('databasesPath', () async {
    var originalDatabasesPath = await databaseFactory.getDatabasesPath();
    expect(originalDatabasesPath, isNotNull);
  });
  test(
    'uri in a missing directory',
    () async {
      var dir = await Directory.systemTemp.createTemp('sqflite_ffi_uri_');
      try {
        var path = join(dir.path, 'sub', 'uri.db');
        var db = await databaseFactory.openDatabase(Uri.file(path).toString());
        await db.close();
        expect(File(path).existsSync(), isTrue);
        // The parent was once created from the uri string, in the current
        // directory.
        expect(Directory('file:').existsSync(), isFalse);
      } finally {
        await dir.delete(recursive: true);
      }
    },
    // The uri path (/C:/...) is not a valid file path on Windows.
    testOn: '!windows',
  );
  test('exception', () async {
    var db = await databaseFactory.openDatabase(inMemoryDatabasePath);

    try {
      await db.insert('test', <String, Object?>{
        'blob': Uint8List.fromList([1, 2, 3]),
      });
      fail('should fail');
    } on DatabaseException catch (e) {
      // The blob is shown by its size, not its content.
      expect(e.toString(), contains('Blob(3)'));
      expect(e.toString(), isNot(contains('[1, 2, 3]')));
      // print(e);
    }
    try {
      var batch = db.batch();
      batch.insert('test', <String, Object?>{
        'blob': Uint8List.fromList([1, 2, 3]),
      });
      await batch.commit();
      fail('should fail');
    } on DatabaseException catch (e) {
      expect(e.toString(), isNot(contains('[1, 2, 3]')));
      // print(e);
    }

    await db.close();
  });

  test('Defensive mode', () async {
    // This should fail...
    var db = await databaseFactory.openDatabase(inMemoryDatabasePath);

    Future<void> createTable() async {
      await db.execute('CREATE TABLE Test(value TEXT)');
    }

    Future<void> alterTable() async {
      await db.update('sqlite_master', {
        'sql': 'CREATE TABLE Test(value BLOB)',
      }, where: 'name = \'Test\' and type = \'table\'');
    }

    try {
      await createTable();
      await alterTable();
    } catch (e) {
      print('Error update sqflite_master without protection (expected): $e');
    } finally {
      await db.close();
    }

    // This could fail...
    db = await databaseFactory.openDatabase(inMemoryDatabasePath);
    try {
      await createTable();
      await db.execute('PRAGMA writable_schema = ON');
      await alterTable();
    } catch (e) {
      print(
        'Error update sqflite_master (could happen without defensive mode): $e',
      );
    } finally {
      await db.close();
    }

    db = await databaseFactory.openDatabase(inMemoryDatabasePath);
    try {
      await createTable();
      // Workaround for iOS 14 / PR https://github.com/tekartik/sqflite/pull/1058
      await db.execute('PRAGMA sqflite -- db_config_defensive_off');
      await db.execute('PRAGMA writable_schema = ON');
      await alterTable();
    } finally {
      await db.close();
    }
  });

  group('databaseFactoryFfiWal', () {
    late Directory dir;
    setUp(() async {
      dir = await Directory.systemTemp.createTemp('sqflite_ffi_wal_');
    });
    tearDown(() async {
      await dir.delete(recursive: true);
    });
    Future<Object?> journalMode(Database db) async =>
        (await db.rawQuery('PRAGMA journal_mode')).first.values.first;

    test('as the global factory', () async {
      var path = join(dir.path, 'global.db');
      var previous = ffi.databaseFactoryOrNull;
      try {
        ffi.databaseFactoryOrNull = databaseFactoryFfiWal;
        // The global open.
        var db = await ffi.openDatabase(path);
        expect(await journalMode(db), 'wal');
        await db.close();
        await ffi.deleteDatabase(path);
        expect(File(path).existsSync(), isFalse);
      } finally {
        ffi.databaseFactoryOrNull = previous;
      }
    });

    test('wal', () async {
      var path = join(dir.path, 'wal.db');
      // The plain factory: not in this mode.
      var db = await databaseFactoryFfi.openDatabase(path);
      expect(await journalMode(db), 'delete');
      await db.close();

      // Opened twice: set before the onConfigure of the open, each time.
      for (var i = 0; i < 2; i++) {
        var calls = <String>[];
        db = await databaseFactoryFfiWal.openDatabase(
          path,
          options: OpenDatabaseOptions(
            version: 1,
            onConfigure: (db) async {
              calls.add('onConfigure ${await journalMode(db)}');
            },
            onCreate: (db, version) async {
              calls.add('onCreate');
              await db.execute('CREATE TABLE t (id INTEGER PRIMARY KEY)');
            },
            onOpen: (db) {
              calls.add('onOpen');
            },
          ),
        );
        expect(calls, ['onConfigure wal', if (i == 0) 'onCreate', 'onOpen']);
        expect(await journalMode(db), 'wal');
        await db.insert('t', {'id': i + 1});
        expect(File('$path-wal').existsSync(), isTrue);
        await db.close();
      }

      // Kept in the file: the plain factory finds it.
      db = await databaseFactoryFfi.openDatabase(path);
      expect(await journalMode(db), 'wal');
      expect(await db.query('t'), [
        {'id': 1},
        {'id': 2},
      ]);
      await db.close();
    });

    test('read only and in memory', () async {
      // Opened as databaseFactoryFfi does: the pragma would fail on a read
      // only database that is not in this mode yet.
      var path = join(dir.path, 'read_only.db');
      var db = await databaseFactoryFfi.openDatabase(
        path,
        options: OpenDatabaseOptions(
          version: 1,
          onCreate: (db, version) =>
              db.execute('CREATE TABLE t (id INTEGER PRIMARY KEY)'),
        ),
      );
      await db.close();
      var configured = false;
      db = await databaseFactoryFfiWal.openDatabase(
        path,
        options: OpenDatabaseOptions(
          readOnly: true,
          onConfigure: (db) {
            configured = true;
          },
        ),
      );
      expect(configured, isTrue);
      expect(await journalMode(db), 'delete');
      expect(await db.query('t'), isEmpty);
      await db.close();

      db = await databaseFactoryFfiWal.openDatabase(inMemoryDatabasePath);
      expect(await journalMode(db), 'memory');
      await db.close();
    });

    test('the databases of databaseFactoryFfi', () async {
      expect(databaseFactoryFfiWal, same(databaseFactoryFfiWal));
      expect(databaseFactoryFfiWal, isNot(same(databaseFactoryFfi)));
      expect(
        await databaseFactoryFfiWal.getDatabasesPath(),
        await databaseFactoryFfi.getDatabasesPath(),
      );

      // A database already open is returned as is.
      var path = join(dir.path, 'shared.db');
      var db = await databaseFactoryFfi.openDatabase(path);
      var walDb = await databaseFactoryFfiWal.openDatabase(path);
      expect(walDb, same(db));
      expect(await journalMode(db), 'delete');
      await db.close();

      expect(await databaseFactoryFfiWal.databaseExists(path), isTrue);
      await databaseFactoryFfiWal.deleteDatabase(path);
      expect(await databaseFactoryFfi.databaseExists(path), isFalse);
    });
  });

  for (var noIsolate in [false, true]) {
    var factory = noIsolate ? databaseFactoryFfiNoIsolate : databaseFactory;
    test(
      'batch rolling back the transaction (noIsolate: $noIsolate)',
      () async {
        var db = await factory.openDatabase(inMemoryDatabasePath);
        try {
          await db.execute('CREATE TABLE t (id INTEGER PRIMARY KEY)');
          await db.insert('t', {'id': 1});
          try {
            await db.transaction((txn) async {
              var batch = txn.batch();
              batch.rawInsert('INSERT OR ROLLBACK INTO t (id) VALUES (1)');
              await batch.commit();
            });
            fail('should fail');
          } on DatabaseException catch (e) {
            // Not the error of the ROLLBACK that followed.
            expect(e.isUniqueConstraintError(), isTrue, reason: '$e');
          }
          // The database is usable.
          await db.transaction((txn) async {
            await txn.insert('t', {'id': 2});
          });
          expect(await db.query('t'), [
            {'id': 1},
            {'id': 2},
          ]);
        } finally {
          await db.close();
        }
      },
    );
  }
}
