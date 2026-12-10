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

    test('androidWalEnabled', () async {
      // Write-ahead logging managed by Android for the databases of a
      // factory: Android only, ignored on iOS and macOS.
      var plugin = databaseFactorySqflitePlugin;
      var walFactory = databaseFactorySqflitePluginWithDefaultOpenOptions(
        const DefaultOpenDatabaseOptionsSqflitePlugin(androidWalEnabled: true),
      );

      // What an open without it gives here.
      var plainPath = await context.initDeleteDb('plugin_wal_plain.db');
      var plainDb = await plugin.openDatabase(plainPath);
      var plainMode = await journalMode(plainDb);
      await plainDb.close();

      var path = await context.initDeleteDb('plugin_wal_enabled.db');
      var db = await walFactory.openDatabase(
        path,
        options: OpenDatabaseOptions(
          version: 1,
          onCreate: (db, version) async {
            await db.execute(
              'CREATE TABLE Test (id INTEGER PRIMARY KEY, name TEXT)',
            );
          },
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
      db = await databaseFactorySqflitePluginWithDefaultOpenOptions(
        const DefaultOpenDatabaseOptionsSqflitePlugin(androidWalEnabled: false),
      ).openDatabase(path);
      try {
        expect(await count(db), 3);
        await db.insert('Test', <String, Object?>{'name': 'four'});
      } finally {
        await db.close();
      }
      db = await walFactory.openDatabase(
        path,
        options: OpenDatabaseOptions(readOnly: true),
      );
      try {
        expect(await count(db), 4);
      } finally {
        await db.close();
      }
    });

    test('androidWalEnabled and onConfigure', () async {
      // Write-ahead logging on every platform of the plugin: managed by
      // Android there, set by the pragma on iOS and macOS (and harmless on
      // Android).
      var order = <String>[];
      var factory = databaseFactorySqflitePluginWithDefaultOpenOptions(
        DefaultOpenDatabaseOptionsSqflitePlugin(
          androidWalEnabled: true,
          onConfigure: (db) async {
            order.add('default');
            await db.setJournalMode('WAL');
          },
        ),
      );
      var path = await context.initDeleteDb('plugin_wal_on_configure.db');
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
          expect(await journalMode(db), 'wal');
          await db.insert('Test', <String, Object?>{'name': 'open $i'});
          expect(await count(db), i + 1);
        } finally {
          await db.close();
        }
      }
    });
  });
}
