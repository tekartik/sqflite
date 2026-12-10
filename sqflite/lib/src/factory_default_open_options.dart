import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:sqflite/src/factory_impl.dart';
import 'package:sqflite/src/sqflite_android.dart';
import 'package:sqflite/src/sqflite_import.dart';
import 'package:sqflite_common/sqlite_api.dart';
// ignore: implementation_imports
import 'package:sqflite_common/src/open_options.dart';
// ignore: implementation_imports
import 'package:sqflite_common/src/path_utils.dart';

/// Open options the sqflite plugin factory applies to every database it
/// opens, see [databaseFactorySqflitePluginWithDefaultOpenOptions].
///
/// They are not a fallback: they are applied on top of the
/// [OpenDatabaseOptions] given to each `openDatabase` call.
class DefaultOpenDatabaseOptionsSqflitePlugin {
  /// Default open options of the sqflite plugin.
  ///
  /// Android only. When [androidWalEnabled] is true, the databases are opened
  /// with write-ahead logging managed by Android
  /// (`SQLiteDatabase.ENABLE_WRITE_AHEAD_LOGGING`): what the
  /// `com.tekartik.sqflite.wal_enabled` meta-data of the manifest does for
  /// every database of the app, here for the databases of the factory only.
  /// When false, they are opened without it even when the manifest enables
  /// it. By default (null) the manifest decides (off unless set).
  ///
  /// [onConfigure] is called with the database each time one is opened,
  /// before the `onConfigure` of the [OpenDatabaseOptions] of the open, if
  /// any: the place for connection settings such as pragmas, on every
  /// platform of the plugin.
  const DefaultOpenDatabaseOptionsSqflitePlugin({
    this.androidWalEnabled,
    this.onConfigure,
  });

  /// Android only: whether the databases are opened with write-ahead logging
  /// managed by Android, null to leave it to the manifest.
  ///
  /// It is a setting of the open, not of the file: a database opened later
  /// without it gets the journal mode Android sets by default (`truncate`).
  /// With it, Android also sets `synchronous` as it does for write-ahead
  /// logging (`NORMAL` instead of `FULL` on Android 16).
  ///
  /// It is ignored for a read-only or an in-memory database, on iOS and
  /// macOS (call `db.setJournalMode('WAL')` in [onConfigure] there) and by a
  /// sqflite_android version that does not know it.
  final bool? androidWalEnabled;

  /// Called with the database each time one is opened, first, before the
  /// `onConfigure` of the open, null for none.
  ///
  /// As [OpenDatabaseOptions.onConfigure], it runs outside any transaction,
  /// for a read-only open too, and an exception it throws fails the open.
  final OnDatabaseConfigureFn? onConfigure;

  @override
  String toString() {
    var parts = [
      if (androidWalEnabled != null) 'androidWalEnabled: $androidWalEnabled',
      if (onConfigure != null) 'onConfigure',
    ];
    return 'DefaultOpenDatabaseOptionsSqflitePlugin(${parts.join(', ')})';
  }
}

/// The factory of the sqflite plugin (Android, iOS, macOS) applying
/// [options] to every database it opens, the other calls (delete, exists,
/// paths, bytes) being those of [databaseFactorySqflitePlugin].
///
/// A package opening its own databases with its own options on the returned
/// factory (idb_sqflite, sembast_sqflite) gets the settings too.
///
/// ```dart
/// // Write-ahead logging on Android (managed by Android), iOS and macOS
/// // (the pragma, which changes nothing on Android then).
/// var factory = databaseFactorySqflitePluginWithDefaultOpenOptions(
///   DefaultOpenDatabaseOptionsSqflitePlugin(
///     androidWalEnabled: true,
///     onConfigure: (db) => db.setJournalMode('WAL'),
///   ),
/// );
/// ```
///
/// It shares the databases of [databaseFactorySqflitePlugin]: a database is
/// a single instance per path by default, and one already open is returned
/// as is, [options] are not applied again. Use the returned factory only for
/// the databases it configures.
///
/// The returned factory can be wrapped (`sandbox()`); it cannot be set as
/// the global `databaseFactory`.
DatabaseFactory databaseFactorySqflitePluginWithDefaultOpenOptions(
  DefaultOpenDatabaseOptionsSqflitePlugin options,
) {
  if (options.androidWalEnabled == null && options.onConfigure == null) {
    return databaseFactorySqflitePlugin;
  }
  return _SqflitePluginDefaultOpenOptionsDatabaseFactory(
    delegate: databaseFactorySqflitePlugin,
    defaultOptions: options,
  );
}

/// Open options carrying what only the sqflite plugin knows, read by
/// [SqflitePluginDatabase] when opening.
class SqflitePluginOpenDatabaseOptions extends SqfliteOpenDatabaseOptions {
  /// The options of an open, with the plugin ones.
  SqflitePluginOpenDatabaseOptions({
    super.version,
    super.onConfigure,
    super.onCreate,
    super.onUpgrade,
    super.onDowngrade,
    super.onOpen,
    super.readOnly,
    super.singleInstance,
    super.rollbackActiveTransactionOnOpen,
    this.androidWalEnabled,
  });

  /// Android only, write-ahead logging managed by Android for this database,
  /// null for the value of the manifest.
  final bool? androidWalEnabled;
}

/// A database of the sqflite plugin factory: adds the options of
/// [SqflitePluginOpenDatabaseOptions] to the native open call.
class SqflitePluginDatabase extends SqfliteDatabaseBase {
  /// A database, not yet opened.
  SqflitePluginDatabase(super.openHelper, super.path);

  @override
  Future<T> invokeMethod<T>(String method, [Object? arguments]) {
    if (method == methodOpenDatabase && arguments is Map) {
      final options = this.options;
      if (options is SqflitePluginOpenDatabaseOptions) {
        final androidWalEnabled = options.androidWalEnabled;
        // Android does not support it for a read-only or an in-memory
        // database.
        if (androidWalEnabled != null &&
            defaultTargetPlatform == TargetPlatform.android &&
            !options.readOnly &&
            !isInMemoryDatabasePath(path)) {
          arguments = <String, Object?>{
            ...arguments.cast<String, Object?>(),
            paramAndroidWalEnabled: androidWalEnabled,
          };
        }
      }
    }
    return super.invokeMethod<T>(method, arguments);
  }
}

/// The plugin factory applying default open options.
class _SqflitePluginDefaultOpenOptionsDatabaseFactory
    implements DatabaseFactory {
  _SqflitePluginDefaultOpenOptionsDatabaseFactory({
    required this.delegate,
    required this.defaultOptions,
  });

  /// The plugin factory.
  final DatabaseFactory delegate;

  /// The options applied to each open.
  final DefaultOpenDatabaseOptionsSqflitePlugin defaultOptions;

  /// The options of an open with the default ones applied.
  ///
  /// A [SqfliteOpenDatabaseOptions], which the factory expects, keeping
  /// every field of [options].
  OpenDatabaseOptions _applyTo(OpenDatabaseOptions? options) {
    var defaultOnConfigure = defaultOptions.onConfigure;
    var onConfigure = options?.onConfigure;
    if (defaultOnConfigure != null) {
      var openOnConfigure = onConfigure;
      onConfigure = openOnConfigure == null
          ? defaultOnConfigure
          : (db) async {
              await defaultOnConfigure(db);
              await openOnConfigure(db);
            };
    }
    return SqflitePluginOpenDatabaseOptions(
      version: options?.version,
      onConfigure: onConfigure,
      onCreate: options?.onCreate,
      onUpgrade: options?.onUpgrade,
      onDowngrade: options?.onDowngrade,
      onOpen: options?.onOpen,
      readOnly: options?.readOnly,
      singleInstance: options?.singleInstance,
      rollbackActiveTransactionOnOpen: options is SqfliteOpenDatabaseOptions
          ? options.rollbackActiveTransactionOnOpen
          : null,
      androidWalEnabled: defaultOptions.androidWalEnabled,
    );
  }

  @override
  Future<Database> openDatabase(String path, {OpenDatabaseOptions? options}) =>
      delegate.openDatabase(path, options: _applyTo(options));

  @override
  Future<String> getDatabasesPath() => delegate.getDatabasesPath();

  @override
  Future<void> setDatabasesPath(String path) => delegate.setDatabasesPath(path);

  @override
  Future<void> deleteDatabase(String path) => delegate.deleteDatabase(path);

  @override
  Future<bool> databaseExists(String path) => delegate.databaseExists(path);

  @override
  Future<void> writeDatabaseBytes(String path, Uint8List bytes) =>
      delegate.writeDatabaseBytes(path, bytes);

  @override
  Future<Uint8List> readDatabaseBytes(String path) =>
      delegate.readDatabaseBytes(path);

  @override
  String toString() => '$defaultOptions($delegate)';
}
