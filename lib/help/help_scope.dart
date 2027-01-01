import 'package:flutter/widgets.dart';

import 'help_api.dart';
import 'help_store.dart';

/// Holds what the help screens know for one sign-in. It is made when the
/// employee's home appears and goes with it on sign-out, so nothing carries to
/// the next person. It asks whether Help is open once, and again when the app
/// comes to the front (after a "closed" at most once a minute).
class HelpScope extends StatefulWidget {
  const HelpScope({super.key, required this.api, required this.builder});

  final HelpApi api;
  final Widget Function(BuildContext context, HelpStore store) builder;

  @override
  State<HelpScope> createState() => _HelpScopeState();
}

class _HelpScopeState extends State<HelpScope> with WidgetsBindingObserver {
  late final HelpStore _store = HelpStore(api: widget.api);

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _store.checkOpen();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _store.checkOpen();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _store.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: _store,
    builder: (context, _) => widget.builder(context, _store),
  );
}

/// The way from Home into "Ask HR". Null [ask]: Help is not open, so Home
/// shows no "Ask HR" button or tile. Absent altogether (a screen tested on its
/// own): the older "coming soon".
class HelpDoor extends InheritedWidget {
  const HelpDoor({super.key, required this.ask, required super.child});

  final VoidCallback? ask;

  static HelpDoor? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<HelpDoor>();

  @override
  bool updateShouldNotify(HelpDoor old) => (ask == null) != (old.ask == null);
}
