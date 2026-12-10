import 'dart:async';
import 'dart:typed_data';

import 'package:sqflite_common/sqlite_api.dart';
import 'package:sqflite_common/src/open_options.dart';

/// Open options a factory applies to every database it opens, see
/// [SqfliteDatabaseFactoryDefaultOpenOptionsExtension.withDefaultOpenOptions].
///
/// They are not a fallback: they are applied on top of the
/// [OpenDatabaseOptions] given to each `openDatabase` call.
///
/// An implementation may add its own options to it
/// (`DefaultOpenDatabaseOptionsSqflitePlugin` of `package:sqflite`, for
/// Android): given to `withDefaultOpenOptions` like this one.
class DefaultOpenDatabaseOptions {
  /// Default open options.
  ///
  /// [onConfigure] is called with the database each time one is opened,
  /// before the `onConfigure` of the [OpenDatabaseOptions] of the open, if
  /// any: the place for connection settings such as the journal mode
  /// (`db.setJournalMode('WAL')`), the key of an encrypted database
  /// (`PRAGMA key`, which must be the first statement) or other pragmas.
  const DefaultOpenDatabaseOptions({this.onConfigure});

  /// Called with the database each time one is opened, first, before the
  /// `onConfigure` of the open, null for none.
  ///
  /// As [OpenDatabaseOptions.onConfigure], it runs outside any transaction,
  /// for a read-only open too, and an exception it throws fails the open.
  ///
  /// A setting that writes to the file fails on a read-only open:
  /// `db.setJournalMode('WAL')` throws there ("attempt to write a readonly
  /// database") unless the file is already in WAL mode. Catch it in the
  /// callback when databases of this factory are opened read-only.
  final OnDatabaseConfigureFn? onConfigure;

  @override
  String toString() =>
      'DefaultOpenDatabaseOptions(${onConfigure != null ? 'onConfigure' : ''})';
}

/// Database factory default open options extension.
extension SqfliteDatabaseFactoryDefaultOpenOptionsExtension on DatabaseFactory {
  /// A factory applying [options] to every database it opens, the other
  /// calls (delete, exists, paths, bytes) being those of this factory.
  ///
  /// [DefaultOpenDatabaseOptions.onConfigure] is called first, then the
  /// `onConfigure` of the options of the open: a package opening its own
  /// databases with its own options (and `onConfigure`) on the returned
  /// factory gets the settings too.
  ///
  /// ```dart
  /// var factory = databaseFactoryFfi.withDefaultOpenOptions(
  ///   DefaultOpenDatabaseOptions(
  ///     onConfigure: (db) => db.setJournalMode('WAL'),
  ///   ),
  /// );
  /// ```
  ///
  /// Called again on the returned factory, the options add up, the first
  /// given running first. With nothing to apply, this factory is returned.
  ///
  /// A database is a single instance per path by default, in this factory
  /// too: one already open, through this factory or the returned one, is
  /// returned as is, [options] are not applied again. Use the returned
  /// factory only for the databases it configures.
  ///
  /// Works with any [DatabaseFactory] implementation (sqflite, ffi, web) and
  /// with `sandbox()`, in any order. The returned factory cannot be set as
  /// the global `databaseFactory`.
  DatabaseFactory withDefaultOpenOptions(DefaultOpenDatabaseOptions options) {
    if (options.onConfigure == null && _extraOpenArguments(options) == null) {
      return this;
    }
    return _SqfliteDatabaseFactoryDefaultOpenOptions(
      delegate: this,
      defaultOptions: options,
    );
  }
}

/// The arguments the default options of an implementation add to the open
/// call, null for none.
Map<String, Object?>? _extraOpenArguments(DefaultOpenDatabaseOptions options) =>
    options is SqfliteDefaultOpenDatabaseOptionsImpl
    ? (options as SqfliteDefaultOpenDatabaseOptionsImpl).extraOpenArguments
    : null;

class _SqfliteDatabaseFactoryDefaultOpenOptions implements DatabaseFactory {
  _SqfliteDatabaseFactoryDefaultOpenOptions({
    required this.delegate,
    required this.defaultOptions,
  });

  /// The wrapped factory.
  final DatabaseFactory delegate;

  /// The options applied to each open.
  final DefaultOpenDatabaseOptions defaultOptions;

  /// The options of an open with the default ones applied.
  ///
  /// A [SqfliteOpenDatabaseOptions], which the factories expect, keeping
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
    var extraOpenArguments = <String, Object?>{
      ...?_extraOpenArguments(defaultOptions),
      // The ones of the open, or of default options applied after these, win.
      if (options is SqfliteOpenDatabaseOptions) ...?options.extraOpenArguments,
    };
    return SqfliteOpenDatabaseOptions(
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
      extraOpenArguments: extraOpenArguments.isEmpty
          ? null
          : extraOpenArguments,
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
  String toString() => 'defaultOpenOptions($delegate)';
}
