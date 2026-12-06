import 'dart:js_interop';
import 'dart:js_interop_unsafe';

import 'package:sqflite_common_ffi_web/sqflite_ffi_web.dart';
import 'package:sqflite_common_ffi_web/src/constant.dart';
import 'package:sqflite_common_ffi_web/src/database_factory_web.dart';
import 'package:sqflite_common_ffi_web/src/import.dart';
import 'package:sqflite_common_ffi_web/src/sw/constants.dart';
import 'package:sqlite3/wasm.dart';
import 'package:web/web.dart' as web;

import 'opfs_databases.dart';
import 'worker_message_utils.dart';

bool get _debug => sqliteFfiWebDebugWebWorker;

var _swc = workerClientLogPrefix; // Log prefix
var _log = print;

/// Load base file system
Future<SqfliteFfiWebContext> sqfliteFfiWebLoadSqlite3FileSystem(
  SqfliteFfiWebOptions options,
) async {
  if (options.inMemory ?? false) {
    // Nothing persisted, indexedDbName is ignored.
    return SqfliteFfiWebContextImpl(
      options: options,
      fs: InMemoryFileSystem(name: sqfliteWebInMemoryVfsName),
    );
  }
  if (options.opfs ?? false) {
    return SqfliteFfiWebContextImpl(
      options: options,
      fs: OpfsDatabasesFileSystem(),
    );
  }
  var indexedDbName = options.indexedDbName ?? 'sqflite_databases';
  final fs = await IndexedDbFileSystem.open(
    dbName: indexedDbName,
    vfsName: sqfliteWebIndexedDbVfsName,
  );
  return SqfliteFfiWebContextImpl(options: options, fs: fs);
}

var _defaultSqlite3WasmUri = Uri.parse('sqlite3.wasm');

/// Default shared worker Uri.
var defaultSharedWorkerUri = Uri.parse(sqfliteSharedWorkerJsFile);

/// Default indexedDB name is /sqflite
Future<SqfliteFfiWebContext> sqfliteFfiWebLoadSqlite3Wasm(
  SqfliteFfiWebOptions options, {
  SqfliteFfiWebContext? context,
  bool? fromWebWorker,
}) async {
  context ??= await sqfliteFfiWebLoadSqlite3FileSystem(options);
  var uri = options.sqlite3WasmUri ?? _defaultSqlite3WasmUri;
  if (_debug) {
    _log('Loading sqlite3.wasm from $uri');
  }

  var webContext = (context as SqfliteFfiWebContextImpl);
  final fs =
      webContext.fs ?? InMemoryFileSystem(name: sqfliteWebInMemoryVfsName);
  var wasmSqlite3 = await WasmSqlite3.loadFromUrl(uri);
  wasmSqlite3.registerVirtualFileSystem(fs, makeDefault: true);

  return SqfliteFfiWebContextImpl(
    options: options,
    fs: fs,
    wasmSqlite3: wasmSqlite3,
  );
}

String _opfsWorkerKey(Uri uri) => 'sqflite_opfs_worker:$uri';

/// Start web worker (from client)
Future<SqfliteFfiWebContext> sqfliteFfiWebStartSharedWorker(
  SqfliteFfiWebOptions options,
) async {
  try {
    var name = 'sqflite_common_ffi_web';
    var sharedWorkerUri = options.sharedWorkerUri ?? defaultSharedWorkerUri;
    web.SharedWorker? sharedWorker;
    web.Worker? worker;
    try {
      // OPFS sync access handles exist only in dedicated workers.
      if (!(options.forceAsBasicWorker ?? false) && !(options.opfs ?? false)) {
        if (_debug) {
          _log(
            '$_swc registering shared worker $sharedWorkerUri (name: $name)',
          );
        }
        sharedWorker = web.SharedWorker(
          sharedWorkerUri.toString().toJS,
          name.toJS,
        );
      }
    } catch (e) {
      if (_debug) {
        _log('SharedWorker creation failed $e');
      }
    }
    if (sharedWorker == null) {
      if (_debug) {
        _log('$_swc registering worker $sharedWorkerUri');
      }
      // A hot restart runs main again while the previous worker still holds
      // the OPFS files: reuse it, as a shared worker would be.
      worker = (options.opfs ?? false)
          ? globalContext[_opfsWorkerKey(sharedWorkerUri)] as web.Worker?
          : null;
      worker ??= web.Worker(sharedWorkerUri.toString().toJS);
    }

    var context = SqfliteFfiWebContextImpl(
      options: options,
      sharedWorker: sharedWorker,
      worker: worker,
    );

    /// Send options before any other call
    if (options.indexedDbName != null ||
        options.sqlite3WasmUri != null ||
        options.sharedWorkerUri != null ||
        options.forceAsBasicWorker != null ||
        options.inMemory != null ||
        options.opfs != null) {
      if (_debug) {
        _log('$_swc setting options ${options.toMap()}');
      }
      var optionsMethodCall = FfiMethodCall(
        methodSetWebOptions,
        options.toMap(),
      );
      await ffiMethodCallSendToWebWorker(optionsMethodCall, context);
    }
    if (options.opfs ?? false) {
      final workerOptions = await ffiMethodCallSendToWebWorker(
        const FfiMethodCall(methodGetWebOptions),
        context,
      );
      // A worker built before the option drops it and keeps using IndexedDB.
      if ((workerOptions as Map?)?['opfs'] != true) {
        worker?.terminate();
        throw StateError(
          '$sharedWorkerUri does not support opfs, run '
          '`dart run sqflite_common_ffi_web:setup` again',
        );
      }
      globalContext[_opfsWorkerKey(sharedWorkerUri)] = worker;
    }
    return context;
  } catch (e, st) {
    if (_debug) {
      _log('sqfliteFfiWebLoadSqlite3Wasm failed: $e');
      _log(st);
    }
    rethrow;
  }
}

/// Web implementation with shared worker
class SqfliteFfiWebContextImpl extends SqfliteFfiWebContext {
  /// Web implementation with shared worker
  SqfliteFfiWebContextImpl({
    required super.options,
    this.fs,
    this.wasmSqlite3,
    this.sharedWorker,
    this.worker,
  }) {
    if (sharedWorker != null) {
      rawMessageSender = RawMessageSenderSharedWorker(sharedWorker!);
    }
    if (worker != null) {
      rawMessageSender = RawMessageSenderToWorker(worker!);
    }
  }

  /// Null when using shared worker
  final VirtualFileSystem? fs;

  /// Null when using shared worker
  final WasmSqlite3? wasmSqlite3;

  /// Optional Client shared worker
  final web.SharedWorker? sharedWorker;

  /// Optional Client basic worker (if sharedWorker not working)
  final web.Worker? worker;

  /// Raw message sender to either shared worker or basic worker
  late final RawMessageSender rawMessageSender;
}

/// Web context extension for web only
extension SqfliteFfiWebContextExt on SqfliteFfiWebContext {
  SqfliteFfiWebContextImpl get _context => this as SqfliteFfiWebContextImpl;

  /// File system if any
  VirtualFileSystem? get fs => _context.fs;

  /// Shared worker if any
  web.SharedWorker? get sharedWorker => _context.sharedWorker;

  /// Web worker if any
  web.SharedWorker? get webWorker => _context.sharedWorker;

  /// Loaded wasm if any
  WasmSqlite3? get wasmSqlite3 => _context.wasmSqlite3;

  /// Send raw message to worker
  Future<Object?> sendRawMessage(Object message) =>
      _context.rawMessageSender.sendRawMessage(message);
}

/// Web specific exception. For now only sent when catching a web worker error.
class SqfliteFfiWebWorkerException implements Exception {
  @override
  String toString() => 'SqfliteFfiWebException()';
}
