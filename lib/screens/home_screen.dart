import 'package:material_ui/material_ui.dart';

import '../auth/auth_controller.dart';
import '../auth/auth_words.dart';
import '../auth/signed_in_user.dart';
import '../device/camera.dart';
import '../device/push.dart';
import '../ui/shell.dart';
import 'phone_test.dart';

/// The signed-in frame, one per role: the bottom tabs, opening on Home.
/// Later cards fill the tabs.
class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key, required this.auth});

  final AuthController auth;

  @override
  Widget build(BuildContext context) {
    final user = auth.user!;
    return AppShell(
      homeTitle: user.role == AppRole.hr ? 'HR' : 'Home',
      email: user.email,
      onSignOut: auth.signOut,
      signOutLabel: appWords.signOut,
      meExtras: [PhoneTest(push: ApplePush(), camera: PhoneCamera())],
    );
  }
}
