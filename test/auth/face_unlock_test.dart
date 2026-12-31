import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:people_mobile/auth/auth_controller.dart';
import 'package:people_mobile/auth/session_store.dart';
import 'package:people_mobile/config/app_config.dart';
import 'package:people_mobile/main.dart';

import '../onboarding/fake_server.dart';
import 'fakes.dart';

const _config = AppConfig(
  apiBaseUrl: 'https://api.test',
  cognitoRegion: 'eu-west-1',
  cognitoUserPoolId: 'eu-west-1_x',
  cognitoClientId: 'c',
);

void main() {
  late FakeGateway gateway;
  late MemorySessionStore store;
  late FakeLock lock;

  setUp(() {
    gateway = FakeGateway(
      fakeIdToken(expires: DateTime.now().add(const Duration(hours: 1))),
    );
    store = MemorySessionStore();
    lock = FakeLock();
  });

  void keepSession() => store.saved = const SavedSession(
    username: 'test@example.com',
    refreshToken: 'r1',
  );

  late AuthController auth;

  Future<void> open(WidgetTester tester) async {
    auth = AuthController(gateway: gateway, store: store, lock: lock);
    await tester.pumpWidget(
      NalekoPeopleApp(
        config: _config,
        auth: auth,
        onboardingApi:
            (FakeServer()
                  ..consented = true
                  ..idState = 'ACCEPTED')
                .api,
        camera: FakePhotos(),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> tapUnlock(WidgetTester tester) async {
    await tester.tap(find.byKey(const Key('unlock')));
    await tester.pumpAndSettle();
  }

  testWidgets('face or fingerprint opens a kept session', (tester) async {
    keepSession();
    await open(tester);
    expect(find.text('Welcome'), findsOneWidget);
    expect(lock.asked, 0);
    expect(gateway.refreshes, 0);
    await tapUnlock(tester);
    expect(lock.asked, 1);
    expect(find.text('Accepted'), findsOneWidget);
    expect(auth.checking, isFalse);
  });

  testWidgets('each phone names its own unlock', (tester) async {
    keepSession();
    for (final (platform, label) in [
      (TargetPlatform.iOS, 'Face ID'),
      (TargetPlatform.android, 'Fingerprint'),
    ]) {
      final auth = AuthController(gateway: gateway, store: store, lock: lock);
      await tester.pumpWidget(
        NalekoPeopleApp(
          key: ValueKey(platform),
          config: _config,
          auth: auth,
          platform: platform,
          onboardingApi:
              (FakeServer()
                    ..consented = true
                    ..idState = 'ACCEPTED')
                  .api,
          camera: FakePhotos(),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text(label), findsOneWidget);
    }
  });

  testWidgets('a panel says it is checking', (tester) async {
    keepSession();
    final answer = Completer<bool>();
    lock.answer = answer.future;
    await open(tester);
    await tester.tap(find.byKey(const Key('unlock')));
    await tester.pump();
    expect(find.text("Checking it's you"), findsOneWidget);
    answer.complete(true);
    await tester.pumpAndSettle();
    expect(find.text("Checking it's you"), findsNothing);
  });

  testWidgets('if it fails the password screen shows and nothing is renewed', (
    tester,
  ) async {
    keepSession();
    lock.opens = false;
    await open(tester);
    await tapUnlock(tester);
    expect(find.byKey(const Key('password')), findsOneWidget);
    expect(auth.checking, isFalse);
    expect(find.byKey(const Key('problem')), findsNothing);
    expect(gateway.refreshes, 0);
    expect(store.saved, isNotNull);
  });

  testWidgets('"Use password" shows the password screen', (tester) async {
    keepSession();
    await open(tester);
    await tester.tap(find.text('Use password'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('password')), findsOneWidget);
    expect(lock.asked, 0);
    expect(gateway.refreshes, 0);
    expect(store.saved, isNotNull);
  });

  testWidgets('the password works after a failed check', (tester) async {
    keepSession();
    lock.opens = false;
    await open(tester);
    await tapUnlock(tester);
    await tester.enterText(find.byKey(const Key('email')), 'test@example.com');
    await tester.enterText(find.byKey(const Key('password')), 'pw');
    await tester.tap(find.byKey(const Key('sign-in')));
    await tester.pumpAndSettle();
    expect(find.text('Accepted'), findsOneWidget);
  });

  testWidgets('with nothing kept, face or fingerprint is not asked for', (
    tester,
  ) async {
    await open(tester);
    expect(lock.asked, 0);
    expect(find.byKey(const Key('password')), findsOneWidget);
  });
}
