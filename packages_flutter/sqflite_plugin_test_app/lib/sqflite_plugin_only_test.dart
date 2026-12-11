import 'dart:io';

import 'package:sqflite/sqflite.dart';
import 'package:sqflite_common_test/sqflite_test.dart';
import 'package:test/test.dart';

/// Tests of what only the sqflite plugin has, not covered by
/// sqflite_common_test: run after it on the plugin (Android, iOS, macOS).
void sqflitePluginOnlyTests(SqfliteTestContext context) {
  group('plugin_only', () {
    Future<String> journalMode(Database db) async =>
        ((await db.rawQuery('PRAGMA journal_mode')).first.values.first
                as String)
            .toLowerCase();
    Future<int?> count(DatabaseExecutor executor) async =>
        Sqflite.firstIntValue(
          await executor.rawQuery('SELECT COUNT(*) FROM Test'),
        );

    test('OpenDatabaseOptionsSqflitePlugin androidWalEnabled', () async {
      // Write-ahead logging managed by Android for an open: Android only,
      // ignored on iOS and macOS. On the factory the plugin registers (the
      // global one) and on databaseFactorySqflitePlugin.
      var index = 0;
      for (var factory in [databaseFactory, databaseFactorySqflitePlugin]) {
        // What an open without it gives here.
        var plainPath = await context.initDeleteDb('plugin_wal_plain.db');
        var plainDb = await factory.openDatabase(plainPath);
        var plainMode = await journalMode(plainDb);
        await plainDb.close();

        var path = await context.initDeleteDb('plugin_wal_open_${index++}.db');
        var db = await factory.openDatabase(
          path,
          options: OpenDatabaseOptionsSqflitePlugin(
            version: 1,
            onCreate: (db, version) async {
              await db.execute(
                'CREATE TABLE Test (id INTEGER PRIMARY KEY, name TEXT)',
              );
            },
            androidWalEnabled: true,
          ),
        );
        try {
          if (context.isAndroid) {
            expect(await journalMode(db), 'wal');
          } else {
            // Ignored.
            expect(await journalMode(db), plainMode);
          }
          // Reads see the writes, in and out of a transaction (Android then
          // has several connections).
          await db.insert('Test', <String, Object?>{'name': 'one'});
          expect(await count(db), 1);
          await db.transaction((txn) async {
            await txn.insert('Test', <String, Object?>{'name': 'two'});
            expect(await count(txn), 2);
          });
          expect(await count(db), 2);
          var batch = db.batch();
          batch.insert('Test', <String, Object?>{'name': 'three'});
          batch.rawQuery('SELECT COUNT(*) FROM Test');
          var results = await batch.commit();
          expect(
            Sqflite.firstIntValue(results[1] as List<Map<String, Object?>>),
            3,
          );
          // A transaction rolled back.
          var rolledBack = false;
          try {
            await db.transaction<void>((txn) async {
              await txn.insert('Test', <String, Object?>{'name': 'four'});
              expect(await count(txn), 4);
              throw StateError('rollback');
            });
          } on StateError catch (_) {
            rolledBack = true;
          }
          expect(rolledBack, isTrue);
          expect(await count(db), 3);
        } finally {
          await db.close();
        }

        // Opened again explicitly without it, then read-only (where it is
        // ignored): the data is there.
        db = await factory.openDatabase(
          path,
          options: OpenDatabaseOptionsSqflitePlugin(androidWalEnabled: false),
        );
        try {
          if (context.isAndroid) {
            expect(await journalMode(db), isNot('wal'));
          }
          expect(await count(db), 3);
          await db.insert('Test', <String, Object?>{'name': 'four'});
        } finally {
          await db.close();
        }
        db = await factory.openDatabase(
          path,
          options: OpenDatabaseOptionsSqflitePlugin(
            readOnly: true,
            androidWalEnabled: true,
          ),
        );
        try {
          expect(await count(db), 4);
        } finally {
          await db.close();
        }
      }
    });

    test('DefaultOpenDatabaseOptionsSqflitePlugin', () async {
      // The options of the plugin and an onConfigure for every open of a
      // factory, in one object: write-ahead logging on every platform of the
      // plugin, managed by Android there, set by the pragma on iOS and macOS
      // (and harmless on Android). On the factory the plugin registers and
      // on databaseFactorySqflitePlugin.
      var index = 0;
      for (var base in [databaseFactory, databaseFactorySqflitePlugin]) {
        var order = <String>[];
        String? defaultMode;
        var factory = base.withDefaultOpenOptions(
          DefaultOpenDatabaseOptionsSqflitePlugin(
            androidWalEnabled: true,
            onConfigure: (db) async {
              order.add('default');
              defaultMode = await journalMode(db);
              await db.setJournalMode('WAL');
            },
          ),
        );
        var path = await context.initDeleteDb(
          'plugin_wal_default_${index++}.db',
        );
        for (var i = 0; i < 2; i++) {
          order.clear();
          var db = await factory.openDatabase(
            path,
            options: OpenDatabaseOptions(
              onConfigure: (db) async {
                order.add('open');
                await db.execute(
                  'CREATE TABLE IF NOT EXISTS Test (id INTEGER PRIMARY KEY, name TEXT)',
                );
              },
            ),
          );
          try {
            expect(order, ['default', 'open']);
            if (context.isAndroid) {
              // Before the pragma: managed by Android.
              expect(defaultMode, 'wal');
            }
            expect(await journalMode(db), 'wal');
            await db.insert('Test', <String, Object?>{'name': 'open $i'});
            expect(await count(db), i + 1);
          } finally {
            await db.close();
          }
        }

        // The option of an open wins over the one of the factory.
        var db = await factory.openDatabase(
          path,
          options: OpenDatabaseOptionsSqflitePlugin(androidWalEnabled: false),
        );
        try {
          if (context.isAndroid) {
            expect(defaultMode, isNot('wal'));
          }
          expect(await count(db), 2);
        } finally {
          await db.close();
        }
      }
    });

    test('databaseFactorySqflitePluginWal', () async {
      // Write-ahead logging on every platform of the plugin, nothing to
      // set: already there in the onConfigure of the open.
      var factory = databaseFactorySqflitePluginWal;
      var path = await context.initDeleteDb('plugin_wal_factory.db');
      for (var i = 0; i < 2; i++) {
        String? onConfigureMode;
        var db = await factory.openDatabase(
          path,
          options: OpenDatabaseOptions(
            version: 1,
            onConfigure: (db) async {
              onConfigureMode = await journalMode(db);
            },
            onCreate: (db, version) async {
              await db.execute(
                'CREATE TABLE Test (id INTEGER PRIMARY KEY, name TEXT)',
              );
            },
          ),
        );
        try {
          expect(onConfigureMode, 'wal');
          expect(await journalMode(db), 'wal');
          await db.insert('Test', <String, Object?>{'name': 'open $i'});
          await db.transaction((txn) async {
            expect(await count(txn), i + 1);
          });
        } finally {
          await db.close();
        }
      }
      // The other calls are those of the plugin factory.
      expect(await factory.databaseExists(path), isTrue);
      await factory.deleteDatabase(path);
      expect(await databaseFactorySqflitePlugin.databaseExists(path), isFalse);
    });

    Future<void> createTest(Database db, int version) =>
        db.execute('CREATE TABLE Test (id INTEGER PRIMARY KEY, name TEXT)');
    var createTestOptions = OpenDatabaseOptions(
      version: 1,
      onCreate: createTest,
    );

    test('databaseFactorySqflitePluginWal files and delete', () async {
      // The -wal and -shm files are next to the database while it is open.
      // Once closed, the database file alone has every row (checkpoint on
      // close; iOS and macOS keep the files, the -wal one emptied).
      // deleteDatabase removes them all, even while open.
      var factory = databaseFactorySqflitePluginWal;
      var path = await context.initDeleteDb('plugin_wal_files.db');
      var copyPath = await context.initDeleteDb('plugin_wal_files_copy.db');
      bool exists(String suffix) => File('$path$suffix').existsSync();
      var db = await factory.openDatabase(path, options: createTestOptions);
      try {
        for (var i = 0; i < 10; i++) {
          await db.insert('Test', <String, Object?>{'name': 'row $i'});
        }
        expect(exists('-wal'), isTrue);
        expect(exists('-shm'), isTrue);
      } finally {
        await db.close();
      }
      await File(path).copy(copyPath);
      var copy = await databaseFactorySqflitePlugin.openDatabase(copyPath);
      try {
        expect(await count(copy), 10);
      } finally {
        await copy.close();
      }
      await databaseFactorySqflitePlugin.deleteDatabase(copyPath);

      db = await factory.openDatabase(path, options: createTestOptions);
      await db.insert('Test', <String, Object?>{'name': 'open'});
      expect(exists('-wal'), isTrue);
      await factory.deleteDatabase(path);
      expect(['', '-wal', '-shm', '-journal'].where(exists), isEmpty);
      // A new database, not the rows of the -wal file of the deleted one.
      db = await factory.openDatabase(path, options: createTestOptions);
      try {
        expect(await count(db), 0);
      } finally {
        await db.close();
      }
      await factory.deleteDatabase(path);
    });

    test('databaseFactorySqflitePluginWal read-only', () async {
      // A database in WAL mode opened read-only, by either factory, and
      // beside a connection writing to it.
      var factory = databaseFactorySqflitePluginWal;
      var path = await context.initDeleteDb('plugin_wal_read_only.db');
      var db = await factory.openDatabase(path, options: createTestOptions);
      try {
        await db.insert('Test', <String, Object?>{'name': 'one'});
        await db.insert('Test', <String, Object?>{'name': 'two'});
      } finally {
        await db.close();
      }
      for (var readOnlyFactory in [factory, databaseFactorySqflitePlugin]) {
        db = await readOnlyFactory.openDatabase(
          path,
          options: OpenDatabaseOptions(readOnly: true),
        );
        try {
          expect(await journalMode(db), 'wal');
          expect(await count(db), 2);
        } finally {
          await db.close();
        }
      }

      var writer = await factory.openDatabase(
        path,
        options: OpenDatabaseOptions(singleInstance: false),
      );
      try {
        var reader = await factory.openDatabase(
          path,
          options: OpenDatabaseOptions(readOnly: true, singleInstance: false),
        );
        try {
          expect(await count(reader), 2);
          await writer.insert('Test', <String, Object?>{'name': 'three'});
          expect(await count(reader), 3);
        } finally {
          await reader.close();
        }
      } finally {
        await writer.close();
      }
    });

    test(
      'databaseFactorySqflitePluginWal read during a write transaction',
      () async {
        // A connection reads the last committed rows while another one is in
        // an exclusive transaction: in the default rollback journal mode, the
        // read fails with "database is locked".
        var factory = databaseFactorySqflitePluginWal;
        var path = await context.initDeleteDb('plugin_wal_concurrent.db');
        var db = await factory.openDatabase(path, options: createTestOptions);
        try {
          await db.insert('Test', <String, Object?>{'name': 'one'});
        } finally {
          await db.close();
        }
        var writer = await factory.openDatabase(
          path,
          options: OpenDatabaseOptions(singleInstance: false),
        );
        try {
          var reader = await factory.openDatabase(
            path,
            options: OpenDatabaseOptions(singleInstance: false),
          );
          try {
            await writer.transaction((txn) async {
              await txn.insert('Test', <String, Object?>{'name': 'two'});
              expect(await count(txn), 2);
              expect(await count(reader), 1);
            }, exclusive: true);
            expect(await count(reader), 2);
          } finally {
            await reader.close();
          }
        } finally {
          await writer.close();
        }
      },
    );

    test(
      'databaseFactorySqflitePluginWal journal mode kept in the file',
      () async {
        // A database of databaseFactorySqflitePlugin goes to WAL mode with its
        // rows. Opened by databaseFactorySqflitePlugin again, it stays in WAL
        // mode on iOS and macOS (the pragma is saved in the file), Android
        // sets its default journal mode back.
        var path = await context.initDeleteDb('plugin_wal_kept.db');
        var db = await databaseFactorySqflitePlugin.openDatabase(
          path,
          options: createTestOptions,
        );
        try {
          expect(await journalMode(db), isNot('wal'));
          await db.insert('Test', <String, Object?>{'name': 'one'});
        } finally {
          await db.close();
        }
        db = await databaseFactorySqflitePluginWal.openDatabase(path);
        try {
          expect(await journalMode(db), 'wal');
          expect(await count(db), 1);
          await db.insert('Test', <String, Object?>{'name': 'two'});
        } finally {
          await db.close();
        }
        db = await databaseFactorySqflitePlugin.openDatabase(path);
        try {
          if (context.isAndroid) {
            expect(await journalMode(db), isNot('wal'));
          } else {
            expect(await journalMode(db), 'wal');
          }
          expect(await count(db), 2);
        } finally {
          await db.close();
        }
      },
    );
  });
}
