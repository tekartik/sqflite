@TestOn('browser')
library;

import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:sqflite_common_ffi_web/sqflite_ffi_web.dart';
import 'package:sqflite_common_ffi_web_test/src/import.dart';
import 'package:sqflite_common_test/all_test.dart' as all;
import 'package:sqflite_common_test/sqflite_test.dart';
import 'package:test/test.dart';

import 'hot_restart_tests.dart';

/// `databaseFactoryFfiWebOpfs` with the worker file of the tests.
var _options = SqfliteFfiWebOptions(
  opfs: true,
  sharedWorkerUri: Uri.parse('sqflite_sw_v1.js'),
);
var _factory = createDatabaseFactoryFfiWeb(options: _options);

class SqfliteFfiWebOpfsTestContext extends SqfliteLocalTestContext {
  SqfliteFfiWebOpfsTestContext() : super(databaseFactory: _factory);
}

var ffiTestContext = SqfliteFfiWebOpfsTestContext();

Future<void> main() async {
  /// Initialize ffi loader
  // sqliteFfiWebDebugWebWorker = true;
  sqfliteFfiInit();
  bool supported;
  try {
    supported = await sqfliteFfiWebOpfsSupported(options: _options);
    var dbsPath = await _factory.getDatabasesPath();
    await _factory.setDatabasesPath('${dbsPath}_web_opfs');
  } catch (e) {
    print('Please run setup_web_tests first ($e)');
    test('Please run setup_web_tests first', () {}, skip: true);
    return;
  }

  test('opfs is supported in Chrome', () {
    expect(supported, isTrue);
  });

  test('options', () async {
    var options = await _factory.getWebOptions();
    expect(options.opfs, isTrue);
    expect(options.forceAsBasicWorker, isNull);
    expect(options.sharedWorkerUri, Uri.parse('sqflite_sw_v1.js'));
  });

  test('a database is kept in opfs', () async {
    const path = 'opfs_test.db';
    await _factory.deleteDatabase(path);
    var db = await _factory.openDatabase(
      path,
      options: OpenDatabaseOptions(
        version: 1,
        onCreate: (db, _) =>
            db.execute('CREATE TABLE t (id INTEGER PRIMARY KEY, v TEXT)'),
      ),
    );
    await db.insert('t', {'v': 'a'});
    await db.close();

    db = await _factory.openDatabase(path);
    expect(await db.query('t'), [
      {'id': 1, 'v': 'a'},
    ]);
    await db.close();
    expect(await _factory.databaseExists(path), isTrue);

    await _factory.deleteDatabase(path);
    expect(await _factory.databaseExists(path), isFalse);
  });

  hotRestartTests(_options, 'hot_restart_opfs.db');
  all.run(ffiTestContext);
}
