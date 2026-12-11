@TestOn('vm')
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:sqflite_example_common/main.dart';

void main() {
  sqfliteFfiInit();

  group('factory choices', () {
    DatabaseFactory? previous;
    setUp(() {
      previous = databaseFactoryOrNull;
      databaseFactoryOrNull = null;
    });
    tearDown(() {
      databaseFactoryOrNull = previous;
    });

    final choices = [
      ExampleFactoryChoice(
        title: 'ffi',
        description: 'The default',
        factory: () => databaseFactoryFfi,
      ),
      ExampleFactoryChoice(
        title: 'ffi WAL',
        factory: () => databaseFactoryFfiWal,
      ),
      ExampleFactoryChoice(
        title: 'unsupported',
        factory: () => throw UnsupportedError('not on this platform'),
      ),
    ];

    testWidgets('the one picked is the global factory', (tester) async {
      await tester.pumpWidget(SqfliteExampleApp(factoryChoices: choices));
      // The choices, nothing set yet.
      expect(find.text('Sqflite demo: factory'), findsOneWidget);
      expect(find.text('ffi'), findsOneWidget);
      expect(find.text('The default'), findsOneWidget);
      expect(find.text('ffi WAL'), findsOneWidget);
      expect(databaseFactoryOrNull, isNull);

      // The second one: the home page of the example, on it.
      await tester.tap(find.text('ffi WAL'));
      await tester.pumpAndSettle();
      expect(databaseFactory, same(databaseFactoryFfiWal));
      expect(find.text('Sqflite demo: ffi WAL'), findsOneWidget);
      expect(find.text('Raw tests'), findsOneWidget);

      // Back: another one.
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(find.text('Sqflite demo: factory'), findsOneWidget);
      await tester.tap(find.text('ffi'));
      await tester.pumpAndSettle();
      expect(databaseFactory, same(databaseFactoryFfi));
      expect(find.text('Sqflite demo: ffi'), findsOneWidget);
    });

    testWidgets('a factory not supported stays on the list', (tester) async {
      await tester.pumpWidget(SqfliteExampleApp(factoryChoices: choices));
      await tester.tap(find.text('unsupported'));
      await tester.pumpAndSettle();
      expect(databaseFactoryOrNull, isNull);
      expect(find.text('Sqflite demo: factory'), findsOneWidget);
      expect(find.textContaining('not on this platform'), findsOneWidget);
    });

    testWidgets('without choices, the home page', (tester) async {
      await tester.pumpWidget(const SqfliteExampleApp());
      // The home page starts a timer (its auto start route).
      await tester.pumpAndSettle();
      expect(find.text('Sqflite demo'), findsOneWidget);
      expect(find.text('Raw tests'), findsOneWidget);
    });
  });
}
