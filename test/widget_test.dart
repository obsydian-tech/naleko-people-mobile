import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:people_mobile/auth/auth_controller.dart';
import 'package:people_mobile/auth/auth_words.dart';
import 'package:people_mobile/auth/session_store.dart';
import 'package:people_mobile/device/lock.dart';
import 'package:people_mobile/config/app_config.dart';
import 'package:people_mobile/main.dart';

import 'auth/fakes.dart';
import 'onboarding/fake_server.dart';

const _config = AppConfig(
  apiBaseUrl: 'https://api.test',
  cognitoRegion: 'eu-west-1',
  cognitoUserPoolId: 'eu-west-1_x',
  cognitoClientId: 'c',
);

void main() {
  final expires = DateTime.now().add(const Duration(hours: 1));

  Future<(AuthController, FakeGateway)> start(
    WidgetTester tester, {
    List<String> groups = const ['employee'],
  }) async {
    final g = FakeGateway(fakeIdToken(groups: groups, expires: expires));
    final auth = AuthController(
      gateway: g,
      store: MemorySessionStore(),
      lock: const NoLock(),
    );
    await tester.pumpWidget(
      NalekoPeopleApp(
        config: _config,
        auth: auth,
        // Nothing due, and nothing leaves the test.
        onboardingApi:
            (FakeServer()
                  ..consented = true
                  ..idState = 'ACCEPTED')
                .api,
        camera: FakePhotos(),
      ),
    );
    await tester.pumpAndSettle();
    return (auth, g);
  }

  testWidgets('a build with no addresses says which are missing', (
    tester,
  ) async {
    await tester.pumpWidget(
      const NalekoPeopleApp(
        config: AppConfig(
          apiBaseUrl: '',
          cognitoRegion: '',
          cognitoUserPoolId: '',
          cognitoClientId: '',
        ),
      ),
    );
    expect(find.textContaining('API_BASE_URL'), findsOneWidget);
  });

  testWidgets('starts on sign-in; the password field hides what is typed', (
    tester,
  ) async {
    await start(tester);
    expect(find.byKey(const Key('sign-in')), findsOneWidget);
    final field = tester.widget<TextField>(find.byKey(const Key('password')));
    expect(field.obscureText, isTrue);
  });

  testWidgets('an employee signs in, sees the employee home, and signs out', (
    tester,
  ) async {
    await start(tester);
    await tester.enterText(find.byKey(const Key('email')), 'test@example.com');
    await tester.enterText(find.byKey(const Key('password')), 'pw');
    await tester.tap(find.byKey(const Key('sign-in')));
    await tester.pumpAndSettle();
    expect(find.text('Accepted'), findsOneWidget);
    await tester.tap(find.text('Me').last);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('sign-out')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('sign-in')), findsOneWidget);
  });

  testWidgets('HR sees the HR home', (tester) async {
    await start(tester, groups: ['hr_staff']);
    await tester.enterText(find.byKey(const Key('email')), 'hr@example.com');
    await tester.enterText(find.byKey(const Key('password')), 'pw');
    await tester.tap(find.byKey(const Key('sign-in')));
    await tester.pumpAndSettle();
    expect(find.text('HR'), findsWidgets);
  });

  testWidgets('a wrong password shows the web words', (tester) async {
    final (_, g) = await start(tester);
    g.signInFails = SignInProblem.wrong;
    await tester.enterText(find.byKey(const Key('email')), 'test@example.com');
    await tester.enterText(find.byKey(const Key('password')), 'bad');
    await tester.tap(find.byKey(const Key('sign-in')));
    await tester.pumpAndSettle();
    expect(find.text('Email or password is incorrect.'), findsOneWidget);
  });

  testWidgets('an empty email says what to do', (tester) async {
    await start(tester);
    await tester.tap(find.byKey(const Key('sign-in')));
    await tester.pumpAndSettle();
    expect(find.text('Enter a valid email.'), findsOneWidget);
  });
}
