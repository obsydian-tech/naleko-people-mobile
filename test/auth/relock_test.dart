import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:people_mobile/auth/auth_controller.dart';
import 'package:people_mobile/auth/cognito_gateway.dart';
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
  late DateTime now;
  late FakeLock lock;
  late MemorySessionStore store;
  late AuthController auth;

  /// Signs in with the password, then opens a screen on top of Home.
  Future<void> start(WidgetTester tester) async {
    now = DateTime.utc(2027, 1, 1, 12);
    lock = FakeLock();
    store = MemorySessionStore();
    auth = AuthController(
      gateway: FakeGateway(
        fakeIdToken(expires: now.add(const Duration(hours: 1))),
      ),
      store: store,
      lock: lock,
      clock: () => now,
    );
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
    await auth.signIn('test@example.com', 'pw');
    await tester.pumpAndSettle();
    tester
        .state<NavigatorState>(find.byType(Navigator))
        .push(
          MaterialPageRoute<void>(
            builder: (_) => const Scaffold(body: Text('open screen')),
          ),
        );
    await tester.pumpAndSettle();
  }

  Future<void> away(WidgetTester tester, Duration time) async {
    for (final s in [
      AppLifecycleState.inactive,
      AppLifecycleState.hidden,
      AppLifecycleState.paused,
    ]) {
      tester.binding.handleAppLifecycleStateChanged(s);
    }
    now = now.add(time);
    for (final s in [
      AppLifecycleState.hidden,
      AppLifecycleState.inactive,
      AppLifecycleState.resumed,
    ]) {
      tester.binding.handleAppLifecycleStateChanged(s);
    }
    await tester.pumpAndSettle();
  }

  testWidgets('under 5 minutes away asks nothing', (tester) async {
    await start(tester);
    await away(tester, const Duration(minutes: 4, seconds: 59));
    expect(find.text('open screen'), findsOneWidget);
    expect(find.byKey(const Key('unlock')), findsNothing);
  });

  testWidgets('5 minutes away covers the app; passing returns to the place', (
    tester,
  ) async {
    await start(tester);
    await away(tester, const Duration(minutes: 5));
    expect(find.byKey(const Key('unlock')), findsOneWidget);
    expect(find.text('open screen'), findsNothing);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('unlock')));
    await tester.pumpAndSettle();
    expect(lock.asked, 1);
    expect(find.text('open screen'), findsOneWidget);
  });

  testWidgets('leaving again while locked does not unlock', (tester) async {
    await start(tester);
    await away(tester, const Duration(minutes: 6));
    await away(tester, const Duration(seconds: 1));
    expect(find.byKey(const Key('unlock')), findsOneWidget);
    expect(find.text('open screen'), findsNothing);
  });

  testWidgets('a clock moved back asks again', (tester) async {
    await start(tester);
    await away(tester, const Duration(hours: -1));
    expect(find.byKey(const Key('unlock')), findsOneWidget);
  });

  for (final button in ['unlock', 'use-password']) {
    testWidgets('$button without a passed check: password screen only', (
      tester,
    ) async {
      await start(tester);
      lock.opens = false;
      await away(tester, const Duration(minutes: 10));
      await tester.tap(find.byKey(Key(button)));
      await tester.pump();
      // Not even for one frame.
      expect(find.text('open screen'), findsNothing);
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('password')), findsOneWidget);
      expect(find.text('open screen'), findsNothing);
      expect(await auth.idToken(), isNull);
      expect(store.saved, isNotNull);
    });
  }

  testWidgets('covered before the app has focus again', (tester) async {
    await start(tester);
    final binding = tester.binding;
    binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    now = now.add(const Duration(minutes: 10));
    binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    await tester.pump();
    expect(find.text('open screen'), findsNothing);
    binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
  });

  testWidgets('a keyboard cannot reach the covered screen', (tester) async {
    await start(tester);
    var pressed = 0;
    tester
        .state<NavigatorState>(find.byType(Navigator))
        .push(
          MaterialPageRoute<void>(
            builder: (_) => Scaffold(
              body: TextButton(
                autofocus: true,
                onPressed: () => pressed++,
                child: const Text('hidden button'),
              ),
            ),
          ),
        );
    await tester.pumpAndSettle();
    lock.opens = false;
    await away(tester, const Duration(minutes: 10));
    for (var i = 0; i < 4; i++) {
      final node = FocusManager.instance.primaryFocus;
      expect(
        node?.context?.findAncestorWidgetOfExactType<Offstage>()?.offstage,
        isNot(true),
      );
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump();
    }
    expect(pressed, 0);
  });

  for (final how in ['password', 'unlock']) {
    test('left while the $how was still finishing: asked again', () async {
      var time = DateTime.utc(2027, 1, 1, 12);
      final gate = Completer<void>();
      final gateway = _SlowGateway(
        fakeIdToken(expires: time.add(const Duration(hours: 1))),
        gate.future,
      );
      final saved = MemorySessionStore();
      final auth = AuthController(
        gateway: gateway,
        store: saved,
        lock: FakeLock(),
        clock: () => time,
      );
      if (how == 'unlock') {
        saved.saved = const SavedSession(username: 'u', refreshToken: 'r1');
      }
      await auth.restore();
      final pending = how == 'unlock'
          ? auth.unlock()
          : auth.signIn('a@b.co', 'pw');
      await Future<void>.delayed(Duration.zero);
      auth.appHidden();
      time = time.add(const Duration(hours: 2));
      auth.appReturned();
      gate.complete();
      await pending;
      expect(auth.status, AuthStatus.signedIn);
      expect(auth.relocked, isTrue);
      expect(saved.saved, isNotNull);
    });
  }
}

class _SlowGateway extends FakeGateway {
  _SlowGateway(super.idToken, this.gate);

  final Future<void> gate;

  @override
  Future<AuthTokens> signIn(String email, String password) async {
    await gate;
    return super.signIn(email, password);
  }

  @override
  Future<AuthTokens> refresh(String username, String refreshToken) async {
    await gate;
    return super.refresh(username, refreshToken);
  }
}
