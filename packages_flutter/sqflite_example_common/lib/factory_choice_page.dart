import 'package:material_ui/material_ui.dart';
import 'package:sqflite_common/sqflite.dart';

import 'model/main_item.dart';
import 'src/main_item_widget.dart';

/// A database factory the example app can run on, listed on its first page,
/// see `mainExampleAppWithFactoryChoices`.
class ExampleFactoryChoice {
  /// A database factory the example app can run on.
  ///
  /// [title] names it in the list and in the title of the home page,
  /// [description] is the line below it in the list. [factory] returns the
  /// factory: it is called when the choice is picked, not before, and may
  /// throw when the factory is not supported on the platform.
  const ExampleFactoryChoice({
    required this.title,
    this.description,
    required this.factory,
  });

  /// The name of the factory, in the list and in the title of the home page.
  final String title;

  /// A line describing the factory in the list, null for none.
  final String? description;

  /// Returns the factory, called each time the choice is picked.
  ///
  /// It must be one that can be the global `databaseFactory`: a factory of
  /// sqflite (the plugin, ffi, the web one), with or without default open
  /// options, not a sandbox.
  final DatabaseFactory Function() factory;
}

/// The first page of the example app when it starts with the choice of the
/// database factory: the list of the choices.
///
/// The one tapped becomes the global `databaseFactory`, then the home page
/// built by [homeBuilder] is pushed. An error (a factory not supported on the
/// platform) is shown and the page stays.
class ExampleFactoryChoicePage extends StatelessWidget {
  /// The list of [choices], opening the page of [homeBuilder] on the one
  /// picked.
  const ExampleFactoryChoicePage({
    super.key,
    required this.choices,
    required this.homeBuilder,
  });

  /// The factories to choose from, in the order of the list.
  final List<ExampleFactoryChoice> choices;

  /// Builds the page opened once a factory is picked, given the choice.
  final Widget Function(BuildContext context, ExampleFactoryChoice choice)
  homeBuilder;

  void _select(BuildContext context, ExampleFactoryChoice choice) {
    try {
      // Not the `databaseFactory` setter, which warns about a change.
      databaseFactoryOrNull = choice.factory();
    } catch (e) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('${choice.title}: $e')));
      return;
    }
    Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (context) => homeBuilder(context, choice),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Center(
          child: Text('Sqflite demo: factory', textAlign: TextAlign.center),
        ),
      ),
      body: ListView(
        children: [
          for (var choice in choices)
            MainItemWidget(
              MainItem(choice.title, choice.description ?? ''),
              (_) => _select(context, choice),
            ),
        ],
      ),
    );
  }
}
