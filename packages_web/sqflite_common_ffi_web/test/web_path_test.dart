import 'package:sqflite_common_ffi_web/sqflite_ffi_web.dart';
import 'package:sqflite_common_ffi_web/src/web_path.dart';
import 'package:test/test.dart';

void main() {
  group('sqfliteFfiWebEncryptedDatabasePath', () {
    test('names the cipher vfs of the storage', () {
      expect(
        sqfliteFfiWebEncryptedDatabasePath('my.db'),
        'file:my.db?vfs=multipleciphers-indexeddb',
      );
      expect(
        sqfliteFfiWebEncryptedDatabasePath(
          '/dir/my.db',
          options: SqfliteFfiWebOptions(opfs: true),
        ),
        'file:/dir/my.db?vfs=multipleciphers-sqflite-opfs',
      );
      expect(
        sqfliteFfiWebEncryptedDatabasePath(
          'my.db',
          options: SqfliteFfiWebOptions(inMemory: true),
        ),
        'file:my.db?vfs=multipleciphers-dart-memory',
      );
    });

    test('selects the file of its name', () {
      for (final name in ['my.db', '/dir/my.db', 'a?b#c%d e.db']) {
        final path = sqfliteFfiWebEncryptedDatabasePath(name);
        expect(sqfliteFfiWebFileName(path), sqfliteFfiWebFixPath(name));
      }
    });

    test('a uri or an in memory path is refused', () {
      for (final name in ['file:my.db', ':memory:', 'file::memory:']) {
        expect(
          () => sqfliteFfiWebEncryptedDatabasePath(name),
          throwsArgumentError,
        );
      }
    });
  });
}
