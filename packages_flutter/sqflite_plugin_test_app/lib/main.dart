import 'package:material_ui/material_ui.dart';
import 'package:sqflite/sqflite.dart';
import 'package:sqflite_example_common/main.dart';

/// The factories of the sqflite plugin (Android, iOS, macOS) the example app
/// can run on: the first page of the app lists them.
final sqflitePluginFactoryChoices = <ExampleFactoryChoice>[
  ExampleFactoryChoice(
    title: 'sqflite plugin',
    description: 'databaseFactorySqflitePlugin, the default',
    factory: () => databaseFactorySqflitePlugin,
  ),
  ExampleFactoryChoice(
    title: 'sqflite plugin WAL',
    description:
        'databaseFactorySqflitePluginWal: write-ahead logging, managed by '
        'Android, set at each open on iOS and macOS',
    factory: () => databaseFactorySqflitePluginWal,
  ),
];

/// The sqflite example app on the sqflite plugin, starting with the choice
/// of the factory ([sqflitePluginFactoryChoices]).
Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  mainExampleAppWithFactoryChoices(sqflitePluginFactoryChoices);
}
