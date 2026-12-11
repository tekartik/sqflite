import 'dart:async';
import 'dart:typed_data';

import 'package:sqflite_common/sqlite_api.dart';
import 'package:sqflite_common/src/database.dart';
import 'package:sqflite_common/src/factory.dart';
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
  /// with `sandbox()`, in any order.
  ///
  /// Over a factory of sqflite itself (the plugin, ffi, the web one, not a
  /// sandbox), the returned factory can be the global `databaseFactory`,
  /// the one `openDatabase()` uses:
  ///
  /// ```dart
  /// databaseFactory = databaseFactoryFfi.withDefaultOpenOptions(
  ///   DefaultOpenDatabaseOptions(
  ///     onConfigure: (db) => db.setJournalMode('WAL'),
  ///   ),
  /// );
  /// ```
  DatabaseFactory withDefaultOpenOptions(DefaultOpenDatabaseOptions options) {
    if (options.onConfigure == null && _extraOpenArguments(options) == null) {
      return this;
    }
    var delegate = this;
    if (delegate is SqfliteDatabaseFactory) {
      return _SqfliteDatabaseFactoryDefaultOpenOptionsImpl(
        delegate: delegate,
        defaultOptions: options,
      );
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

/// The factory under the default open options wrappers of [factory]
/// (`withDefaultOpenOptions`), [factory] itself if it is not one.
DatabaseFactory sqfliteDatabaseFactoryUnwrapDefaultOpenOptions(
  DatabaseFactory factory,
) {
  var current = factory;
  while (current is _SqfliteDatabaseFactoryDefaultOpenOptions) {
    current = current.delegate;
  }
  return current;
}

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

/// Over a factory of sqflite: one too, so that it can be the global
/// `databaseFactory` (and be given to what expects one, such as the logger).
///
/// The databases are those of [delegate], created by it: its internal calls
/// are forwarded as is.
class _SqfliteDatabaseFactoryDefaultOpenOptionsImpl
    extends _SqfliteDatabaseFactoryDefaultOpenOptions
    implements SqfliteDatabaseFactory, SqfliteDatabaseFactoryOpenOptionsMapper {
  _SqfliteDatabaseFactoryDefaultOpenOptionsImpl({
    required SqfliteDatabaseFactory delegate,
    required super.defaultOptions,
  }) : _impl = delegate,
       super(delegate: delegate);

  /// The wrapped factory, as a factory of sqflite.
  final SqfliteDatabaseFactory _impl;

  @override
  OpenDatabaseOptions mapOpenOptions(OpenDatabaseOptions? options) {
    var mapped = _applyTo(options);
    var impl = _impl;
    // As an open does: the ones of the wrapped factory on top.
    return impl is SqfliteDatabaseFactoryOpenOptionsMapper
        ? (impl as SqfliteDatabaseFactoryOpenOptionsMapper).mapOpenOptions(
            mapped,
          )
        : mapped;
  }

  @override
  Future<T> invokeMethod<T>(String method, [Object? arguments]) =>
      _impl.invokeMethod<T>(method, arguments);

  @override
  Future<T> wrapDatabaseException<T>(Future<T> Function() action) =>
      _impl.wrapDatabaseException<T>(action);

  @override
  SqfliteDatabase newDatabase(
    SqfliteDatabaseOpenHelper openHelper,
    String path,
  ) => _impl.newDatabase(openHelper, path);

  @override
  void removeDatabaseOpenHelper(String path) =>
      _impl.removeDatabaseOpenHelper(path);

  @override
  Future<void> closeDatabase(SqfliteDatabase database) =>
      _impl.closeDatabase(database);
}
