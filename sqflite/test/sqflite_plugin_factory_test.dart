import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite/sqflite.dart';
import 'package:sqflite_common/sqflite_logger.dart';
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

  group('open options of the plugin', () {
    /// The arguments of the open calls received by the plugin.
    late List<Object?> openArguments;

    /// The sql of the statements received by the plugin.
    late List<Object?> statements;
    var lastId = 0;
    setUp(() {
      openArguments = [];
      statements = [];
      _setMockHandler((call) async {
        if (call.method == 'openDatabase') {
          openArguments.add(call.arguments);
          return ++lastId;
        }
        var arguments = call.arguments;
        if (arguments is Map && arguments['sql'] != null) {
          statements.add(arguments['sql']);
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

    test('OpenDatabaseOptionsSqflitePlugin', () async {
      debugDefaultTargetPlatformOverride = TargetPlatform.android;
      for (var enabled in [true, false]) {
        expect(
          await openCloseArguments(
            factory,
            'open_$enabled.db',
            options: OpenDatabaseOptionsSqflitePlugin(
              androidWalEnabled: enabled,
            ),
          ),
          {
            'androidWalEnabled': enabled,
            'path': dbPath('open_$enabled.db'),
            'singleInstance': true,
          },
        );
      }
      // Not set: nothing sent, as with OpenDatabaseOptions. The other
      // options are the ones of OpenDatabaseOptions.
      var calls = <String>[];
      expect(
        await openCloseArguments(
          factory,
          'open_null.db',
          options: OpenDatabaseOptionsSqflitePlugin(
            readOnly: true,
            singleInstance: false,
            onConfigure: (db) => calls.add('onConfigure'),
            onOpen: (db) => calls.add('onOpen'),
          ),
        ),
        {
          'path': dbPath('open_null.db'),
          'readOnly': true,
          'singleInstance': false,
        },
      );
      expect(calls, ['onConfigure', 'onOpen']);

      // Android only.
      for (var platform in [TargetPlatform.iOS, TargetPlatform.macOS]) {
        debugDefaultTargetPlatformOverride = platform;
        expect(
          await openCloseArguments(
            factory,
            'open_${platform.name}.db',
            options: OpenDatabaseOptionsSqflitePlugin(androidWalEnabled: true),
          ),
          {'path': dbPath('open_${platform.name}.db'), 'singleInstance': true},
        );
      }
    });

    test('DefaultOpenDatabaseOptionsSqflitePlugin', () async {
      debugDefaultTargetPlatformOverride = TargetPlatform.android;
      var order = <String>[];
      Database? configuredDb;
      var walFactory = factory.withDefaultOpenOptions(
        DefaultOpenDatabaseOptionsSqflitePlugin(
          androidWalEnabled: true,
          onConfigure: (db) {
            configuredDb = db;
            order.add('default');
          },
        ),
      );
      expect(walFactory, isNot(same(factory)));
      expect(await walFactory.getDatabasesPath(), dir.path);

      // An open without options, then with its own: onConfigure first, the
      // other options of the open are kept.
      expect(await openCloseArguments(walFactory, 'default.db'), {
        'androidWalEnabled': true,
        'path': dbPath('default.db'),
        'singleInstance': true,
      });
      expect(order, ['default']);
      order.clear();
      var db = await walFactory.openDatabase(
        'default.db',
        options: OpenDatabaseOptions(
          singleInstance: false,
          onConfigure: (db) => order.add('open'),
        ),
      );
      expect(order, ['default', 'open']);
      expect(configuredDb, same(db));
      expect(openArguments.last, {
        'androidWalEnabled': true,
        'path': dbPath('default.db'),
        'singleInstance': false,
      });
      await db.close();

      // The option of an open wins over the one of the factory.
      expect(
        await openCloseArguments(
          walFactory,
          'default.db',
          options: OpenDatabaseOptionsSqflitePlugin(androidWalEnabled: false),
        ),
        {
          'androidWalEnabled': false,
          'path': dbPath('default.db'),
          'singleInstance': true,
        },
      );
      // And so do default options given after: false whatever the manifest.
      expect(
        await openCloseArguments(
          walFactory.withDefaultOpenOptions(
            const DefaultOpenDatabaseOptionsSqflitePlugin(
              androidWalEnabled: false,
            ),
          ),
          'default.db',
        ),
        {
          'androidWalEnabled': false,
          'path': dbPath('default.db'),
          'singleInstance': true,
        },
      );
      // Not sent by the plugin factory itself.
      expect(await openCloseArguments(factory, 'default.db'), {
        'path': dbPath('default.db'),
        'singleInstance': true,
      });

      // An exception in onConfigure fails the open.
      await expectLater(
        () => factory
            .withDefaultOpenOptions(
              DefaultOpenDatabaseOptionsSqflitePlugin(
                onConfigure: (db) => throw StateError('onConfigure'),
              ),
            )
            .openDatabase('default_error.db'),
        throwsStateError,
      );

      expect(
        const DefaultOpenDatabaseOptionsSqflitePlugin(
          androidWalEnabled: true,
        ).toString(),
        'DefaultOpenDatabaseOptionsSqflitePlugin(androidWalEnabled: true)',
      );
    });

    test('DefaultOpenDatabaseOptionsSqflitePlugin, Android only', () async {
      for (var platform in [TargetPlatform.iOS, TargetPlatform.macOS]) {
        debugDefaultTargetPlatformOverride = platform;
        // Nothing to apply there.
        expect(
          factory.withDefaultOpenOptions(
            const DefaultOpenDatabaseOptionsSqflitePlugin(
              androidWalEnabled: true,
            ),
          ),
          same(factory),
        );
        var configured = false;
        expect(
          await openCloseArguments(
            factory.withDefaultOpenOptions(
              DefaultOpenDatabaseOptionsSqflitePlugin(
                androidWalEnabled: true,
                onConfigure: (db) => configured = true,
              ),
            ),
            'default_${platform.name}.db',
          ),
          {
            'path': dbPath('default_${platform.name}.db'),
            'singleInstance': true,
          },
        );
        expect(configured, isTrue);
      }
      // Nothing set: the factory itself.
      debugDefaultTargetPlatformOverride = TargetPlatform.android;
      expect(
        factory.withDefaultOpenOptions(
          const DefaultOpenDatabaseOptionsSqflitePlugin(),
        ),
        same(factory),
      );
    });

    test('databaseFactorySqflitePluginWal', () async {
      var walFactory = databaseFactorySqflitePluginWal;
      expect(walFactory, isNot(same(factory)));
      expect(databaseFactorySqflitePluginWal, same(walFactory));
      expect(await walFactory.getDatabasesPath(), dir.path);

      // Android: managed by Android, no pragma.
      debugDefaultTargetPlatformOverride = TargetPlatform.android;
      expect(await openCloseArguments(walFactory, 'wal_factory_android.db'), {
        'androidWalEnabled': true,
        'path': dbPath('wal_factory_android.db'),
        'singleInstance': true,
      });
      expect(statements, isEmpty);

      // iOS, macOS: the pragma at each open, before the onConfigure of the
      // open.
      for (var platform in [TargetPlatform.iOS, TargetPlatform.macOS]) {
        debugDefaultTargetPlatformOverride = platform;
        statements.clear();
        var name = 'wal_factory_${platform.name}.db';
        expect(
          await openCloseArguments(
            walFactory,
            name,
            options: OpenDatabaseOptions(
              onConfigure: (db) => db.execute('PRAGMA foreign_keys = ON'),
            ),
          ),
          {'path': dbPath(name), 'singleInstance': true},
        );
        expect(statements, [
          'PRAGMA journal_mode = WAL',
          'PRAGMA foreign_keys = ON',
        ]);
        // Opened again: set again.
        statements.clear();
        await openCloseArguments(walFactory, name);
        expect(statements, ['PRAGMA journal_mode = WAL']);

        // Not for a read-only nor an in-memory database.
        statements.clear();
        expect(
          await openCloseArguments(
            walFactory,
            name,
            options: OpenDatabaseOptions(readOnly: true),
          ),
          {'path': dbPath(name), 'readOnly': true, 'singleInstance': true},
        );
        await openCloseArguments(walFactory, inMemoryDatabasePath);
        expect(statements, isEmpty);
      }
    });

    test('databaseFactorySqflitePluginWal as the global factory', () async {
      debugDefaultTargetPlatformOverride = TargetPlatform.android;
      var previous = databaseFactoryOrNull;
      try {
        databaseFactoryOrNull = databaseFactorySqflitePluginWal;
        // The global open.
        var db = await openDatabase(dbPath('wal_global.db'));
        await db.close();
        expect(openArguments.last, {
          'androidWalEnabled': true,
          'path': dbPath('wal_global.db'),
          'singleInstance': true,
        });

        // A logger built on it keeps the mode.
        // ignore: experimental_member_use
        databaseFactoryOrNull = SqfliteDatabaseFactoryLogger(
          databaseFactorySqflitePluginWal,
          options: SqfliteLoggerOptions(log: (event) {}),
        );
        db = await openDatabase(dbPath('wal_global_logger.db'));
        await db.close();
        expect(openArguments.last, {
          'androidWalEnabled': true,
          'path': dbPath('wal_global_logger.db'),
          'singleInstance': true,
        });
      } finally {
        databaseFactoryOrNull = previous;
      }
    });

    test('the databases of the plugin factory', () async {
      debugDefaultTargetPlatformOverride = TargetPlatform.android;
      // A single instance per path: the one already open is returned, the
      // options are not applied again.
      var db = await factory.openDatabase('shared.db');
      expect(
        await databaseFactorySqflitePluginWal.openDatabase('shared.db'),
        same(db),
      );
      expect(openArguments, [
        {'path': dbPath('shared.db'), 'singleInstance': true},
      ]);
      await db.close();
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
