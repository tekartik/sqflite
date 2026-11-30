import 'dart:async';

import 'package:sqflite_common/sqlite_api.dart';
import 'package:sqflite_common_ffi_web/sqflite_ffi_web.dart';
// ignore: implementation_imports
import 'package:sqflite_common_ffi_web/src/database_factory_web.dart'
    show sqfliteFfiWebPageId, sqfliteFfiWebRunId;
import 'package:test/test.dart';

/// Tests of a write transaction left in the worker of [options] by a hot
/// restart, in the database [path].
///
/// A hot restart is simulated as it looks from the worker: another run id
/// and a new factory, in the same page (`main` running again). For a worker
/// that outlives the Dart code: the shared worker, the OPFS worker (not the
/// basic worker, each factory starts its own).
void hotRestartTests(SqfliteFfiWebOptions options, String path) {
  group('hot restart', () {
    late String pageId;
    late String runId;
    setUp(() {
      pageId = sqfliteFfiWebPageId;
      runId = sqfliteFfiWebRunId;
    });
    void restoreIds() {
      sqfliteFfiWebPageId = pageId;
      sqfliteFfiWebRunId = runId;
    }

    tearDown(restoreIds);

    Future<Database> open(DatabaseFactory factory) => factory.openDatabase(
      path,
      options: OpenDatabaseOptions(
        version: 1,
        onCreate: (db, _) =>
            db.execute('CREATE TABLE t (id INTEGER PRIMARY KEY, v TEXT)'),
        // The default in debug only.
        rollbackActiveTransactionOnOpen: true,
      ),
    );

    /// Opens the database with one row, then inserts another one in a
    /// transaction that lasts until the returned completer completes.
    Future<Completer<void>> holdTransaction() async {
      var factory = createDatabaseFactoryFfiWeb(options: options);
      await factory.deleteDatabase(path);
      var db = await open(factory);
      await db.insert('t', {'v': 'kept'});
      var held = Completer<void>();
      var end = Completer<void>();
      unawaited(
        db
            .transaction((txn) async {
              await txn.insert('t', {'v': 'held'});
              held.complete();
              await end.future;
            })
            .then((_) {}, onError: (Object _) {}),
      );
      await held.future;
      return end;
    }

    Future<List<Object?>> values(Database db) async => [
      for (var row in await db.query('t', orderBy: 'id')) row['v'],
    ];

    test('the transaction of the previous run is rolled back', () async {
      await holdTransaction();

      // Hot restart: the Dart state is gone, main runs again in the page.
      sqfliteFfiWebRunId = '$runId-restarted';
      var factory = createDatabaseFactoryFfiWeb(options: options);
      var db = await open(factory).timeout(const Duration(seconds: 10));

      expect(await values(db), ['kept']);
      await db.insert('t', {'v': 'after'});
      expect(await values(db), ['kept', 'after']);
      await db.close();
      await factory.deleteDatabase(path);
    });

    /// An open that is not from a new run of the page waits for the
    /// transaction, and sees it committed.
    Future<void> waitsForTheTransaction(void Function() setIds) async {
      var end = await holdTransaction();

      setIds();
      var factory = createDatabaseFactoryFfiWeb(options: options);
      var opened = false;
      var opening = open(factory).then((db) {
        opened = true;
        return db;
      });
      await Future<void>.delayed(const Duration(milliseconds: 500));
      expect(opened, isFalse);

      // The ids are read at each call: the transaction ends as its owner.
      restoreIds();
      end.complete();
      var db = await opening.timeout(const Duration(seconds: 10));
      expect(await values(db), ['kept', 'held']);
      await db.close();
      await factory.deleteDatabase(path);
    }

    test('another factory of the run waits for the transaction', () async {
      await waitsForTheTransaction(() {});
    });

    test('another tab waits for the transaction', () async {
      await waitsForTheTransaction(() {
        sqfliteFfiWebPageId = '$pageId-other-tab';
        sqfliteFfiWebRunId = '$runId-other-tab';
      });
    });
  });
}
