import 'package:material_ui/material_ui.dart';

import '../auth/auth_controller.dart';
import '../auth/auth_words.dart';
import '../ui/icons.dart';
import '../ui/parts.dart';
import '../ui/theme.dart';
import 'welcome_layout.dart';

/// The sign-in screen for a kept session (NH-523), as in the approved
/// prototype: "Welcome", one unlock button low down and "Use password".
class UnlockScreen extends StatelessWidget {
  const UnlockScreen({super.key, required this.auth});

  final AuthController auth;

  @override
  Widget build(BuildContext context) {
    final iPhone = context.isCupertinoLook;
    final icon = iPhone ? AppIcons.scanFace : AppIcons.fingerprint;
    return ListenableBuilder(
      listenable: auth,
      builder: (context, _) => Stack(
        children: [
          WelcomeLayout(
            actions: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: 12,
              children: [
                BigButton(
                  key: const Key('unlock'),
                  label: iPhone ? appWords.faceId : appWords.fingerprint,
                  icon: icon,
                  onPressed: auth.checking ? null : auth.unlock,
                ),
                QuietLink(
                  key: const Key('use-password'),
                  label: appWords.usePassword,
                  onTap: auth.checking ? null : auth.usePassword,
                ),
              ],
            ),
          ),
          if (auth.checking) _Checking(icon: icon),
        ],
      ),
    );
  }
}

/// The panel shown while the phone checks. It goes when the phone answers.
class _Checking extends StatelessWidget {
  const _Checking({required this.icon});

  final IconData icon;

  @override
  Widget build(BuildContext context) => ColoredBox(
    color: const Color(0x61000000),
    child: Align(
      alignment: Alignment.bottomCenter,
      child: Material(
        borderRadius: BorderRadius.vertical(
          top: Radius.circular(context.isCupertinoLook ? 34 : 28),
        ),
        color: context.colors.background,
        child: SafeArea(
          top: false,
          child: Container(
            width: double.infinity,
            padding: const EdgeInsets.all(40),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              spacing: 18,
              children: [
                Icon(icon, size: 64, color: context.colors.accentInk),
                Semantics(
                  liveRegion: true,
                  child: Text(
                    appWords.checking,
                    style: AppText.strong(context),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    ),
  );
}
