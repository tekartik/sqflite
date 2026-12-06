import 'dart:async';
import 'dart:js_interop';

// ignore: implementation_imports
import 'package:sqflite_common/src/constant.dart'
    show
        methodCloseDatabase,
        methodDatabaseExists,
        methodDeleteDatabase,
        methodOpenDatabase,
        methodReadDatabaseBytes,
        methodWriteDatabaseBytes;
import 'package:sqflite_common_ffi_web/sqflite_ffi_web.dart';
import 'package:sqflite_common_ffi_web/src/constant.dart' show sqlite3WasmFile;
import 'package:sqflite_common_ffi_web/src/import.dart';
import 'package:sqflite_common_ffi_web/src/sqflite_ffi_impl_web.dart'; // ignore: implementation_imports
import 'package:sqflite_common_ffi_web/src/utils.dart';
import 'package:sqflite_common_ffi_web/src/web/js_utils.dart';
import 'package:sqflite_common_ffi_web/src/web/load_sqlite.dart';
import 'package:sqflite_common_ffi_web/src/web/load_sqlite_web.dart'
    show SqfliteFfiWebContextExt;
import 'package:sqflite_common_ffi_web/src/web/opfs_databases.dart';
import 'package:web/web.dart' as web;

import 'constants.dart';
import 'transaction_pages.dart';

bool get _debug => sqliteFfiWebDebugWebWorker; // devWarning(true); // false
/// Shared worker globals
var swGlobals = <String, Object?>{};
var _log = print;
Future<SqfliteFfiWebContext>? _swContextFuture;
var _swOptions = SqfliteFfiWebOptions();

/// Loads sqlite3.wasm and the file system once, even when several calls
/// arrive before it is done (two tabs, or `Future.wait` of two opens): each
/// load is a separate sqlite3 instance and in-memory copy of the IndexedDB
/// storage. A failed load is retried on the next call.
Future<SqfliteFfiWebContext> _swContextReady() {
  return _swContextFuture ??= () async {
    try {
      if (_debug) {
        _log('$_shw loading wasm');
      }
      var context = await sqfliteFfiWebLoadSqlite3Wasm(
        _swOptions,
        fromWebWorker: true,
      );
      sqfliteFfiHandler = SqfliteFfiHandlerWeb(context);
      return context;
    } catch (e) {
      _swContextFuture = null;
      throw StateError(
        'sqflite web worker initialization failed '
        '(sqlite3.wasm: ${_swOptions.sqlite3WasmUri ?? sqlite3WasmFile}, '
        'IndexedDB: ${_swOptions.indexedDbName ?? 'sqflite_databases'}): $e',
      );
    }
  }();
}

const _opfsMethods = {
  methodOpenDatabase,
  methodDeleteDatabase,
  methodDatabaseExists,
  methodReadDatabaseBytes,
  methodWriteDatabaseBytes,
};

/// The caller that started the transaction of each database: a page
/// reopening its database after a hot restart rolls it back.
final _transactionPages = SqfliteWebTransactionPages();

/// Handles [call] sent by [caller] (null from a client before 1.3.1, then
/// no transaction is recovered).
Future<Object?> _handle(
  SqfliteFfiWebContext context,
  FfiMethodCall call,
  SqfliteWebCaller? caller,
) async {
  final result = await _handleCall(context, call);
  if (caller == null) return result;
  return _transactionPages.onResult(
    call.method,
    call.arguments,
    caller,
    result,
  );
}

/// The caller named in the call message [data], null without its ids.
SqfliteWebCaller? _callerOf(Map data) {
  final pageId = data[ffiWebPageIdKey];
  final runId = data[ffiWebRunIdKey];
  if (pageId is String && runId is String) {
    return (pageId: pageId, runId: runId);
  }
  return null;
}

Future<Object?> _handleCall(
  SqfliteFfiWebContext context,
  FfiMethodCall call,
) async {
  final fs = context.fs;
  if (fs is! OpfsDatabasesFileSystem) return call.handleImpl();
  final args = call.arguments;
  final arguments = args is Map ? args : null;
  final method = call.method;
  final path = switch (method) {
    methodCloseDatabase => ffiDbs[arguments?['id']]?.path,
    _ when _opfsMethods.contains(method) => arguments?['path'],
    _ => null,
  };
  if (path is! String) return call.handleImpl();
  if (method == methodDatabaseExists && !await fs.exists(path)) return false;
  return fs.use(path, () async {
    final result = await call.handleImpl();
    if (method == methodDeleteDatabase) await fs.delete(path);
    return result;
  }, openPaths: () => ffiDbs.values.map((db) => db.path).nonNulls);
}

/// Sometimes needed when debugging to ensure we are testing the new version
var _debugVersion = 2;

var _shw = '/shw$_debugVersion';

Future<void> _handleMessageEvent(web.Event event) async {
  var messageEvent = event as web.MessageEvent;
  var rawData = messageEvent.data?.dartifyValueStrict();
  var port = messageEvent.ports.toDart.first;
  try {
    if (rawData is String) {
      if (_debug) {
        _log('$_shw receive text message $rawData');
      }
      port.postMessage(rawData.toJS);
    } else {
      if (_debug) {
        _log('$_shw recv $rawData');
      }
      if (rawData is List) {
        var command = rawData[0];

        if (command == commandVarSet) {
          var data = rawData[1] as Map;
          var key = data['key'] as String;
          var value = data['value'] as Object?;
          _log('$_shw $command $key: $value');
          swGlobals[key] = value;
          port.postMessage(null);
        } else if (command == commandVarGet) {
          var data = rawData[1] as Map;
          var key = data['key'] as String;
          var value = swGlobals[key];
          _log('$_shw $command $key: $value');
          port.postMessage(
            {
              'result': {'key': key, 'value': value},
            }.jsifyValueStrict(),
          );
        } else {
          _log('$_shw $command unknown');
          port.postMessage(null);
        }
      } else if (rawData is Map) {
        var ffiMethodCall = FfiMethodCall.fromDataMap(rawData);

        if (_debug) {
          _log('$_shw method call $ffiMethodCall');
        }
        if (ffiMethodCall != null) {
          var method = ffiMethodCall.method;
          // Handle web options first, this is the first call done internally
          if (method == methodSetWebOptions) {
            var rawOptionsMap = ffiMethodCall.arguments as Map;
            _swOptions = sqfliteFfiWebOptionsFromMap(rawOptionsMap);
            port.postMessage(null);
            return;
          } else if (method == methodGetWebOptions) {
            var optionsMap = _swOptions.toMap();
            port.postMessage(
              FfiMethodResponse(
                result: optionsMap,
              ).toDataMap().jsifyValueStrict(),
            );
            return;
          } else if (method == methodOpfsSupported) {
            // No sqlite3.wasm needed to answer.
            port.postMessage(
              FfiMethodResponse(
                result: await sqfliteOpfsSupported(),
              ).toDataMap().jsifyValueStrict(),
            );
            return;
          }
          // Fix data
          ffiMethodCall = FfiMethodCall(
            method,
            dataFromEncodable(ffiMethodCall.arguments),
          );

          void postResponse(FfiMethodResponse response) {
            var data = response.toDataMap();
            if (_debug) {
              _log('$_shw resp $data ($port)');
            }
            port.postMessage(data.jsifyValueStrict());
          }

          try {
            // Init context on first call, an error is sent back as the
            // response of this call.
            final context = await _swContextReady();
            var result = await _handle(
              context,
              ffiMethodCall,
              _callerOf(rawData),
            );
            result = dataToEncodable(result);
            postResponse(FfiMethodResponse(result: result));
          } catch (e, st) {
            postResponse(FfiMethodResponse.fromException(e, st));
          }
        } else {
          _log('$_shw $rawData unknown');
          port.postMessage(null);
        }
      } else {
        _log('$_shw $rawData map unknown');
        port.postMessage(null);
      }
    }
  } catch (e, st) {
    _log('$_shw error caught $e $st');
    port.postMessage(null);
  }
}

/// Main shared worker entry point. It also works in a simple web worker
void mainSharedWorker(List<String> args) {
  // sqliteFfiWebDebugWebWorker = devWarning(true);
  if (_debug) {
    _log('$_shw main($_debugVersion)');
  }
  var zone = Zone.current;
  try {
    final scope = (globalContext as web.SharedWorkerGlobalScope);
    try {
      var scopeName = scope.name;
      if (_debug) {
        _log('$_shw scopeName: $scopeName');
      }
    } catch (e) {
      if (_debug) {
        _log('$_shw scope.name error $e');
      }
    }

    scope.onconnect = (web.Event event) {
      zone.run(() {
        if (_debug) {
          _log('$_shw onConnect()');
        }
        var connectEvent = event as web.MessageEvent;
        var port = connectEvent.ports.toDart[0];

        port.onmessage = (web.MessageEvent event) {
          zone.run(() {
            _handleMessageEvent(event);
          });
        }.toJS;
      });
    }.toJS;
  } catch (e) {
    if (_debug) {
      _log('$_shw not in shared worker, trying basic worker');
    }
  }

  final scope = (globalContext as web.DedicatedWorkerGlobalScope);
  if (_debug) {
    _log('$_shw basic worker support');
  }

  /// Handle basic web workers
  /// dirty hack
  try {
    scope.onmessage = (web.MessageEvent event) {
      zone.run(() {
        _handleMessageEvent(event);
      });
    }.toJS;
  } catch (e) {
    if (_debug) {
      _log('$_shw not in shared worker error $e');
    }
  }

  if (_debug) {
    _log('$_shw main done ($_debugVersion)');
  }
}
