import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:material_ui/material_ui.dart';

import 'auth/auth_controller.dart';
import 'auth/auth_words.dart';
import 'auth/cognito_gateway.dart';
import 'auth/session_store.dart';
import 'config/app_config.dart';
import 'device/camera.dart';
import 'onboarding/onboarding_api.dart';
import 'device/lock.dart';
import 'screens/home_screen.dart';
import 'screens/sign_in_screen.dart';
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

class NalekoPeopleApp extends StatelessWidget {
  const NalekoPeopleApp({
    super.key,
    required this.config,
    this.auth,
    this.platform,
    this.onboardingApi,
    this.camera,
  });

  final AppConfig config;

  /// Null only when the build has no test system addresses.
  final AuthController? auth;

  /// Only tests set this, to see the other phone's look.
  final TargetPlatform? platform;

  /// Only tests set these: the server and the phone's camera.
  final OnboardingApi? onboardingApi;
  final Camera? camera;

  static const name = 'Naleko People';

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: name,
      debugShowCheckedModeBanner: false,
      theme: buildAppTheme(brightness: Brightness.light, platform: platform),
      darkTheme: buildAppTheme(brightness: Brightness.dark, platform: platform),
      home: auth == null
          ? MissingConfigScreen(missing: config.missing)
          : AuthGate(
              auth: auth!,
              config: config,
              api: onboardingApi,
              camera: camera,
            ),
    );
  }
}

/// Chooses between the starting wait, sign-in and the home for the role.
class AuthGate extends StatefulWidget {
  const AuthGate({
    super.key,
    required this.auth,
    required this.config,
    this.api,
    this.camera,
  });

  final AuthController auth;
  final AppConfig config;
  final OnboardingApi? api;
  final Camera? camera;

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
        AuthStatus.signedOut => SignInScreen(auth: widget.auth),
        AuthStatus.signedIn => HomeScreen(
          auth: widget.auth,
          config: widget.config,
          api: widget.api,
          camera: widget.camera,
        ),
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
