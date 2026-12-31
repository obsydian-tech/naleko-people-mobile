import 'package:material_ui/material_ui.dart';

import '../api/api_client.dart';
import '../auth/auth_controller.dart';
import '../auth/auth_words.dart';
import '../auth/signed_in_user.dart';
import '../config/app_config.dart';
import '../device/camera.dart';
import '../device/push.dart';
import '../onboarding/employee_home.dart';
import '../onboarding/onboarding_api.dart';
import '../ui/shell.dart';
import 'phone_test.dart';

/// The signed-in frame, one per role: the bottom tabs, opening on Home.
/// Later cards fill the tabs.
class HomeScreen extends StatelessWidget {
  const HomeScreen({
    super.key,
    required this.auth,
    required this.config,
    this.api,
    this.camera,
  });

  final AuthController auth;
  final AppConfig config;

  /// Only tests set these.
  final OnboardingApi? api;
  final Camera? camera;

  @override
  Widget build(BuildContext context) {
    final user = auth.user!;
    return AppShell(
      homeTitle: user.role == AppRole.hr ? 'HR' : 'Home',
      email: user.email,
      onSignOut: auth.signOut,
      signOutLabel: appWords.signOut,
      homeContent: user.role == AppRole.employee
          ? EmployeeHome(
              // A new person starts afresh.
              key: ValueKey(user.email),
              auth: auth,
              api:
                  api ??
                  OnboardingApi(
                    client: ApiClient(
                      config: config,
                      tokenProvider: auth.idToken,
                    ),
                  ),
              camera: camera ?? PhoneCamera(),
              paused: user.companyPaused,
            )
          : null,
      meExtras: [PhoneTest(push: ApplePush(), camera: camera ?? PhoneCamera())],
    );
  }
}
