import 'package:material_ui/material_ui.dart';

import '../auth/auth_controller.dart';
import '../auth/auth_words.dart';

/// The sign-in screen for a kept session (NH-523), laid out as the approved
/// prototype: "Welcome", one unlock button low down and "Use password".
class UnlockScreen extends StatelessWidget {
  const UnlockScreen({super.key, required this.auth});

  final AuthController auth;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final iPhone = theme.platform == TargetPlatform.iOS;
    final icon = iPhone ? Icons.face : Icons.fingerprint;
    return ListenableBuilder(
      listenable: auth,
      builder: (context, _) => Scaffold(
        body: Stack(
          children: [
            SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(22, 0, 22, 26),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Expanded(
                      child: Align(
                        alignment: Alignment.bottomCenter,
                        child: Text(
                          appWords.welcome,
                          style: theme.textTheme.headlineMedium,
                        ),
                      ),
                    ),
                    const Spacer(),
                    FilledButton.icon(
                      key: const Key('unlock'),
                      style: FilledButton.styleFrom(
                        minimumSize: const Size.fromHeight(56),
                      ),
                      onPressed: auth.checking ? null : auth.unlock,
                      icon: Icon(icon),
                      label: Text(
                        iPhone ? appWords.faceId : appWords.fingerprint,
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextButton(
                      key: const Key('use-password'),
                      onPressed: auth.checking ? null : auth.usePassword,
                      child: Text(appWords.usePassword),
                    ),
                  ],
                ),
              ),
            ),
            if (auth.checking) _Checking(icon: icon),
          ],
        ),
      ),
    );
  }
}

/// The panel shown while the phone checks.
class _Checking extends StatelessWidget {
  const _Checking({required this.icon});

  final IconData icon;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return ColoredBox(
      color: Colors.black38,
      child: Align(
        alignment: Alignment.bottomCenter,
        child: Material(
          borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
          color: theme.colorScheme.surface,
          child: SafeArea(
            top: false,
            child: SizedBox(
              width: double.infinity,
              child: Padding(
                padding: const EdgeInsets.all(32),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(icon, size: 64, color: theme.colorScheme.primary),
                    const SizedBox(height: 16),
                    Semantics(
                      liveRegion: true,
                      child: Text(
                        appWords.checking,
                        style: theme.textTheme.titleMedium,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
