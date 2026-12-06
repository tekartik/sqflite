import 'package:sqflite_common/sqlite_api.dart';
import 'package:sqflite_common_ffi_web/sqflite_ffi_web.dart';
import 'package:web/web.dart' as web;

/// sqlite3mc.wasm instead of sqlite3.wasm: both are fetched by
/// `dart run sqflite_common_ffi_web:setup --sqlite3mc`.
final factory = createDatabaseFactoryFfiWeb(
  options: SqfliteFfiWebOptions(sqlite3WasmUri: Uri.parse('sqlite3mc.wasm')),
);

/// The database, on the cipher wrapper of the IndexedDB file system
/// (`file:counter.db?vfs=multipleciphers-indexeddb`): without it, `PRAGMA key`
/// fails.
final path = sqfliteFfiWebEncryptedDatabasePath('counter.db');

void write(String line) {
  final output = web.document.querySelector('#output')!;
  output.textContent = '${output.textContent ?? ''}$line\n';
}

Future<void> main() async {
  final db = await factory.openDatabase(
    path,
    options: OpenDatabaseOptions(
      version: 1,
      // The password, before any other statement.
      onConfigure: (db) => db.execute("PRAGMA key = 'my password'"),
      onCreate: (db, _) => db.execute(
        'CREATE TABLE counter (id INTEGER PRIMARY KEY, value INTEGER)',
      ),
    ),
  );
  await db.execute(
    'INSERT INTO counter (id, value) VALUES (1, 1) '
    'ON CONFLICT(id) DO UPDATE SET value = value + 1',
  );
  final value = (await db.query('counter')).first['value'];
  final cipher = (await db.rawQuery('PRAGMA cipher')).first.values.first;
  await db.close();
  write('counter.db, encrypted ($cipher): opened $value time(s)');

  // A plain SQLite file starts with its name.
  final bytes = await factory.readDatabaseBytes('counter.db');
  final plain = String.fromCharCodes(bytes.take(15)) == 'SQLite format 3';
  write('stored: ${bytes.length} bytes, ${plain ? 'plain' : 'encrypted'}');
}
