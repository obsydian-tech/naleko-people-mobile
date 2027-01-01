import 'package:flutter/widgets.dart';

import '../auth/auth_controller.dart';
import 'help_api.dart';
import 'help_store.dart';

/// Holds what the help screens know for one sign-in. It is made when the
/// employee's home appears and goes with it on sign-out, so nothing carries to
/// the next person. It asks whether Help is open once, and again when the app
/// comes to the front (after a "closed" at most once a minute).
class HelpScope extends StatefulWidget {
  const HelpScope({
    super.key,
    required this.api,
    required this.builder,
    this.auth,
  });

  final HelpApi api;

  /// When given, everything kept is emptied at the moment the sign-in ends or
  /// the person, company or rights change, not when the screen goes a moment
  /// later (NH-554, A-19).
  final AuthController? auth;
  final Widget Function(BuildContext context, HelpStore store) builder;

  @override
  State<HelpScope> createState() => _HelpScopeState();
}

class _HelpScopeState extends State<HelpScope> with WidgetsBindingObserver {
  late final HelpStore _store = HelpStore(api: widget.api);
  String? _identity;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _identity = widget.auth?.user?.identity;
    widget.auth?.addListener(_authChanged);
    _store.checkOpen();
  }

  void _authChanged() {
    final auth = widget.auth!;
    if (auth.status != AuthStatus.signedIn ||
        auth.user?.identity != _identity) {
      _store.forget();
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _store.checkOpen();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    widget.auth?.removeListener(_authChanged);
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
