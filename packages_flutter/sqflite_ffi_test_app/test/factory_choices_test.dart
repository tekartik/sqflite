@TestOn('vm')
library;

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart';
import 'package:sqflite_ffi/sqflite_ffi.dart';
import 'package:sqflite_ffi_test_app/factory_choices.dart';

/// The factories of the first page of the app, on real SQLite.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory dir;
  DatabaseFactory? previous;
  setUpAll(() async {
    dir = await Directory.systemTemp.createTemp('sqflite_ffi_test_app');
    previous = databaseFactoryOrNull;
  });
  tearDownAll(() async {
    databaseFactoryOrNull = previous;
    await dir.delete(recursive: true);
  });
  Future<Object?> journalMode(Database db) async =>
      (await db.rawQuery('PRAGMA journal_mode')).first.values.first;

  test('choices', () {
    expect(sqfliteFfiFactoryChoices.map((choice) => choice.title), [
      'sqflite_ffi',
      'sqflite_ffi WAL',
    ]);
    expect(
      sqfliteFfiFactoryChoices[0].factory(),
      same(sqfliteDatabaseFactoryFfi),
    );
    expect(
      sqfliteFfiFactoryChoices[1].factory(),
      same(sqfliteDatabaseFactoryFfiWal),
    );
  });

  test('each one as the global factory', () async {
    for (var (index, mode) in ['delete', 'wal'].indexed) {
      // As the first page does.
      databaseFactoryOrNull = sqfliteFfiFactoryChoices[index].factory();
      var path = join(dir.path, 'choice_$index.db');
      var db = await openDatabase(
        path,
        version: 1,
        onCreate: (db, version) =>
            db.execute('CREATE TABLE t (id INTEGER PRIMARY KEY)'),
      );
      expect(await journalMode(db), mode);
      await db.insert('t', {'id': 1});
      await db.close();

      // Read-only, in-memory: opened as the default factory does.
      db = await openReadOnlyDatabase(path);
      expect(await db.query('t'), [
        {'id': 1},
      ]);
      await db.close();
      db = await openDatabase(inMemoryDatabasePath);
      expect(await journalMode(db), 'memory');
      await db.close();
      await deleteDatabase(path);
    }
  });

  test('wal: a read-only database not in this mode', () async {
    var path = join(dir.path, 'read_only.db');
    var db = await sqfliteDatabaseFactoryFfi.openDatabase(path);
    await db.execute('CREATE TABLE t (id INTEGER PRIMARY KEY)');
    expect(await journalMode(db), 'delete');
    await db.close();
    db = await sqfliteDatabaseFactoryFfiWal.openDatabase(
      path,
      options: OpenDatabaseOptions(readOnly: true),
    );
    expect(await journalMode(db), 'delete');
    await db.close();
  });

  test('wal: the databases of the default factory', () async {
    expect(
      await sqfliteDatabaseFactoryFfiWal.getDatabasesPath(),
      await sqfliteDatabaseFactoryFfi.getDatabasesPath(),
    );
  });
}
