import 'dart:async';
import 'dart:typed_data';

import 'package:path/path.dart' as p;
import 'package:sqflite_common/sqflite.dart'
    show databaseFactory, databaseFactoryOrNull, openDatabase;
import 'package:sqflite_common/sqlite_api.dart';
import 'package:sqflite_common/src/factory.dart';
import 'package:sqflite_common/src/internals.dart';
import 'package:sqflite_common/src/logger/sqflite_logger.dart';
import 'package:sqflite_common/src/open_options.dart';
import 'package:test/test.dart';

import 'src_mixin_test.dart' show MockDatabaseFactory;

class _FakeDatabase implements Database {
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeDatabaseFactory implements DatabaseFactory {
  /// Recorded calls.
  final calls = <String>[];

  /// The options of the last open.
  OpenDatabaseOptions? lastOptions;

  String databasesPath = p.normalize('/databases');

  @override
  Future<bool> databaseExists(String path) async {
    calls.add('exists $path');
    return true;
  }

  @override
  Future<void> deleteDatabase(String path) async {
    calls.add('delete $path');
  }

  @override
  Future<String> getDatabasesPath() async => databasesPath;

  /// Opens as a factory does: `onConfigure` is called with the database.
  @override
  Future<Database> openDatabase(
    String path, {
    OpenDatabaseOptions? options,
  }) async {
    calls.add('open $path');
    lastOptions = options;
    var db = _FakeDatabase();
    await options?.onConfigure?.call(db);
    return db;
  }

  @override
  Future<Uint8List> readDatabaseBytes(String path) async {
    calls.add('read $path');
    return Uint8List(0);
  }

  @override
  Future<void> setDatabasesPath(String path) async {
    databasesPath = path;
  }

  @override
  Future<void> writeDatabaseBytes(String path, Uint8List bytes) async {
    calls.add('write $path');
  }

  @override
  String toString() => 'fake';
}

/// Default options of an implementation, adding arguments to the open call.
class _CustomDefaultOpenDatabaseOptions extends DefaultOpenDatabaseOptions
    implements SqfliteDefaultOpenDatabaseOptionsImpl {
  const _CustomDefaultOpenDatabaseOptions(this.arguments, {super.onConfigure});

  final Map<String, Object?>? arguments;

  @override
  Map<String, Object?>? get extraOpenArguments => arguments;
}

void main() {
  group('database_factory_default_open_options', () {
    test('extraOpenArguments of a subclass', () async {
      var fake = _FakeDatabaseFactory();
      Map<String, Object?>? lastArguments() =>
          (fake.lastOptions as SqfliteOpenDatabaseOptions).extraOpenArguments;

      var factory = fake.withDefaultOpenOptions(
        const _CustomDefaultOpenDatabaseOptions({'a': 1, 'c': 1}),
      );
      expect(factory, isNot(same(fake)));
      await factory.openDatabase('a.db');
      expect(lastArguments(), {'a': 1, 'c': 1});
      await factory.openDatabase('a.db', options: OpenDatabaseOptions());
      expect(lastArguments(), {'a': 1, 'c': 1});

      // The ones of the open win.
      await factory.openDatabase(
        'a.db',
        options: SqfliteOpenDatabaseOptions(
          extraOpenArguments: {'a': 2, 'b': 2},
        ),
      );
      expect(lastArguments(), {'a': 2, 'c': 1, 'b': 2});

      // Applied twice: the last given wins, each onConfigure is called.
      var order = <String>[];
      var twice = fake
          .withDefaultOpenOptions(
            _CustomDefaultOpenDatabaseOptions({
              'a': 1,
              'c': 1,
            }, onConfigure: (db) => order.add('first')),
          )
          .withDefaultOpenOptions(
            _CustomDefaultOpenDatabaseOptions({
              'a': 3,
            }, onConfigure: (db) => order.add('second')),
          );
      await twice.openDatabase('a.db');
      expect(lastArguments(), {'a': 3, 'c': 1});
      expect(order, ['first', 'second']);

      // None: nothing to apply, none in the options of the open.
      expect(
        fake.withDefaultOpenOptions(
          const _CustomDefaultOpenDatabaseOptions(null),
        ),
        same(fake),
      );
      await fake
          .withDefaultOpenOptions(
            DefaultOpenDatabaseOptions(onConfigure: (db) {}),
          )
          .openDatabase('a.db');
      expect(lastArguments(), isNull);
    });

    test('onConfigure first, then the one of the open', () async {
      var factory = _FakeDatabaseFactory();
      var order = <String>[];
      Database? configuredDb;
      var configured = factory.withDefaultOpenOptions(
        DefaultOpenDatabaseOptions(
          onConfigure: (db) async {
            // Still first when it is slow.
            await Future<void>.delayed(const Duration(milliseconds: 10));
            configuredDb = db;
            order.add('default');
          },
        ),
      );
      var db = await configured.openDatabase(
        'test.db',
        options: OpenDatabaseOptions(
          onConfigure: (db) {
            order.add('open');
          },
        ),
      );
      expect(order, ['default', 'open']);
      expect(configuredDb, same(db));
      expect(factory.calls, ['open test.db']);
    });

    test('open without options', () async {
      var factory = _FakeDatabaseFactory();
      var count = 0;
      var configured = factory.withDefaultOpenOptions(
        DefaultOpenDatabaseOptions(onConfigure: (db) => count++),
      );
      await configured.openDatabase('test.db');
      expect(count, 1);
      // The options of a plain open.
      var options = factory.lastOptions!;
      var plainOptions = OpenDatabaseOptions();
      expect(options, isA<SqfliteOpenDatabaseOptions>());
      expect(options.version, isNull);
      expect(options.readOnly, plainOptions.readOnly);
      expect(options.singleInstance, plainOptions.singleInstance);
      expect(
        (options as SqfliteOpenDatabaseOptions).rollbackActiveTransactionOnOpen,
        (plainOptions as SqfliteOpenDatabaseOptions)
            .rollbackActiveTransactionOnOpen,
      );

      await configured.openDatabase('test.db');
      expect(count, 2);
    });

    test('the other options of the open are kept', () async {
      var factory = _FakeDatabaseFactory();
      var configured = factory.withDefaultOpenOptions(
        DefaultOpenDatabaseOptions(onConfigure: (db) {}),
      );
      void onCreate(Database db, int version) {}
      void onUpgrade(Database db, int oldVersion, int newVersion) {}
      void onDowngrade(Database db, int oldVersion, int newVersion) {}
      void onOpen(Database db) {}
      for (var flag in [true, false]) {
        await configured.openDatabase(
          'test.db',
          options: OpenDatabaseOptions(
            version: 3,
            onCreate: onCreate,
            onUpgrade: onUpgrade,
            onDowngrade: onDowngrade,
            onOpen: onOpen,
            readOnly: flag,
            singleInstance: flag,
            rollbackActiveTransactionOnOpen: flag,
          ),
        );
        var options = factory.lastOptions!;
        expect(options, isA<SqfliteOpenDatabaseOptions>());
        expect(options.version, 3);
        expect(options.onCreate, onCreate);
        expect(options.onUpgrade, onUpgrade);
        expect(options.onDowngrade, onDowngrade);
        expect(options.onOpen, onOpen);
        expect(options.readOnly, flag);
        expect(options.singleInstance, flag);
        expect(
          (options as SqfliteOpenDatabaseOptions)
              .rollbackActiveTransactionOnOpen,
          flag,
        );
      }
    });

    test('added up, the first given first', () async {
      var factory = _FakeDatabaseFactory();
      var order = <String>[];
      var configured = factory
          .withDefaultOpenOptions(
            DefaultOpenDatabaseOptions(onConfigure: (db) => order.add('a')),
          )
          .withDefaultOpenOptions(
            DefaultOpenDatabaseOptions(onConfigure: (db) => order.add('b')),
          );
      await configured.openDatabase(
        'test.db',
        options: OpenDatabaseOptions(onConfigure: (db) => order.add('open')),
      );
      expect(order, ['a', 'b', 'open']);
    });

    test('an exception fails the open', () async {
      var factory = _FakeDatabaseFactory();
      var order = <String>[];
      var configured = factory.withDefaultOpenOptions(
        DefaultOpenDatabaseOptions(
          onConfigure: (db) => throw StateError('onConfigure'),
        ),
      );
      await expectLater(
        () => configured.openDatabase(
          'test.db',
          options: OpenDatabaseOptions(onConfigure: (db) => order.add('open')),
        ),
        throwsStateError,
      );
      expect(order, isEmpty);
    });

    test('nothing to apply', () {
      var factory = _FakeDatabaseFactory();
      expect(
        factory.withDefaultOpenOptions(const DefaultOpenDatabaseOptions()),
        same(factory),
      );
    });

    test('other calls', () async {
      var factory = _FakeDatabaseFactory();
      var configured = factory.withDefaultOpenOptions(
        DefaultOpenDatabaseOptions(onConfigure: (db) {}),
      );
      expect(configured, isNot(same(factory)));
      expect(await configured.getDatabasesPath(), factory.databasesPath);
      await configured.setDatabasesPath(p.normalize('/other'));
      expect(factory.databasesPath, p.normalize('/other'));
      expect(await configured.getDatabasesPath(), p.normalize('/other'));
      expect(await configured.databaseExists('test.db'), isTrue);
      await configured.deleteDatabase('test.db');
      await configured.writeDatabaseBytes('test.db', Uint8List(0));
      await configured.readDatabaseBytes('test.db');
      expect(factory.calls, [
        'exists test.db',
        'delete test.db',
        'write test.db',
        'read test.db',
      ]);
      expect(configured.toString(), 'defaultOpenOptions(fake)');
    });

    test('with a sandbox, in any order', () async {
      var root = p.normalize('/sandbox');
      for (var sandboxFirst in [true, false]) {
        var factory = _FakeDatabaseFactory();
        var count = 0;
        var defaultOptions = DefaultOpenDatabaseOptions(
          onConfigure: (db) => count++,
        );
        var configured = sandboxFirst
            ? factory.sandbox(path: root).withDefaultOpenOptions(defaultOptions)
            : factory
                  .withDefaultOpenOptions(defaultOptions)
                  .sandbox(path: root);
        expect(await configured.getDatabasesPath(), root);
        await configured.openDatabase('test.db');
        expect(factory.calls, ['open ${p.join(root, 'test.db')}']);
        expect(count, 1);
      }
    });

    group('over a factory of sqflite', () {
      test('a factory of sqflite too', () async {
        var mock = MockDatabaseFactory();
        var configured = mock.withDefaultOpenOptions(
          DefaultOpenDatabaseOptions(onConfigure: (db) {}),
        );
        expect(configured, isA<SqfliteDatabaseFactory>());
        // Its internal calls are those of the factory.
        try {
          await configured.internalsInvokeMethod<Object?>('test', null);
        } catch (_) {
          // Not implemented by the mock.
        }
        expect(mock.methods, ['test']);

        // Not over another implementation, nor over a sandbox.
        expect(
          _FakeDatabaseFactory().withDefaultOpenOptions(
            DefaultOpenDatabaseOptions(onConfigure: (db) {}),
          ),
          isNot(isA<SqfliteDatabaseFactory>()),
        );
        expect(
          mock
              .sandbox(path: p.normalize('/sandbox'))
              .withDefaultOpenOptions(
                DefaultOpenDatabaseOptions(onConfigure: (db) {}),
              ),
          isNot(isA<SqfliteDatabaseFactory>()),
        );
      });

      test('as the global factory', () async {
        var mock = MockDatabaseFactory();
        var order = <String>[];
        var previous = databaseFactoryOrNull;
        try {
          databaseFactoryOrNull = mock.withDefaultOpenOptions(
            DefaultOpenDatabaseOptions(
              onConfigure: (db) => order.add('default'),
            ),
          );
          expect(databaseFactory, isNot(same(mock)));
          // The global open.
          var db = await openDatabase(
            'global.db',
            onConfigure: (db) => order.add('open'),
          );
          expect(order, ['default', 'open']);
          // A database of the factory, opened and closed by it.
          var mockDb = mock.databases.values.single;
          expect(db, same(mockDb));
          expect(mockDb.methods, ['openDatabase']);
          await db.close();
          expect(mockDb.methods, ['openDatabase', 'closeDatabase']);
        } finally {
          databaseFactoryOrNull = previous;
        }
      });

      test('the global factory warning', () async {
        var mock = MockDatabaseFactory();
        var previous = databaseFactoryOrNull;
        var printed = <String>[];
        try {
          runZoned(
            () {
              databaseFactoryOrNull = mock;
              // The same factory, with or without default open options
              // (the plugin set at startup, then its WAL factory): no warning.
              databaseFactory = mock;
              databaseFactory = mock.withDefaultOpenOptions(
                DefaultOpenDatabaseOptions(onConfigure: (db) {}),
              );
              databaseFactory = mock;
              expect(printed, isEmpty);
              // Another factory: the warning.
              databaseFactory = MockDatabaseFactory();
              expect(printed, hasLength(1));
            },
            zoneSpecification: ZoneSpecification(
              print: (self, parent, zone, line) => printed.add(line),
            ),
          );
        } finally {
          databaseFactoryOrNull = previous;
        }
      });

      test('with the logger, in any order', () async {
        for (var loggerFirst in [true, false]) {
          var mock = MockDatabaseFactory();
          var order = <String>[];
          var events = <SqfliteLoggerEvent>[];
          var defaultOptions = DefaultOpenDatabaseOptions(
            onConfigure: (db) => order.add('default'),
          );
          SqfliteDatabaseFactoryLogger logger(DatabaseFactory factory) =>
              SqfliteDatabaseFactoryLogger(
                factory,
                options: SqfliteLoggerOptions(
                  type: SqfliteDatabaseFactoryLoggerType.all,
                  log: events.add,
                ),
              );
          var configured = loggerFirst
              ? logger(mock).withDefaultOpenOptions(defaultOptions)
              : logger(mock.withDefaultOpenOptions(defaultOptions));
          var db = await configured.openDatabase(
            'logger.db',
            options: OpenDatabaseOptions(
              onConfigure: (db) => order.add('open'),
            ),
          );
          expect(order, [
            'default',
            'open',
          ], reason: 'loggerFirst $loggerFirst');
          expect(
            events.whereType<SqfliteLoggerDatabaseOpenEvent>(),
            hasLength(1),
          );
          await db.close();
        }
      });

      test('added up over the logger', () async {
        var mock = MockDatabaseFactory();
        var order = <String>[];
        var configured = SqfliteDatabaseFactoryLogger(
          mock
              .withDefaultOpenOptions(
                DefaultOpenDatabaseOptions(
                  onConfigure: (db) => order.add('first'),
                ),
              )
              .withDefaultOpenOptions(
                DefaultOpenDatabaseOptions(
                  onConfigure: (db) => order.add('second'),
                ),
              ),
          options: SqfliteLoggerOptions(log: (event) {}),
        );
        var db = await configured.openDatabase('logger_added_up.db');
        expect(order, ['first', 'second']);
        await db.close();
      });
    });
  });
}
