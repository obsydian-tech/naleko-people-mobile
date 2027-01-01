import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:people_mobile/auth/auth_controller.dart';
import 'package:people_mobile/auth/session_store.dart';
import 'package:people_mobile/config/app_config.dart';
import 'package:people_mobile/device/lock.dart';
import 'package:people_mobile/main.dart';

import '../auth/fakes.dart';
import '../onboarding/fake_server.dart';
import 'fake_help_server.dart';

/// The whole app, signed in as an employee, with the help desk and the
/// new-starter routes both answered in memory.
class Harness {
  Harness() {
    help = FakeHelpServer();
    links = FakeLinks();
    onboarding = FakeServer()
      ..bankOwed = false
      ..idState = 'ACCEPTED';
  }

  late final FakeHelpServer help;
  late final FakeLinks links;
  late final FakeServer onboarding;
  late AuthController auth;

  Future<void> start(
    WidgetTester tester, {
    Size size = const Size(1170, 2532),
    double ratio = 3,
    bool signIn = true,
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = ratio;
    addTearDown(tester.view.reset);
    tester.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
    final expires = DateTime.now().add(const Duration(hours: 1));
    auth = AuthController(
      gateway: FakeGateway(fakeIdToken(expires: expires)),
      store: MemorySessionStore(),
      lock: const NoLock(),
    );
    await tester.pumpWidget(
      NalekoPeopleApp(
        config: const AppConfig(
          apiBaseUrl: 'https://api.test',
          cognitoRegion: 'r',
          cognitoUserPoolId: 'p',
          cognitoClientId: 'c',
        ),
        auth: auth,
        onboardingApi: onboarding.api,
        helpApi: help.api,
        links: links,
      ),
    );
    await tester.pumpAndSettle();
    if (signIn) {
      await auth.signIn('test@example.com', 'pw');
      await tester.pumpAndSettle();
    }
  }

  Future<void> openHelp(WidgetTester tester) async {
    await tester.tap(find.text('Help').last);
    await tester.pumpAndSettle();
  }
}

Future<void> tapText(WidgetTester tester, String text) async {
  final f = find.text(text).last;
  await tester.ensureVisible(f);
  await tester.tap(f);
  await tester.pumpAndSettle();
}

/// Types into the nth text box on screen.
Future<void> typeIn(WidgetTester tester, String words, {int box = 0}) async {
  await tester.enterText(find.byType(TextField).at(box), words);
  await tester.pump();
}

/// The round back button on the top bar.
Future<void> goBack(WidgetTester tester) async {
  await tester.tap(find.bySemanticsLabel('Back').last);
  await tester.pumpAndSettle();
}

/// The app leaves the front and comes back, as the phone tells it.
void comeBack(WidgetTester tester) {
  for (final s in [
    AppLifecycleState.inactive,
    AppLifecycleState.hidden,
    AppLifecycleState.paused,
    AppLifecycleState.hidden,
    AppLifecycleState.inactive,
    AppLifecycleState.resumed,
  ]) {
    tester.binding.handleAppLifecycleStateChanged(s);
  }
}

/// The question before Send (NH-565): answers "No, send it to HR".
Future<void> answerNo(WidgetTester tester) async {
  final f = find.text('No, send it to HR').last;
  await tester.ensureVisible(f);
  await tester.tap(f);
  await tester.pumpAndSettle();
}

/// Answers No, then taps "Send to HR". Every older test that sends goes
/// through this one helper.
Future<void> sendToHr(WidgetTester tester) async {
  await answerNo(tester);
  await tapText(tester, 'Send to HR');
}
