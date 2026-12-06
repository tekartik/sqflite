import 'package:path/path.dart' as p;
// ignore: implementation_imports
import 'package:sqflite_common/src/path_utils.dart'
    show isFileUriDatabasePath, isInMemoryDatabasePath;
import 'package:sqflite_common_ffi_web/src/constant.dart';
import 'package:sqflite_common_ffi_web/src/web/load_sqlite_common.dart';

/// Resolve a database path the way sqlite finds the file in the web virtual
/// file system: relative to the root, without `.` or `..` segments.
///
/// `x.db`, `./x.db`, `/x.db` and `/dir/../x.db` are all `/x.db`, so the
/// factory opens, deletes and checks one database for all of them (a second
/// spelling opened a second connection on the same file). In memory paths and
/// `file:` uris are unchanged.
String sqfliteFfiWebFixPath(String path) {
  if (isInMemoryDatabasePath(path) || isFileUriDatabasePath(path)) {
    return path;
  }
  return p.url.normalize(p.url.join('/', path));
}

/// The file sqlite opens for a database [path], in the web virtual file
/// system: like [sqfliteFfiWebFixPath], except that a `file:` uri resolves to
/// its path, without the parameters, as sqlite does when it opens the uri.
///
/// `file:x.db?vfs=y` and `x.db` are both `/x.db`, so a file system that loads
/// or routes a database by name finds the one sqlite asks for.
String sqfliteFfiWebFileName(String path) {
  final fixed = sqfliteFfiWebFixPath(path);
  if (isInMemoryDatabasePath(fixed) || !isFileUriDatabasePath(fixed)) {
    return fixed;
  }
  final name = Uri.decodeComponent(Uri.parse(fixed).path);
  return p.url.normalize(p.url.join('/', name));
}

/// The path opening the database [name] encrypted with `sqlite3mc.wasm`: a
/// `file:` uri naming the cipher wrapper (`multipleciphers-<vfs>`) of the
/// storage of [options]: IndexedDB by default, OPFS with `opfs: true`,
/// memory with `inMemory: true`.
///
/// `sqfliteFfiWebEncryptedDatabasePath('my.db')` is
/// `file:my.db?vfs=multipleciphers-indexeddb`. Open it with a factory loading
/// `sqlite3mc.wasm` (`sqlite3WasmUri`) and set the password in `onConfigure`
/// (`PRAGMA key = '...'`, its quotes doubled). For OPFS, `opfs: true` in
/// the same options (`databaseFactoryFfiWebOpfs` loads `sqlite3.wasm`).
/// `databaseExists`, `deleteDatabase`, `readDatabaseBytes` and
/// `writeDatabaseBytes` take it, or [name].
///
/// [name] is a database name or path (`my.db`, `/dir/my.db`); a `file:` uri
/// or an in memory path throws an [ArgumentError].
String sqfliteFfiWebEncryptedDatabasePath(
  String name, {
  SqfliteFfiWebOptions? options,
}) {
  if (isFileUriDatabasePath(name) || isInMemoryDatabasePath(name)) {
    throw ArgumentError.value(
      name,
      'name',
      'a database name, not a file: uri nor an in memory path',
    );
  }
  final vfsName = (options?.opfs ?? false)
      ? sqfliteWebOpfsVfsName
      : (options?.inMemory ?? false)
      ? sqfliteWebInMemoryVfsName
      : sqfliteWebIndexedDbVfsName;
  final vfs = Uri.encodeQueryComponent('$sqlite3mcVfsPrefix$vfsName');
  // `?`, `#` and `%` of the name are escaped, sqlite decodes them.
  return 'file:${Uri(path: name).path}?vfs=$vfs';
}
