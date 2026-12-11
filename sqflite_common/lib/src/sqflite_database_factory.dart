import 'package:sqflite_common/sqlite_api.dart';
import 'package:sqflite_common/src/database_factory_default_open_options.dart';
import 'package:sqflite_common/src/factory.dart';

SqfliteDatabaseFactory? _databaseFactory;

/// Default database factory.
///
/// Initialized by plugins (sqflite, sqflite_ffi) or null
/// by default in vm and web apps.
DatabaseFactory? get databaseFactoryOrNull => _databaseFactory;

/// Change the default factory.
set databaseFactoryOrNull(DatabaseFactory? databaseFactory) {
  if (databaseFactory != null) {
    if (databaseFactory is! SqfliteDatabaseFactory) {
      throw ArgumentError.value(
        databaseFactory,
        'databaseFactory',
        'Unsupported sqflite factory',
      );
    }
    _databaseFactory = databaseFactory;
  } else {
    /// Unset
    _databaseFactory = null;
  }
}

/// sqflite Default factory, used by the global `openDatabase()`,
/// `deleteDatabase()`, `getDatabasesPath()`...
///
/// It is set by the `sqflite` plugin on Android, iOS and macOS (and by the
/// `sqflite_ffi` plugin). Otherwise set it once, in `main()`, before opening
/// a database:
/// * Windows, Linux, Dart VM, unit tests (`sqflite_common_ffi`):
///   `sqfliteFfiInit(); databaseFactory = databaseFactoryFfi;`
/// * Web (`sqflite_common_ffi_web`): `databaseFactory = databaseFactoryFfiWeb;`
///
/// Throws a [StateError] (`databaseFactory not initialized`) when not set.
DatabaseFactory get databaseFactory =>
    _databaseFactory ??
    () {
      throw StateError('''databaseFactory not initialized
databaseFactory is only initialized when using sqflite. When using `sqflite_common_ffi`
You must call `databaseFactory = databaseFactoryFfi;` before using global openDatabase API
''');
    }();

/// Change the default factory.
///
/// Be aware of the potential side effect. Any library using sqflite
/// will have this factory as the default for all operations.
///
/// This setter must be call only once, before any other calls to sqflite.
///
/// A warning is printed when it replaces a factory already set, unless both
/// are the same factory under their default open options
/// (`withDefaultOpenOptions`), such as the plugin factory set at startup and
/// `databaseFactorySqflitePluginWal`.
set databaseFactory(DatabaseFactory? databaseFactory) {
  // Warn when changing. might throw in the future
  if (databaseFactory != null) {
    var current = _databaseFactory;
    if (current != null &&
        !identical(
          sqfliteDatabaseFactoryUnwrapDefaultOpenOptions(current),
          sqfliteDatabaseFactoryUnwrapDefaultOpenOptions(databaseFactory),
        )) {
      // ignore: avoid_print
      print('''
*** sqflite warning ***

You are changing sqflite default factory.
Be aware of the potential side effects. Any library using sqflite
will have this factory as the default for all operations.

*** sqflite warning ***
''');
    }
  }
  databaseFactoryOrNull = databaseFactory;
}
