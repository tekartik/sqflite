import 'package:sqflite_common/sqlite_api.dart';

import 'database_factory_ffi_web.dart';
import 'isolate.dart';
import 'sqflite_ffi.dart';

/// The database factory to use for ffi.
///
/// Not supported on the web (throws [UnsupportedError]), use
/// `databaseFactoryFfiWeb` from the `sqflite_common_ffi_web` package.
///
/// Currently supports Win/Mac/Linux.
DatabaseFactory get databaseFactoryFfi => databaseFactoryFfiImpl;

/// The database factory to use for ffi without creating a separate isolate.
///
/// This should only be used from a background isolate.
///
/// Currently supports Win/Mac/Linux.
DatabaseFactory get databaseFactoryFfiNoIsolate => throw UnimplementedError(
  'databaseFactoryFfiNoIsolate only supported for io application',
);

/// The database factory to use for ffi in write-ahead logging mode.
///
/// Not supported on the web.
DatabaseFactory get databaseFactoryFfiWal => throw UnimplementedError(
  'databaseFactoryFfiWal only supported for io application',
);

/// Creates an FFI database factory
DatabaseFactory createDatabaseFactoryFfi({
  SqfliteFfiInit? ffiInit,
  bool noIsolate = false,
  SqfliteFfiIsolatePortServer? isolatePortServer,
}) {
  throw UnimplementedError(
    'createDatabaseFactoryFfi only supported for io application',
  );
}

/// Optional. Initialize ffi loader.
///
/// Call in main until you find a loader for your needs. Does nothing on the
/// web.
void sqfliteFfiInit() {
  // noop on web
}
