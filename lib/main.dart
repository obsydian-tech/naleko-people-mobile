import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:material_ui/material_ui.dart';

import 'auth/auth_controller.dart';
import 'auth/auth_words.dart';
import 'auth/cognito_gateway.dart';
import 'auth/session_store.dart';
import 'config/app_config.dart';
import 'device/lock.dart';
import 'screens/home_screen.dart';
import 'screens/sign_in_screen.dart';
import 'screens/unlock_screen.dart';
import 'ui/theme.dart';

void main() {
  final config = AppConfig.fromEnvironment();
  runApp(
    NalekoPeopleApp(
      config: config,
      auth: config.isComplete
          ? AuthController(
              gateway: SrpCognitoGateway(
                userPoolId: config.cognitoUserPoolId,
                clientId: config.cognitoClientId,
              ),
              store: SecureSessionStore(),
              lock: kIsWeb ? const NoLock() : BiometricLock(),
            )
          : null,
    ),
  );
}

class NalekoPeopleApp extends StatefulWidget {
  const NalekoPeopleApp({
    super.key,
    required this.config,
    this.auth,
    this.platform,
  });

  final AppConfig config;

  /// Null only when the build has no test system addresses.
  final AuthController? auth;

  /// Only tests set this, to see the other phone's look.
  final TargetPlatform? platform;

  static const name = 'Naleko People';

  @override
  State<NalekoPeopleApp> createState() => _NalekoPeopleAppState();
}

class _NalekoPeopleAppState extends State<NalekoPeopleApp>
    with WidgetsBindingObserver {
  final _navigator = GlobalKey<NavigatorState>();
  var _wasSignedIn = false;

  AuthController? get auth => widget.auth;

  @override
  void initState() {
    super.initState();
    // Registered before MaterialApp's own observer, so the back button can be
    // swallowed while locked.
    WidgetsBinding.instance.addObserver(this);
    auth?.addListener(_onAuth);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    auth?.removeListener(_onAuth);
    super.dispose();
  }

  /// However the session ends, no screen opened inside it stays on top.
  void _onAuth() {
    final signedIn = auth!.status == AuthStatus.signedIn;
    if (_wasSignedIn && !signedIn) {
      _navigator.currentState?.popUntil((route) => route.isFirst);
    }
    if (auth!.relocked) FocusManager.instance.primaryFocus?.unfocus();
    _wasSignedIn = signedIn;
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // "inactive" alone (a system sheet, the face prompt) is not leaving.
    if (state == AppLifecycleState.hidden) auth?.appHidden();
    if (state == AppLifecycleState.resumed) auth?.appResumed();
  }

  @override
  Future<bool> didPopRoute() async => auth?.relocked ?? false;

  /// The unlock screen covers every screen, panel and dialog after a long time
  /// away, without closing them.
  Widget _cover(BuildContext context, Widget? child) {
    final auth = this.auth;
    if (auth == null) return child!;
    return ListenableBuilder(
      listenable: auth,
      builder: (context, _) => Stack(
        children: [
          Offstage(
            offstage: auth.relocked,
            child: TickerMode(enabled: !auth.relocked, child: child!),
          ),
          if (auth.relocked) UnlockScreen(auth: auth),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final platform = widget.platform;
    return MaterialApp(
      navigatorKey: _navigator,
      builder: _cover,
      title: NalekoPeopleApp.name,
      debugShowCheckedModeBanner: false,
      theme: buildAppTheme(brightness: Brightness.light, platform: platform),
      darkTheme: buildAppTheme(brightness: Brightness.dark, platform: platform),
      home: auth == null
          ? MissingConfigScreen(missing: widget.config.missing)
          : AuthGate(auth: auth!),
    );
  }
}

/// Chooses between the starting wait, sign-in and the home for the role.
class AuthGate extends StatefulWidget {
  const AuthGate({super.key, required this.auth});

  final AuthController auth;

  @override
  State<AuthGate> createState() => _AuthGateState();
}

class _AuthGateState extends State<AuthGate> {
  @override
  void initState() {
    super.initState();
    widget.auth.restore();
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.auth,
      builder: (context, _) => switch (widget.auth.status) {
        AuthStatus.starting => const Scaffold(
          body: Center(child: CircularProgressIndicator()),
        ),
        AuthStatus.locked => UnlockScreen(auth: widget.auth),
        AuthStatus.signedOut => SignInScreen(auth: widget.auth),
        AuthStatus.signedIn => HomeScreen(auth: widget.auth),
      },
    );
  }
}

class MissingConfigScreen extends StatelessWidget {
  const MissingConfigScreen({super.key, required this.missing});

  final List<String> missing;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Center(
            child: Text(
              '${appWords.missingConfig}\nMissing: ${missing.join(', ')}',
              key: const Key('missing-config'),
              textAlign: TextAlign.center,
            ),
          ),
        ),
      ),
    );
  }
}
