import 'dart:js_interop';
import 'dart:js_interop_unsafe';
import 'dart:math';

// ignore: implementation_imports
import 'package:sqflite_common/src/path_utils.dart' show isInMemoryDatabasePath;
import 'package:sqflite_common_ffi_web/src/constant.dart'
    show sqfliteWebOpfsVfsName;
import 'package:sqflite_common_ffi_web/src/web_path.dart';
import 'package:sqlite3/wasm.dart';
import 'package:web/web.dart' as web;

/// Keeps every database in its own directory of the origin private file
/// system: [SimpleOpfsFileSystem] stores only `/database` and
/// `/database-journal`.
final class OpfsDatabasesFileSystem extends BaseVirtualFileSystem {
  /// [openDirectory] defaults to OPFS, which needs a dedicated worker.
  OpfsDatabasesFileSystem({
    this.root = 'sqflite',
    Future<VirtualFileSystem> Function(String directory)? openDirectory,
    Future<void> Function(String directory)? deleteDirectory,
    Future<bool> Function(String directory)? directoryExists,
  }) : _openDirectory = openDirectory ?? _opfs,
       _deleteDirectory =
           deleteDirectory ?? SimpleOpfsFileSystem.deleteFromStorage,
       _directoryExists = directoryExists ?? _opfsExists,
       super(name: sqfliteWebOpfsVfsName);

  /// The OPFS directory holding one directory per database.
  final String root;
  final Future<VirtualFileSystem> Function(String directory) _openDirectory;
  final Future<void> Function(String directory) _deleteDirectory;
  final Future<bool> Function(String directory) _directoryExists;
  final _databases = <String, VirtualFileSystem>{};
  // Shared by concurrent calls: a second load fails on the exclusive handles.
  final _loads = <String, Future<VirtualFileSystem>>{};
  final _calls = <String, int>{};
  final _memory = InMemoryFileSystem();

  static Future<VirtualFileSystem> _opfs(String directory) =>
      SimpleOpfsFileSystem.loadFromStorage(directory);

  // SimpleOpfsFileSystem.resolveDirectory needs sqlite3 3.4.
  static Future<bool> _opfsExists(String directory) async {
    try {
      final scope = globalContext as web.WorkerGlobalScope;
      var handle = await scope.navigator.storage.getDirectory().toDart;
      for (final name in directory.split('/')) {
        handle = await handle.getDirectoryHandle(name).toDart;
      }
      return true;
    } catch (_) {
      return false;
    }
  }

  // Flat, so deleting a database never removes one stored under its name.
  String _directory(String path) {
    final name = sqfliteFfiWebFileName(path).replaceFirst(RegExp('^/'), '');
    return '$root/${name.replaceAll('%', '%25').replaceAll('/', '%2F')}';
  }

  /// Whether the database has a directory, checked without creating it as
  /// [load] does.
  Future<bool> exists(String path) => _directoryExists(_directory(path));

  /// Runs [body] with the database loaded. When the last call on it ends, its
  /// files are released, so another tab can load it, unless one of
  /// [openPaths] (the paths of the open databases) names the same file:
  /// `a.db` and `file:a.db?vfs=x` are the same database.
  Future<T> use<T>(
    String path,
    Future<T> Function() body, {
    required Iterable<String> Function() openPaths,
  }) async {
    final key = sqfliteFfiWebFileName(path);
    _calls[key] = (_calls[key] ?? 0) + 1;
    try {
      await load(path);
      return await body();
    } finally {
      final calls = _calls[key]! - 1;
      if (calls > 0) {
        _calls[key] = calls;
      } else {
        _calls.remove(key);
        if (!openPaths().any((open) => sqfliteFfiWebFileName(open) == key)) {
          release(path);
        }
      }
    }
  }

  /// Opening OPFS files is asynchronous and sqlite3's calls are not, so a
  /// database is loaded before it is opened, deleted or checked. Throws
  /// while the worker of another tab holds it.
  Future<void> load(String path) async {
    if (isInMemoryDatabasePath(path)) return;
    final key = sqfliteFfiWebFileName(path);
    final loading = _loads[key] ??= _openDirectory(_directory(key));
    try {
      _databases[key] = await loading;
    } catch (_) {
      _loads.removeWhere((_, load) => identical(load, loading));
      rethrow;
    }
  }

  /// Closes the database's files, so the worker of another tab can load it.
  void release(String path) {
    final key = sqfliteFfiWebFileName(path);
    _loads.remove(key);
    final fs = _databases.remove(key);
    if (fs is SimpleOpfsFileSystem) fs.close();
  }

  /// Deletes the database's directory: the database, its journal and the
  /// metadata [SimpleOpfsFileSystem] keeps beside them.
  Future<void> delete(String path) async {
    if (isInMemoryDatabasePath(path)) return;
    release(path);
    await _deleteDirectory(_directory(path));
  }

  (VirtualFileSystem, String)? _route(String path) {
    final journal = path.endsWith('-journal');
    final database = journal ? path.substring(0, path.length - 8) : path;
    final fs = _databases[sqfliteFfiWebFileName(database)];
    if (fs == null) return null;
    return (fs, journal ? '/database-journal' : '/database');
  }

  @override
  XOpenResult xOpen(Sqlite3Filename path, int flags) {
    final name = path.path;
    final route = name == null ? null : _route(name);
    if (route == null && flags & SqlFlag.SQLITE_OPEN_MAIN_DB != 0) {
      // An attached database is not loaded and would be lost in memory.
      throw const VfsException(SqlError.SQLITE_CANTOPEN);
    }
    if (route == null) return _memory.xOpen(path, flags);
    final (fs, file) = route;
    return fs.xOpen(Sqlite3Filename(file), flags);
  }

  @override
  void xDelete(String path, int syncDir) {
    final route = _route(path);
    if (route == null) return _memory.xDelete(path, syncDir);
    final (fs, file) = route;
    fs.xDelete(file, syncDir);
  }

  @override
  int xAccess(String path, int flags) {
    final route = _route(path);
    if (route == null) return _memory.xAccess(path, flags);
    final (fs, file) = route;
    return fs.xAccess(file, flags);
  }

  @override
  String xFullPathName(String path) => sqfliteFfiWebFixPath(path);

  @override
  void xSleep(Duration duration) {}
}

/// Whether [OpfsDatabasesFileSystem] can work where this runs: a dedicated
/// worker (synchronous access handles exist only there) of a secure context
/// (`navigator.storage`), where OPFS opens (private browsing may refuse it)
/// and a synchronous access handle answers synchronously (its methods
/// returned promises in older browsers).
///
/// Creates an empty file with a unique name at the root of OPFS, then
/// removes it, so a database locked by another tab does not matter.
Future<bool> sqfliteOpfsSupported() async {
  if (!globalContext.has('FileSystemSyncAccessHandle')) {
    return false;
  }
  final navigator = globalContext['navigator'] as JSObject?;
  if (navigator == null || !navigator.has('storage')) {
    return false;
  }
  final web.FileSystemDirectoryHandle root;
  try {
    root = await (navigator as web.WorkerNavigator).storage
        .getDirectory()
        .toDart;
  } catch (_) {
    return false;
  }
  final name =
      '.sqflite-opfs-check-${DateTime.now().microsecondsSinceEpoch}-'
      '${Random().nextInt(1 << 30)}';
  try {
    final file = await root
        .getFileHandle(name, web.FileSystemGetFileOptions(create: true))
        .toDart;
    final handle = await file.createSyncAccessHandle().toDart;
    try {
      return (handle as JSObject)
          .callMethod<JSAny?>('getSize'.toJS)
          .typeofEquals('number');
    } finally {
      handle.close();
    }
  } catch (_) {
    return false;
  } finally {
    try {
      await root.removeEntry(name).toDart;
    } catch (_) {
      // Not created, or still held where close() is asynchronous.
    }
  }
}
