import 'package:sqflite_common/sqlite_api.dart';
import 'package:sqflite_common_ffi_web/sqflite_ffi_web.dart';

/// Web options loading `sqlite3mc.wasm` (encryption), in OPFS when [opfs].
///
/// Fetch it with `dart run tool/setup_web.dart` (setup `--sqlite3mc`). Its
/// own shared worker url and IndexedDB: a shared worker keeps the wasm of
/// its first use (`main_web.dart` loads `sqlite3.wasm`).
SqfliteFfiWebOptions sqlite3mcWebOptions({bool opfs = false}) =>
    SqfliteFfiWebOptions(
      sqlite3WasmUri: Uri.parse('sqlite3mc.wasm'),
      sharedWorkerUri: Uri.parse('sqflite_sw.js?wasm=sqlite3mc'),
      indexedDbName: opfs ? null : 'sqflite_databases_mc',
      opfs: opfs ? true : null,
    );

/// Opens the encrypted database `mc_check.db` of [options] with [factory],
/// counts the runs in it and prints the result: the app databases are
/// plain, this one checks the encryption.
Future<void> sqlite3mcWebCheck(
  DatabaseFactory factory,
  SqfliteFfiWebOptions options,
) async {
  final path = sqfliteFfiWebEncryptedDatabasePath(
    'mc_check.db',
    options: options,
  );
  final db = await factory.openDatabase(
    path,
    options: OpenDatabaseOptions(
      version: 1,
      onConfigure: (db) => db.execute("PRAGMA key = 'sqflite test app'"),
      onCreate: (db, _) =>
          db.execute('CREATE TABLE run (id INTEGER PRIMARY KEY)'),
    ),
  );
  try {
    await db.rawInsert('INSERT INTO run DEFAULT VALUES');
    final runs = (await db.rawQuery('SELECT COUNT(*) FROM run'))
        .first
        .values
        .first;
    final cipher = (await db.rawQuery('PRAGMA cipher')).first.values.first;
    // ignore: avoid_print
    print('sqlite3mc check: $path, encrypted ($cipher), run $runs');
  } finally {
    await db.close();
  }
}
