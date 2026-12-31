import 'package:material_ui/material_ui.dart';

import '../auth/auth_controller.dart';

/// For a panel that belongs to the signed-in person: it closes if the session
/// ends, so nothing of theirs stays on the sign-in screen.
mixin SignedOutCloses<T extends StatefulWidget> on State<T> {
  AuthController get auth;

  @override
  void initState() {
    super.initState();
    auth.addListener(_check);
  }

  @override
  void dispose() {
    auth.removeListener(_check);
    super.dispose();
  }

  void _check() {
    if (auth.status == AuthStatus.signedIn || !mounted) return;
    final route = ModalRoute.of(context);
    if (route != null && route.isActive) {
      auth.removeListener(_check);
      Navigator.of(context).removeRoute(route);
    }
  }
}
