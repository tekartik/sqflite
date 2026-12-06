@TestOn('browser')
library;

import 'dart:async';
import 'dart:js_interop';
import 'dart:typed_data';

import 'package:sqflite_common_ffi_web/src/web/opfs_databases.dart';
import 'package:sqlite3/wasm.dart';
import 'package:test/test.dart';
import 'package:web/web.dart' as web;

void main() {
  late Map<String, InMemoryFileSystem> directories;
  late OpfsDatabasesFileSystem fs;

  setUp(() {
    directories = {};
    fs = OpfsDatabasesFileSystem(
      openDirectory: (directory) async =>
          directories[directory] = InMemoryFileSystem(),
      deleteDirectory: (directory) async => directories.remove(directory),
    );
  });

  void write(String path, List<int> bytes) {
    final file = fs
        .xOpen(
          Sqlite3Filename(path),
          SqlFlag.SQLITE_OPEN_READWRITE | SqlFlag.SQLITE_OPEN_CREATE,
        )
        .file;
    file.xWrite(Uint8List.fromList(bytes), 0);
    file.xClose();
  }

  test('each database and its journal go to their own directory', () async {
    await fs.load('a.db');
    await fs.load('/b.db');

    write('/a.db', [1]);
    write('/a.db-journal', [2]);
    write('/b.db', [3]);

    expect(directories.keys, ['sqflite/a.db', 'sqflite/b.db']);
    final a = directories['sqflite/a.db']!;
    expect(
      a.fileData.keys,
      unorderedEquals(['/database', '/database-journal']),
    );
    expect(directories['sqflite/b.db']!.fileData.keys, ['/database']);
    expect(fs.xAccess('/a.db', 0), 1);

    fs.xDelete('/a.db-journal', 0);
    expect(a.fileData.keys, ['/database']);
  });

  test(
    'a database not loaded, such as a temporary file, stays in memory',
    () async {
      write('/temp', [1]);

      expect(directories, isEmpty);
      expect(fs.xAccess('/temp', 0), 1);
    },
  );

  test(
    'a database nested under the name of another has its own directory',
    () async {
      await fs.load('/team');
      await fs.load('/team/cache.db');
      await fs.load('/100%.db');

      expect(directories.keys, [
        'sqflite/team',
        'sqflite/team%2Fcache.db',
        'sqflite/100%25.db',
      ]);
    },
  );

  test('a file: uri selects the database sqlite opens from it', () async {
    await fs.load('file:a.db?vfs=sqflite-opfs');
    write('/a.db', [1]);

    expect(directories.keys, ['sqflite/a.db']);
    expect(fs.xAccess('/a.db', 0), 1);

    fs.release('file:a.db');
    expect(fs.xAccess('/a.db', 0), 0);
    await fs.load('a.db');
    await fs.delete('file:a.db?vfs=sqflite-opfs');
    expect(directories, isEmpty);
  });

  test('a database loads once', () async {
    var opened = 0;
    fs = OpfsDatabasesFileSystem(
      openDirectory: (directory) async {
        opened++;
        return InMemoryFileSystem();
      },
    );

    await Future.wait([fs.load('/a.db'), fs.load('./a.db')]);
    await fs.load('a.db');

    expect(opened, 1);
  });

  test('a failed load is retried', () async {
    var locked = true;
    fs = OpfsDatabasesFileSystem(
      openDirectory: (directory) async {
        if (locked) throw StateError('locked');
        return InMemoryFileSystem();
      },
    );

    await expectLater(fs.load('/a.db'), throwsStateError);
    locked = false;
    await fs.load('/a.db');
  });

  test('a released database loads again', () async {
    await fs.load('/a.db');
    final first = directories['sqflite/a.db'];

    fs.release('a.db');
    expect(fs.xAccess('/a.db', 0), 0);
    await fs.load('/a.db');

    expect(directories['sqflite/a.db'], isNot(same(first)));
  });

  test('deleting a database removes its directory', () async {
    await fs.load('/a.db');
    await fs.load('/b.db');
    write('/a.db', [1]);

    await fs.delete('a.db');

    expect(directories.keys, ['sqflite/b.db']);
    expect(fs.xAccess('/a.db', 0), 0);
  });

  test('a database is released after its last call, unless open', () async {
    final first = Completer<void>();
    final running = fs.use('/a.db', () => first.future, openPaths: () => []);
    await fs.use('/a.db', () async => write('/a.db', [1]), openPaths: () => []);
    expect(fs.xAccess('/a.db', 0), 1);

    first.complete();
    await running;
    expect(fs.xAccess('/a.db', 0), 0);

    await fs.use(
      '/a.db',
      () async => write('/a.db', [1]),
      openPaths: () => ['/a.db'],
    );
    expect(fs.xAccess('/a.db', 0), 1);
  });

  test('a database open by another name of its file stays loaded', () async {
    // Open as `file:a.db?vfs=...`, checked as `a.db`: releasing the files
    // would break the open connection.
    await fs.use(
      'a.db',
      () async => write('/a.db', [1]),
      openPaths: () => ['file:a.db?vfs=sqflite-opfs'],
    );
    expect(fs.xAccess('/a.db', 0), 1);

    await fs.use(
      'file:a.db',
      () async {},
      openPaths: () => ['/b.db', ':memory:'],
    );
    expect(fs.xAccess('/a.db', 0), 0);
  });

  test('checking and deleting a database use its OPFS directory', () async {
    final opfs = await web.window.navigator.storage.getDirectory().toDart;
    final root = await opfs
        .getDirectoryHandle(
          'sqflite_test',
          web.FileSystemGetDirectoryOptions(create: true),
        )
        .toDart;
    addTearDown(
      () => opfs
          .removeEntry(
            'sqflite_test',
            web.FileSystemRemoveOptions(recursive: true),
          )
          .toDart,
    );
    final database = await root
        .getDirectoryHandle(
          'a.db',
          web.FileSystemGetDirectoryOptions(create: true),
        )
        .toDart;
    await database
        .getFileHandle('database', web.FileSystemGetFileOptions(create: true))
        .toDart;

    final fs = OpfsDatabasesFileSystem(root: 'sqflite_test');
    expect(await fs.exists('a.db'), isTrue);
    expect(await fs.exists('b.db'), isFalse);

    await fs.delete('/a.db');

    await expectLater(
      root.getDirectoryHandle('a.db').toDart,
      throwsA(anything),
    );
    expect(await fs.exists('a.db'), isFalse);
    await expectLater(
      root.getDirectoryHandle('b.db').toDart,
      throwsA(anything),
    );
  });

  test('opfs is not supported outside a dedicated worker', () async {
    // Synchronous access handles do not exist in the page.
    expect(await sqfliteOpfsSupported(), isFalse);
  });

  test('an in-memory database loads nothing', () async {
    await fs.load(':memory:');

    expect(directories, isEmpty);
  });

  test('a database not loaded, such as an attached one, fails to open', () {
    expect(
      () => fs.xOpen(
        Sqlite3Filename('/other.db'),
        SqlFlag.SQLITE_OPEN_MAIN_DB | SqlFlag.SQLITE_OPEN_READWRITE,
      ),
      throwsA(isA<VfsException>()),
    );
  });
}
