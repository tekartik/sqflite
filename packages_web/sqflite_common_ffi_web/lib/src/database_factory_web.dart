import 'dart:js_interop';
import 'dart:js_interop_unsafe';
import 'dart:math';

import 'package:sqflite_common/sqlite_api.dart';
// ignore: implementation_imports
import 'package:sqflite_common/src/constant.dart' show methodOpenDatabase;
import 'package:sqflite_common_ffi_web/sqflite_ffi_web.dart';
import 'package:sqflite_common_ffi_web/src/open_options_check.dart';
import 'package:sqflite_common_ffi_web/src/sqflite_ffi_impl_web.dart'
    show SqfliteFfiHandlerWeb;
import 'package:sqflite_common_ffi_web/src/sw/constants.dart';
import 'package:sqflite_common_ffi_web/src/utils.dart';
import 'package:sqflite_common_ffi_web/src/web/load_sqlite_common.dart'
    show sqfliteFfiWebOptionsFromMap;
import 'package:sqflite_common_ffi_web/src/web/load_sqlite_web.dart'
    show
        SqfliteFfiWebContextExt,
        SqfliteFfiWebWorkerException,
        defaultSharedWorkerUri;
import 'package:sqflite_common_ffi_web/src/web_path.dart';
import 'package:synchronized/synchronized.dart';
import 'package:web/web.dart' as web;

import 'import.dart';

/// The Ffi database factory.
var databaseFactoryFfiWebNoWebWorkerImpl = () {
  return createDatabaseFactoryFfiWeb(noWebWorker: true);
}();

/// The Ffi database factory with basic worker
var databaseFactoryFfiWebBasicWorkerImpl = () {
  return createDatabaseFactoryFfiWeb(
    // ignore: invalid_use_of_visible_for_testing_member
    options: SqfliteFfiWebOptions(forceAsBasicWorker: true),
  );
}();

/// The Ffi database factory.
var databaseFactoryFfiWebImpl = () {
  return createDatabaseFactoryFfiWeb();
}();

/// The Ffi database factory storing the databases in OPFS.
var databaseFactoryFfiWebOpfsImpl = () {
  return createDatabaseFactoryFfiWeb(options: SqfliteFfiWebOptions(opfs: true));
}();

/// Asks the OPFS worker (the one of [databaseFactoryFfiWebOpfsImpl], or of
/// [options] with `opfs: true`) whether it can store databases in OPFS.
Future<bool> sqfliteFfiWebOpfsSupportedImpl({
  SqfliteFfiWebOptions? options,
}) async {
  final factory = options == null
      ? databaseFactoryFfiWebOpfsImpl
      : createDatabaseFactoryFfiWeb(
          options: sqfliteFfiWebOptionsFromMap({
            ...options.toMap(),
            'opfs': true,
          }),
        );
  return await (factory as SqfliteDatabaseFactoryMixin).invokeMethod<bool>(
    methodOpfsSupported,
  );
}

final _initLock = Lock();

/// The web factory: the sqflite_common factory with the web path resolution.
class _SqfliteDatabaseFactoryFfiWeb with SqfliteDatabaseFactoryMixin {
  _SqfliteDatabaseFactoryFfiWeb(this._invokeMethod, {required String tag}) {
    this.tag = tag;
  }

  final Future<dynamic> Function(String method, [Object? arguments])
  _invokeMethod;

  @override
  Future<T> invokeMethod<T>(String method, [Object? arguments]) async =>
      (await _invokeMethod(method, arguments)) as T;

  /// `x.db` and `/x.db` are the same database (the same file for sqlite),
  /// see [sqfliteFfiWebFixPath].
  @override
  Future<String> fixPath(String path) async =>
      sqfliteFfiWebFixPath(await super.fixPath(path));
}

/// Creates a web database factory with its own [options] (sqlite3.wasm and
/// worker urls, IndexedDB name).
///
/// SQLite runs in a shared worker (`sqflite_sw.js`), or in the page when
/// [noWebWorker] is true (only `sqlite3.wasm` needed, not safe across tabs).
/// [tag] names the factory in the logs.
///
/// Web only: throws [UnsupportedError] on io.
DatabaseFactory createDatabaseFactoryFfiWeb({
  SqfliteFfiWebOptions? options,
  bool noWebWorker = false,
  String? tag,
}) {
  var webOptions = options ??= SqfliteFfiWebOptions();
  if (noWebWorker && (webOptions.opfs ?? false)) {
    throw ArgumentError(
      'opfs needs a web worker, it does not work with noWebWorker: true',
    );
  }
  SqfliteFfiWebContext? context;
  return _SqfliteDatabaseFactoryFfiWeb(tag: tag ?? 'ffi_web', (
    String method, [
    Object? arguments,
  ]) async {
    if (method == methodOpenDatabase) {
      // singleInstance: false is not supported on the web
      checkOpenDatabaseArgumentsWeb(arguments);
    }
    final methodCall = FfiMethodCall(method, arguments);
    if (noWebWorker) {
      if (context == null) {
        await _initLock.synchronized(() async {
          context ??= await sqfliteFfiWebLoadSqlite3Wasm(webOptions);
          sqfliteFfiHandler = SqfliteFfiHandlerWeb(context!);
        });
      }
      return ffiMethodCallHandleNoWebWorker(methodCall, context!);
    } else {
      if (context == null) {
        await _initLock.synchronized(() async {
          context ??= await sqfliteFfiWebStartSharedWorker(webOptions);
          sqfliteFfiHandler = SqfliteFfiHandlerWeb(context!);
        });
      }

      return ffiMethodCallSendToWebWorker(methodCall, context!);
    }
  });
}

const _pageIdGlobalKey = 'sqfliteFfiWebPageId';

String _newId() =>
    '${DateTime.now().microsecondsSinceEpoch}-${Random().nextInt(1 << 30)}';

/// The id of this page, kept on `globalThis`: the same after a hot restart
/// (`main` runs again in the same page), another one in each tab. Sent with
/// every call to the worker with [sqfliteFfiWebRunId]: the worker then rolls
/// back a transaction left by a hot restart of this page only (see
/// `SqfliteWebTransactionPages`).
String get sqfliteFfiWebPageId {
  var id = (globalContext[_pageIdGlobalKey] as JSString?)?.toDart;
  if (id == null) {
    id = _newId();
    globalContext[_pageIdGlobalKey] = id.toJS;
  }
  return id;
}

/// Tests set it to act as another tab.
set sqfliteFfiWebPageId(String id) => globalContext[_pageIdGlobalKey] = id.toJS;

/// The id of this run of the Dart code: a hot restart resets the Dart
/// state, so the next run gets another one in the same page. Tests change
/// it to simulate a hot restart.
String sqfliteFfiWebRunId = _newId();

// Debug database factory web
bool get _debug => sqliteFfiWebDebugWebWorker;
var _log = print;

/// Handle method call not to call the web worker.
Future<dynamic> ffiMethodCallSendToWebWorker(
  FfiMethodCall methodCall,
  SqfliteFfiWebContext context,
) async {
  try {
    if (_debug) {
      // ignore: avoid_print
      _log('main_send: $methodCall');
    }
    var map = dataToEncodable({
      ...methodCall.toDataMap(),
      ffiWebPageIdKey: sqfliteFfiWebPageId,
      ffiWebRunIdKey: sqfliteFfiWebRunId,
    })!;
    var response = await context.sendRawMessage(map);
    if (_debug) {
      _log('main_recv: $response');
    }
    return dataFromEncodable(responseToResultOrThrow(response));
  } catch (e, st) {
    if (_debug) {
      _log(e);
      _log(st);
    }
    if (e is SqfliteFfiWebWorkerException) {
      web.console.error(
        '''
An error occurred while initializing the web worker.
This is likely due to a failure to find the worker javascript file at ${context.options.sharedWorkerUri ?? defaultSharedWorkerUri}

Please check the documentation at https://github.com/tekartik/sqflite/tree/master/packages_web/sqflite_common_ffi_web#setup-binaries to setup the needed binaries.
'''
            .toJS,
      );
    }
    rethrow;
  }
}

/// Handle a method call
Future<dynamic> ffiMethodCallHandleNoWebWorker(
  FfiMethodCall methodCall,
  SqfliteFfiWebContext context,
) async {
  try {
    if (_debug) {
      _log('handle $methodCall');
    }

    /// Handle web options (get only)
    var method = methodCall.method;
    if (method == methodGetWebOptions) {
      return context.options.toMap();
    }
    dynamic result = await methodCall.rawHandle();

    if (_debug) {
      _log('result: $result');
    }

    // devPrint('result: $result');
    return result;
  } catch (e, st) {
    if (_debug) {
      _log(e);
      _log(st);
    }
    throw methodCall.wrapAnyExceptionNoIsolate(e);
  }
}
