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

/// What [androidWalEnabled] adds to the open call sent to the plugin: on
/// Android only, null when there is nothing to send.
Map<String, Object?>? _androidWalEnabledArguments(bool? androidWalEnabled) {
  if (androidWalEnabled == null ||
      defaultTargetPlatform != TargetPlatform.android) {
    return null;
  }
  return <String, Object?>{paramAndroidWalEnabled: androidWalEnabled};
}

/// The options to open a database with the sqflite plugin (Android, iOS,
/// macOS): the ones of [OpenDatabaseOptions] and the ones only the plugin
/// has.
///
/// ```dart
/// var db = await databaseFactory.openDatabase(
///   path,
///   options: OpenDatabaseOptionsSqflitePlugin(
///     version: 1,
///     onCreate: (db, version) => db.execute('CREATE TABLE ...'),
///     androidWalEnabled: true,
///   ),
/// );
/// ```
///
/// To give them to every database a factory opens (the databases of a
/// package), see [DefaultOpenDatabaseOptionsSqflitePlugin].
abstract class OpenDatabaseOptionsSqflitePlugin implements OpenDatabaseOptions {
  /// Options to open a database with the sqflite plugin.
  ///
  /// [version], [onConfigure], [onCreate], [onUpgrade], [onDowngrade],
  /// [onOpen], [readOnly] (false by default) and [singleInstance] (true by
  /// default) are the ones of [OpenDatabaseOptions].
  ///
  /// Android only. When [androidWalEnabled] is true, the database is opened
  /// with write-ahead logging managed by Android
  /// (`SQLiteDatabase.ENABLE_WRITE_AHEAD_LOGGING`): what the
  /// `com.tekartik.sqflite.wal_enabled` meta-data of the manifest does for
  /// every database of the app, here for this open. When false, it is opened
  /// without it even when the manifest enables it. By default (null) the
  /// manifest decides (off unless set).
  factory OpenDatabaseOptionsSqflitePlugin({
    int? version,
    OnDatabaseConfigureFn? onConfigure,
    OnDatabaseCreateFn? onCreate,
    OnDatabaseVersionChangeFn? onUpgrade,
    OnDatabaseVersionChangeFn? onDowngrade,
    OnDatabaseOpenFn? onOpen,
    bool? readOnly,
    bool? singleInstance,
    bool? androidWalEnabled,
  }) = _OpenDatabaseOptionsSqflitePlugin;

  /// Android only: whether the database is opened with write-ahead logging
  /// managed by Android, null to leave it to the manifest.
  ///
  /// It is a setting of the open, not of the file: a database opened later
  /// without it gets the journal mode Android sets by default (`truncate`).
  /// With it, Android also sets `synchronous` as it does for write-ahead
  /// logging (`NORMAL` instead of `FULL` on Android 16).
  ///
  /// It is ignored for a read-only or an in-memory database, for a database
  /// already open (a single instance per path by default: the first open
  /// decides), on iOS and macOS (call `db.setJournalMode('WAL')` in
  /// [onConfigure] there) and by a sqflite_android version that does not
  /// know it.
  bool? get androidWalEnabled;
}

class _OpenDatabaseOptionsSqflitePlugin extends SqfliteOpenDatabaseOptions
    implements OpenDatabaseOptionsSqflitePlugin {
  _OpenDatabaseOptionsSqflitePlugin({
    super.version,
    super.onConfigure,
    super.onCreate,
    super.onUpgrade,
    super.onDowngrade,
    super.onOpen,
    bool? readOnly,
    bool? singleInstance,
    this.androidWalEnabled,
  }) : super(
         readOnly: readOnly ?? false,
         singleInstance: singleInstance ?? true,
       );

  @override
  final bool? androidWalEnabled;

  @override
  Map<String, Object?>? get extraOpenArguments =>
      _androidWalEnabledArguments(androidWalEnabled);
}

/// Open options of the sqflite plugin (Android, iOS, macOS) a factory
/// applies to every database it opens: [DefaultOpenDatabaseOptions] and the
/// ones only the plugin has. Give them to `withDefaultOpenOptions()`:
///
/// ```dart
/// // Write-ahead logging on Android (managed by Android), iOS and macOS
/// // (the pragma, which changes nothing on Android then).
/// var factory = databaseFactory.withDefaultOpenOptions(
///   DefaultOpenDatabaseOptionsSqflitePlugin(
///     androidWalEnabled: true,
///     onConfigure: (db) => db.setJournalMode('WAL'),
///   ),
/// );
/// ```
///
/// A package opening its own databases with its own options on that factory
/// (idb_sqflite, sembast_sqflite) gets the settings too. See
/// [databaseFactorySqflitePluginWal] for a ready-made one.
abstract class DefaultOpenDatabaseOptionsSqflitePlugin
    implements DefaultOpenDatabaseOptions {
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
  const factory DefaultOpenDatabaseOptionsSqflitePlugin({
    bool? androidWalEnabled,
    OnDatabaseConfigureFn? onConfigure,
  }) = _DefaultOpenDatabaseOptionsSqflitePlugin;

  /// Android only: whether the databases are opened with write-ahead logging
  /// managed by Android, null to leave it to the manifest. An open given an
  /// [OpenDatabaseOptionsSqflitePlugin.androidWalEnabled] keeps its own.
  ///
  /// See [OpenDatabaseOptionsSqflitePlugin.androidWalEnabled] for what it
  /// does and where it is ignored.
  bool? get androidWalEnabled;
}

class _DefaultOpenDatabaseOptionsSqflitePlugin
    extends DefaultOpenDatabaseOptions
    implements
        DefaultOpenDatabaseOptionsSqflitePlugin,
        SqfliteDefaultOpenDatabaseOptionsImpl {
  const _DefaultOpenDatabaseOptionsSqflitePlugin({
    this.androidWalEnabled,
    super.onConfigure,
  });

  @override
  final bool? androidWalEnabled;

  @override
  Map<String, Object?>? get extraOpenArguments =>
      _androidWalEnabledArguments(androidWalEnabled);

  @override
  String toString() {
    var parts = [
      if (androidWalEnabled != null) 'androidWalEnabled: $androidWalEnabled',
      if (onConfigure != null) 'onConfigure',
    ];
    return 'DefaultOpenDatabaseOptionsSqflitePlugin(${parts.join(', ')})';
  }
}

/// On iOS and macOS, sets the write-ahead logging mode of a database being
/// opened (Android manages it, with [androidWalEnabled]).
///
/// Not for a read-only database, where the pragma fails unless the file is
/// already in this mode, nor for an in-memory one.
Future<void> _walOnConfigure(Database db) async {
  if (defaultTargetPlatform == TargetPlatform.android ||
      isInMemoryDatabasePath(db.path) ||
      (db is SqfliteDatabase && db.options?.readOnly == true)) {
    return;
  }
  await db.setJournalMode('WAL');
}

final DatabaseFactory _databaseFactorySqflitePluginWal =
    databaseFactorySqflitePlugin.withDefaultOpenOptions(
      const DefaultOpenDatabaseOptionsSqflitePlugin(
        androidWalEnabled: true,
        onConfigure: _walOnConfigure,
      ),
    );

/// The factory of the sqflite plugin (Android, iOS, macOS) opening its
/// databases in write-ahead logging (WAL) mode, the other calls (delete,
/// exists, paths, bytes) being those of [databaseFactorySqflitePlugin].
///
/// On Android, write-ahead logging is managed by Android, as
/// [DefaultOpenDatabaseOptionsSqflitePlugin.androidWalEnabled] does: nothing
/// is needed in the manifest. On iOS and macOS, `PRAGMA journal_mode = WAL`
/// is run at each open, before the `onConfigure` of the open: a setting that
/// must come before it there (`PRAGMA auto_vacuum`) needs
/// `withDefaultOpenOptions()` with a [DefaultOpenDatabaseOptionsSqflitePlugin]
/// whose `onConfigure` sets both.
///
/// A read-only or an in-memory database is opened as
/// [databaseFactorySqflitePlugin] does.
///
/// ```dart
/// var db = await databaseFactorySqflitePluginWal.openDatabase(path);
/// // or for the databases of a package
/// var idbFactory = getIdbFactorySqflite(
///   databaseFactorySqflitePluginWal,
/// );
/// ```
///
/// It shares the databases of [databaseFactorySqflitePlugin]: a database is
/// a single instance per path by default, and one already open is returned
/// as is, its journal mode unchanged. Use this factory only for the
/// databases it configures.
///
/// On iOS and macOS the WAL mode is kept in the file: a database once opened
/// by this factory is still in WAL mode when [databaseFactorySqflitePlugin]
/// opens it later. On Android, an open without write-ahead logging sets
/// Android's default journal mode (`truncate`) back.
///
/// It can be the global `databaseFactory`, the one `openDatabase()` uses
/// (set it in `main()`, before any database is opened):
///
/// ```dart
/// databaseFactory = databaseFactorySqflitePluginWal;
/// ```
DatabaseFactory get databaseFactorySqflitePluginWal =>
    _databaseFactorySqflitePluginWal;
