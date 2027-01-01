import 'package:material_ui/material_ui.dart';
import 'package:phone_parts/phone_parts.dart';

import '../auth/auth_controller.dart';
import '../auth/auth_words.dart';
import 'welcome_layout.dart';

/// The sign-in screen for a kept session (NH-523), as in the approved
/// prototype: "Welcome", one unlock button low down and "Use password".
class UnlockScreen extends StatefulWidget {
  const UnlockScreen({super.key, required this.auth});

  final AuthController auth;

  @override
  State<UnlockScreen> createState() => _UnlockScreenState();
}

class _UnlockScreenState extends State<UnlockScreen>
    with WidgetsBindingObserver {
  AuthController get auth => widget.auth;

  /// The alert tap the check was started for, so it starts once per tap.
  Object? _startedFor;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    auth.addListener(_maybeStart);
    _maybeStart();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _maybeStart();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    auth.removeListener(_maybeStart);
    super.dispose();
  }

  /// A tapped alert is waiting: the check starts by itself (NH-529, 5.3).
  void _maybeStart() {
    if (!auth.alertWaits || auth.checking) return;
    // Only once the app is in front: the phone may refuse a prompt before,
    // and a refusal would sign the person out.
    final life = WidgetsBinding.instance.lifecycleState;
    if (life != null && life != AppLifecycleState.resumed) return;
    final mark = auth.waitingAlertId ?? 'tap';
    if (_startedFor == mark) return;
    _startedFor = mark;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && !auth.checking) auth.unlock();
    });
  }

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
          if (auth.checking) CheckingPanel(icon: icon),
        ],
      ),
    );
  }
}

/// The panel shown while the phone checks. It goes when the phone answers.
/// Also over the open app when a tapped alert asks for face or fingerprint.
class CheckingPanel extends StatelessWidget {
  const CheckingPanel({super.key, this.icon});

  final IconData? icon;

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
                Icon(
                  icon ??
                      (context.isCupertinoLook
                          ? AppIcons.scanFace
                          : AppIcons.fingerprint),
                  size: 64,
                  color: context.colors.accentInk,
                ),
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
