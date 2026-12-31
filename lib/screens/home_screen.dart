import 'package:material_ui/material_ui.dart';

import '../auth/auth_controller.dart';
import '../auth/auth_words.dart';
import '../auth/signed_in_user.dart';

/// Placeholder home, one per role. Later cards fill them in.
class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key, required this.auth});

  final AuthController auth;

  @override
  Widget build(BuildContext context) {
    final user = auth.user!;
    final isHr = user.role == AppRole.hr;
    return Scaffold(
      appBar: AppBar(
        title: Text(isHr ? 'HR' : 'Home', key: const Key('home-title')),
        actions: [
          TextButton(
            key: const Key('sign-out'),
            onPressed: auth.signOut,
            child: Text(appWords.signOut),
          ),
        ],
      ),
      body: SafeArea(
        child: Center(child: Text(user.email, key: const Key('home-email'))),
      ),
    );
  }
}
