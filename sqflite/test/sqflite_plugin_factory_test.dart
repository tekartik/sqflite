import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite/sqflite.dart';
// ignore: implementation_imports
import 'package:sqflite_common/src/utils.dart' as impl;

const _channel = MethodChannel('com.tekartik.sqflite');

void _setMockHandler(Future<Object?>? Function(MethodCall call)? handler) {
  TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
      .setMockMethodCallHandler(_channel, handler);
}

/// `databaseFactorySqflitePlugin` (sqflite's own method channel factory) must
/// behave as the one of sqflite_platform_interface (registered by
/// sqflite_android and sqflite_darwin).
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final factory = databaseFactorySqflitePlugin;
  late Directory dir;
  setUpAll(() async {
    dir = await Directory.systemTemp.createTemp('sqflite_plugin_factory');
    await factory.setDatabasesPath(dir.path);
  });
  tearDownAll(() async {
    await dir.delete(recursive: true);
  });
  tearDown(() {
    _setMockHandler(null);
  });

  test('relative database bytes path in the databases path', () async {
    const name = 'sqflite_plugin_factory_bytes.db';
    final cwdFile = File(name);
    try {
      final bytes = Uint8List.fromList([1, 2, 3]);
      await factory.writeDatabaseBytes(name, bytes);
      expect(
        File('${dir.path}${Platform.pathSeparator}$name').readAsBytesSync(),
        bytes,
      );
      expect(cwdFile.existsSync(), isFalse);
      expect(await factory.readDatabaseBytes(name), bytes);
    } finally {
      if (cwdFile.existsSync()) {
        cwdFile.deleteSync();
      }
    }
  });

  test('sqlite_error without message', () async {
    _setMockHandler((call) async {
      throw PlatformException(code: 'sqlite_error', message: null);
    });
    try {
      await factory.openDatabase('no_message.db');
      fail('should fail');
    } on DatabaseException catch (e) {
      expect(e, isA<DatabaseException>());
    }
  });

  group('databaseFactorySqflitePluginWithDefaultOpenOptions', () {
    /// The arguments of the open calls received by the plugin.
    late List<Object?> openArguments;
    var lastId = 0;
    setUp(() {
      openArguments = [];
      _setMockHandler((call) async {
        if (call.method == 'openDatabase') {
          openArguments.add(call.arguments);
          return ++lastId;
        }
        return null;
      });
    });
    tearDown(() {
      debugDefaultTargetPlatformOverride = null;
    });
    String dbPath(String name) => '${dir.path}${Platform.pathSeparator}$name';

    /// Opens and closes [name], returns the arguments the plugin received.
    Future<Object?> openCloseArguments(
      DatabaseFactory factory,
      String name, {
      OpenDatabaseOptions? options,
    }) async {
      var db = await factory.openDatabase(name, options: options);
      await db.close();
      return openArguments.last;
    }

    test('androidWalEnabled', () async {
      debugDefaultTargetPlatformOverride = TargetPlatform.android;
      var walFactory = databaseFactorySqflitePluginWithDefaultOpenOptions(
        const DefaultOpenDatabaseOptionsSqflitePlugin(androidWalEnabled: true),
      );
      expect(walFactory, isNot(same(factory)));
      // Without options, with options.
      expect(await openCloseArguments(walFactory, 'wal_true.db'), {
        'path': dbPath('wal_true.db'),
        'singleInstance': true,
        'androidWalEnabled': true,
      });
      expect(
        await openCloseArguments(
          walFactory,
          'wal_true_not_single.db',
          options: OpenDatabaseOptions(singleInstance: false),
        ),
        {
          'path': dbPath('wal_true_not_single.db'),
          'singleInstance': false,
          'androidWalEnabled': true,
        },
      );
      // Explicitly off, whatever the manifest.
      expect(
        await openCloseArguments(
          databaseFactorySqflitePluginWithDefaultOpenOptions(
            const DefaultOpenDatabaseOptionsSqflitePlugin(
              androidWalEnabled: false,
            ),
          ),
          'wal_false.db',
        ),
        {
          'path': dbPath('wal_false.db'),
          'singleInstance': true,
          'androidWalEnabled': false,
        },
      );
      // Not sent for a read-only nor an in-memory database.
      expect(
        await openCloseArguments(
          walFactory,
          'wal_read_only.db',
          options: OpenDatabaseOptions(readOnly: true),
        ),
        {
          'path': dbPath('wal_read_only.db'),
          'readOnly': true,
          'singleInstance': true,
        },
      );
      expect(await openCloseArguments(walFactory, inMemoryDatabasePath), {
        'path': inMemoryDatabasePath,
        'singleInstance': false,
      });
      // Not sent by the plugin factory itself, the manifest decides.
      expect(await openCloseArguments(factory, 'wal_default.db'), {
        'path': dbPath('wal_default.db'),
        'singleInstance': true,
      });
    });

    test('androidWalEnabled, Android only', () async {
      var walFactory = databaseFactorySqflitePluginWithDefaultOpenOptions(
        const DefaultOpenDatabaseOptionsSqflitePlugin(androidWalEnabled: true),
      );
      for (var platform in [TargetPlatform.iOS, TargetPlatform.macOS]) {
        debugDefaultTargetPlatformOverride = platform;
        expect(
          await openCloseArguments(walFactory, 'wal_${platform.name}.db'),
          {'path': dbPath('wal_${platform.name}.db'), 'singleInstance': true},
        );
      }
    });

    test('onConfigure first, then the one of the open', () async {
      debugDefaultTargetPlatformOverride = TargetPlatform.android;
      var order = <String>[];
      Database? configuredDb;
      var configured = databaseFactorySqflitePluginWithDefaultOpenOptions(
        DefaultOpenDatabaseOptionsSqflitePlugin(
          androidWalEnabled: true,
          onConfigure: (db) {
            configuredDb = db;
            order.add('default');
          },
        ),
      );
      var db = await configured.openDatabase(
        'on_configure.db',
        options: OpenDatabaseOptions(onConfigure: (db) => order.add('open')),
      );
      expect(order, ['default', 'open']);
      expect(configuredDb, same(db));
      expect(openArguments.last, {
        'path': dbPath('on_configure.db'),
        'singleInstance': true,
        'androidWalEnabled': true,
      });
      await db.close();

      // Alone: called for an open without options, nothing sent.
      order.clear();
      expect(
        await openCloseArguments(
          databaseFactorySqflitePluginWithDefaultOpenOptions(
            DefaultOpenDatabaseOptionsSqflitePlugin(
              onConfigure: (db) => order.add('default'),
            ),
          ),
          'on_configure_only.db',
        ),
        {'path': dbPath('on_configure_only.db'), 'singleInstance': true},
      );
      expect(order, ['default']);
    });

    test('an exception in onConfigure fails the open', () async {
      var configured = databaseFactorySqflitePluginWithDefaultOpenOptions(
        DefaultOpenDatabaseOptionsSqflitePlugin(
          onConfigure: (db) => throw StateError('onConfigure'),
        ),
      );
      await expectLater(
        () => configured.openDatabase('on_configure_error.db'),
        throwsStateError,
      );
    });

    test('nothing to apply', () {
      expect(
        databaseFactorySqflitePluginWithDefaultOpenOptions(
          const DefaultOpenDatabaseOptionsSqflitePlugin(),
        ),
        same(factory),
      );
    });

    test('the databases of the plugin factory', () async {
      debugDefaultTargetPlatformOverride = TargetPlatform.android;
      var walFactory = databaseFactorySqflitePluginWithDefaultOpenOptions(
        const DefaultOpenDatabaseOptionsSqflitePlugin(androidWalEnabled: true),
      );
      expect(await walFactory.getDatabasesPath(), dir.path);
      // A single instance per path: the one already open is returned, the
      // options are not applied again.
      var db = await factory.openDatabase('shared.db');
      expect(await walFactory.openDatabase('shared.db'), same(db));
      expect(openArguments, [
        {'path': dbPath('shared.db'), 'singleInstance': true},
      ]);
      await db.close();
      expect(
        const DefaultOpenDatabaseOptionsSqflitePlugin(
          androidWalEnabled: true,
        ).toString(),
        'DefaultOpenDatabaseOptionsSqflitePlugin(androidWalEnabled: true)',
      );
    });
  });

  group('setLockWarningInfo', () {
    final duration = impl.lockWarningDuration;
    final callback = impl.lockWarningCallback;
    tearDown(() {
      impl.lockWarningDuration = duration;
      impl.lockWarningCallback = callback;
    });
    test('duration only', () {
      Sqflite.setLockWarningInfo(duration: const Duration(seconds: 3));
      expect(impl.lockWarningDuration, const Duration(seconds: 3));
      expect(impl.lockWarningCallback, callback);
    });
    test('callback only', () {
      void silent() {}
      Sqflite.setLockWarningInfo(callback: silent);
      expect(impl.lockWarningDuration, duration);
      expect(impl.lockWarningCallback, silent);
    });
  });
}
