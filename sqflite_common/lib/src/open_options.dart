import 'package:sqflite_common/sqlite_api.dart';
import 'package:sqflite_common/src/env_utils.dart';

/// Options to open a database
/// See [openDatabase] for details
class SqfliteOpenDatabaseOptions implements OpenDatabaseOptions {
  /// See [openDatabase] for details
  SqfliteOpenDatabaseOptions({
    this.version,
    this.onConfigure,
    this.onCreate,
    this.onUpgrade,
    this.onDowngrade,
    this.onOpen,
    bool? readOnly = false,
    bool? singleInstance = true,
    bool? rollbackActiveTransactionOnOpen,
    this.extraOpenArguments,
  }) : readOnly = readOnly ?? false,
       singleInstance = singleInstance ?? true,
       rollbackActiveTransactionOnOpen =
           rollbackActiveTransactionOnOpen ?? (isDebug);

  @override
  final int? version;
  @override
  final OnDatabaseConfigureFn? onConfigure;
  @override
  final OnDatabaseCreateFn? onCreate;
  @override
  final OnDatabaseVersionChangeFn? onUpgrade;
  @override
  OnDatabaseVersionChangeFn? onDowngrade;
  @override
  final OnDatabaseOpenFn? onOpen;
  @override
  final bool readOnly;
  @override
  final bool singleInstance;

  /// Experimental
  final bool rollbackActiveTransactionOnOpen;

  /// Internal. Arguments added to the open call sent to the implementation
  /// (the plugin, the ffi handler), for the options one of them defines,
  /// null for none. An implementation ignores the ones it does not know;
  /// they never replace the ones of sqflite (path, read-only, single
  /// instance).
  ///
  /// The options class of an implementation overrides it (the sqflite plugin
  /// has one for its Android options).
  final Map<String, Object?>? extraOpenArguments;

  @override
  String toString() {
    final map = <String, Object?>{};
    if (version != null) {
      map['version'] = version;
    }
    map['readOnly'] = readOnly;
    map['singleInstance'] = singleInstance;
    return map.toString();
  }
}

/// Internal. Implemented by the default open options of an implementation
/// (the ones the sqflite plugin adds to `DefaultOpenDatabaseOptions`) that
/// add arguments to the open call of each database, see
/// [SqfliteOpenDatabaseOptions.extraOpenArguments].
abstract interface class SqfliteDefaultOpenDatabaseOptionsImpl {
  /// The arguments added to the open call, null for none. The ones the
  /// options of an open already carry win, as do the ones of default options
  /// applied after these.
  Map<String, Object?>? get extraOpenArguments;
}
