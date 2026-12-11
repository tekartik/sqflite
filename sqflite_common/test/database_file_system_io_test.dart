import 'dart:io';
import 'dart:typed_data';
import 'package:path/path.dart';
import 'package:sqflite_common/src/database_file_system_io.dart';
import 'package:test/test.dart';

void main() {
  var fileSystem = DatabaseFileSystemIo();
  group('database_file_sytem_io', () {
    test('read/write', () async {
      var path = join(
        '.dart_tool',
        'sqflite_common',
        'database_file_sytem_io',
        'test.db',
      );
      await fileSystem.deleteDatabase(path);
      try {
        await fileSystem.readDatabaseBytes(path);
      } catch (e) {
        // ignore: avoid_print
        print(e);
      }
      await fileSystem.writeDatabaseBytes(path, Uint8List.fromList([1, 2, 3]));
      expect(await fileSystem.readDatabaseBytes(path), [1, 2, 3]);
    });

    test('delete a directory path', () async {
      var dir = Directory(
        join('.dart_tool', 'sqflite_common', 'database_file_sytem_io', 'dir'),
      );
      var file = File(join(dir.path, 'other.db'));
      await file.parent.create(recursive: true);
      await file.writeAsString('other');
      // A path that is a directory (the databases folder) is not deleted.
      await fileSystem.deleteDatabase(dir.path);
      expect(await file.readAsString(), 'other');
    });
  });
}
