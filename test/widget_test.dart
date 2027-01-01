import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:people_mobile/auth/auth_controller.dart';
import 'package:people_mobile/auth/auth_words.dart';
import 'package:people_mobile/auth/session_store.dart';
import 'package:people_mobile/device/lock.dart';
import 'package:people_mobile/config/app_config.dart';
import 'package:people_mobile/main.dart';
import 'package:phone_parts/phone_parts.dart';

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
    bool named = true,
  }) async {
    final g = FakeGateway(
      fakeIdToken(
        groups: groups,
        expires: expires,
        firstName: named ? 'Zodwa' : null,
        lastName: named ? 'Ngcobo' : null,
      ),
    );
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
    expect(find.text('Hi Zodwa'), findsOneWidget);
    for (final tab in ['Home', 'Me', 'Help']) {
      expect(find.text(tab), findsOneWidget);
    }
    await tester.tap(find.byKey(const Key('account')));
    await tester.pumpAndSettle();
    expect(find.text('Zodwa Ngcobo'), findsOneWidget);
    await tester.tap(find.byKey(const Key('sign-out')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('sign-in')), findsOneWidget);
    // The panel went with the session: nothing of the person is left.
    expect(find.text('Zodwa Ngcobo'), findsNothing);
  });

  testWidgets('HR gets Home, Search, Batsi and Me', (tester) async {
    await start(tester, groups: ['hr_staff']);
    await tester.enterText(find.byKey(const Key('email')), 'hr@example.com');
    await tester.enterText(find.byKey(const Key('password')), 'pw');
    await tester.tap(find.byKey(const Key('sign-in')));
    await tester.pumpAndSettle();
    for (final tab in ['Home', 'Search', 'Batsi', 'Me']) {
      expect(find.text(tab), findsOneWidget);
    }
    expect(find.text('Help'), findsNothing);
    expect(find.byKey(const Key('account')), findsNothing);
    for (final tab in ['Home', 'Search', 'Batsi', 'Me']) {
      await tester.tap(find.text(tab).last);
      await tester.pumpAndSettle();
      // HR Home is the document check (NH-526); this build has no second
      // address, so it says so.
      // Me has no "coming soon": who they are, the look and Sign out. No
      // company name can be read here, so the email stays under the name.
      final words = switch (tab) {
        'Home' => 'This build cannot open documents yet.',
        'Me' => 'test@example.com',
        _ => 'This is coming soon.',
      };
      expect(find.text(words), findsOneWidget, reason: tab);
    }
    expect(find.text('This is coming soon.'), findsNothing);
    // Me is where HR signs out.
    await tester.ensureVisible(find.byKey(const Key('sign-out')));
    await tester.tap(find.byKey(const Key('sign-out')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('sign-in')), findsOneWidget);
  });

  testWidgets('HR Me shows "HR · company" under the name', (tester) async {
    final g = FakeGateway(
      fakeIdToken(
        groups: ['hr_staff'],
        expires: expires,
        firstName: 'Nandi',
        lastName: 'Buthelezi',
      ),
    );
    final auth = AuthController(
      gateway: g,
      store: MemorySessionStore(),
      lock: const NoLock(),
    );
    await tester.pumpWidget(
      NalekoPeopleApp(
        config: _config,
        auth: auth,
        httpClient: MockClient(
          (request) async => request.url.path == '/v1/company'
              ? http.Response('{"name":"Kestrel Freight"}', 200)
              : http.Response('{}', 404),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await auth.signIn('hr@example.com', 'pw');
    await tester.pumpAndSettle();
    await tester.tap(find.text('Me').last);
    await tester.pumpAndSettle();
    expect(find.text('HR · Kestrel Freight'), findsOneWidget);
    expect(find.text('test@example.com'), findsNothing);
  });

  testWidgets('Account shows the company under the name', (tester) async {
    final g = FakeGateway(
      fakeIdToken(
        groups: ['employee'],
        expires: expires,
        firstName: 'Zodwa',
        lastName: 'Ngcobo',
      ),
    );
    final auth = AuthController(
      gateway: g,
      store: MemorySessionStore(),
      lock: const NoLock(),
    );
    await tester.pumpWidget(
      NalekoPeopleApp(
        config: _config,
        auth: auth,
        camera: FakePhotos(),
        onboardingApi:
            (FakeServer()
                  ..consented = true
                  ..idState = 'ACCEPTED')
                .api,
        httpClient: MockClient(
          (request) async => request.url.path == '/v1/company'
              ? http.Response('{"name":"Kestrel Freight"}', 200)
              : http.Response('{}', 404),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await auth.signIn('test@example.com', 'pw');
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('account')));
    await tester.pumpAndSettle();
    expect(find.text('Kestrel Freight'), findsOneWidget);
    expect(find.text('test@example.com'), findsNothing);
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

  Future<void> signIn(WidgetTester tester) async {
    await tester.enterText(find.byKey(const Key('email')), 'test@example.com');
    await tester.enterText(find.byKey(const Key('password')), 'pw');
    await tester.tap(find.byKey(const Key('sign-in')));
    await tester.pumpAndSettle();
  }

  testWidgets('a sign-in with no name still has a title and a badge', (
    tester,
  ) async {
    await start(tester, named: false);
    await signIn(tester);
    expect(find.text('Home'), findsNWidgets(2));
    expect(find.text('T'), findsOneWidget);
  });

  testWidgets('the opening shows no name and plays once before sign-in', (
    tester,
  ) async {
    final auth = AuthController(
      gateway: FakeGateway(fakeIdToken(expires: expires)),
      store: MemorySessionStore(),
      lock: const NoLock(),
    );
    await tester.pumpWidget(NalekoPeopleApp(config: _config, auth: auth));
    await tester.pump(const Duration(seconds: 1));
    expect(find.byType(SplashScreen), findsOneWidget);
    expect(find.byType(Text), findsNothing);
    await tester.pumpAndSettle();
    expect(find.text('Welcome'), findsOneWidget);
    expect(find.text('Naleko People'), findsNothing);
  });

  testWidgets('the fields are read out by name, empty and filled', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    await start(tester);
    expect(find.bySemanticsLabel('Email'), findsOneWidget);
    await tester.enterText(find.byKey(const Key('email')), 'a@b.co');
    await tester.pumpAndSettle();
    expect(find.bySemanticsLabel('Email'), findsOneWidget);
    expect(find.bySemanticsLabel('Password'), findsOneWidget);
    expect(find.bySemanticsLabel('Sign in'), findsOneWidget);
    handle.dispose();
  });

  testWidgets('sign-in fits a small phone with large text and a keyboard', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 568);
    tester.view.devicePixelRatio = 1;
    tester.view.viewInsets = const FakeViewPadding(bottom: 260);
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await start(tester);
    expect(tester.takeException(), isNull);
    await tester.ensureVisible(find.text('Forgot password?'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Forgot password?'));
    await tester.pumpAndSettle();
    // The reset panel opens (NH-538); it must fit too.
    expect(find.text('Reset password'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Dark in the account panel darkens the app', (tester) async {
    await start(tester);
    await signIn(tester);
    await tester.tap(find.byKey(const Key('account')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Dark'));
    await tester.pumpAndSettle();
    expect(
      Theme.of(tester.element(find.text('Dark'))).brightness,
      Brightness.dark,
    );
  });
}
