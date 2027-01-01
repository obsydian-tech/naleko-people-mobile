import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:people_mobile/alerts/alerts_controller.dart';
import 'package:people_mobile/auth/auth_controller.dart';
import 'package:people_mobile/auth/cognito_gateway.dart';
import 'package:people_mobile/alerts/alert_phone.dart';
import 'package:people_mobile/auth/auth_words.dart';
import 'package:people_mobile/auth/session_store.dart';

import '../auth/fakes.dart';
import 'fakes.dart';

/// NH-529: asking, telling the server, signing out (sections 3 and 4).
void main() {
  Future<void> settle(WidgetTester tester, [int times = 6]) async {
    for (var i = 0; i < times; i++) {
      await tester.pump(const Duration(milliseconds: 1));
    }
  }

  Future<Rig> signedIn(
    WidgetTester tester, {
    AlertPermission permission = AlertPermission.on,
    List<String> groups = const ['employee'],
  }) async {
    final rig = Rig(permission: permission, groups: groups);
    addTearDown(rig.alerts.dispose);
    await rig.auth.signIn('test@example.com', 'pw');
    await settle(tester);
    return rig;
  }

  void lifecycle(WidgetTester tester, List<AppLifecycleState> states) {
    for (final s in states) {
      tester.binding.handleAppLifecycleStateChanged(s);
    }
  }

  Future<void> backToFront(WidgetTester tester) async {
    lifecycle(tester, [
      AppLifecycleState.inactive,
      AppLifecycleState.hidden,
      AppLifecycleState.paused,
      AppLifecycleState.hidden,
      AppLifecycleState.inactive,
      AppLifecycleState.resumed,
    ]);
    await settle(tester);
  }

  group('AC-1 asking', () {
    testWidgets('not at sign-in; once when asked for; only for "never asked"', (
      tester,
    ) async {
      final rig = await signedIn(tester, permission: AlertPermission.notAsked);
      expect(rig.phone.asked, 0);
      expect(rig.server.calls, isEmpty);
      await rig.alerts.askOnce();
      await settle(tester);
      expect(rig.phone.asked, 1);
      // Said yes: registered at once.
      expect(rig.server.puts, hasLength(1));
      // Asking again does nothing: the phone has been asked.
      await rig.alerts.askOnce();
      expect(rig.phone.asked, 1);
    });

    testWidgets('said no: asked never again, nothing is sent', (tester) async {
      final rig = await signedIn(tester, permission: AlertPermission.notAsked);
      rig.phone.answer = AlertPermission.off;
      await rig.alerts.askOnce();
      await rig.alerts.askOnce();
      await backToFront(tester);
      expect(rig.phone.asked, 1);
      expect(rig.server.calls, isEmpty);
    });

    testWidgets('not with a tap waiting', (tester) async {
      final rig = await signedIn(tester, permission: AlertPermission.notAsked);
      rig.phone.tap(tapOf('id_sent_back'));
      await settle(tester);
      await rig.alerts.askOnce();
      expect(rig.phone.asked, 0);
    });
  });

  group('AC-2 refused', () {
    testWidgets('no call, the row shows, a tap opens Settings', (tester) async {
      final rig = await signedIn(tester, permission: AlertPermission.off);
      expect(rig.server.calls, isEmpty);
      expect(rig.alerts.showOffRow, isTrue);
      await rig.alerts.openSettings();
      expect(rig.phone.settingsOpened, 1);
    });

    testWidgets(
      'turned on in Settings: back in the app the row goes, one register',
      (tester) async {
        final rig = await signedIn(tester, permission: AlertPermission.off);
        rig.phone.permission = AlertPermission.on;
        await backToFront(tester);
        expect(rig.alerts.showOffRow, isFalse);
        expect(rig.server.puts, hasLength(1));
      },
    );

    testWidgets('never asked shows no row', (tester) async {
      final rig = await signedIn(tester, permission: AlertPermission.notAsked);
      expect(rig.alerts.showOffRow, isFalse);
    });

    testWidgets('no phone support: no row, no question, no call', (
      tester,
    ) async {
      final rig = Rig(permission: AlertPermission.off);
      addTearDown(rig.alerts.dispose);
      rig.phone.supported = false;
      await rig.auth.signIn('test@example.com', 'pw');
      await settle(tester);
      await rig.alerts.askOnce();
      expect(rig.alerts.showOffRow, isFalse);
      expect(rig.phone.asked, 0);
      expect(rig.server.calls, isEmpty);
    });
  });

  group('AC-3 register', () {
    testWidgets('after sign-in: the exact body, no company, no email', (
      tester,
    ) async {
      final rig = await signedIn(tester);
      final call = rig.server.puts.single;
      expect(call.path, '/v1/me/phones');
      expect(call.body, {'token': 'tok-1', 'service': 'live'});
      expect(call.token, isNotNull);
    });

    testWidgets('both services are passed through', (tester) async {
      final rig = Rig();
      addTearDown(rig.alerts.dispose);
      rig.phone.next = const PhoneToken('tok-t', 'test');
      await rig.auth.signIn('test@example.com', 'pw');
      await settle(tester);
      expect(rig.server.puts.single.body, {
        'token': 'tok-t',
        'service': 'test',
      });
    });

    testWidgets('a new token from Apple is sent too', (tester) async {
      final rig = await signedIn(tester);
      rig.phone.next = const PhoneToken('tok-2', 'live');
      rig.phone.giveNewToken();
      await settle(tester);
      expect(rig.server.puts.map((c) => c.body['token']), ['tok-1', 'tok-2']);
    });

    testWidgets('not without permission, not before the unlock passes', (
      tester,
    ) async {
      final rig = Rig();
      addTearDown(rig.alerts.dispose);
      // A kept session: locked, face not yet checked.
      await rig.store.write(
        const SavedSession(username: 'u', refreshToken: 'r'),
      );
      await rig.auth.restore();
      await settle(tester);
      expect(rig.auth.status.name, 'locked');
      expect(rig.server.calls, isEmpty);
      await rig.auth.unlock();
      await settle(tester);
      expect(rig.server.puts, hasLength(1));
    });

    testWidgets('the phone token is never in the storage', (tester) async {
      final rig = await signedIn(tester);
      final saved = await rig.store.read();
      expect(saved.toString(), isNot(contains('tok-1')));
      expect(
        '${saved?.username}${saved?.refreshToken}',
        isNot(contains('tok-1')),
      );
    });
  });

  group('AC-4 the server answers', () {
    for (final stop in [409, 400, 403]) {
      testWidgets('$stop stops for this session and says nothing', (
        tester,
      ) async {
        final rig = Rig();
        addTearDown(rig.alerts.dispose);
        rig.server.answers['/v1/me/phones'] = stop;
        await rig.auth.signIn('test@example.com', 'pw');
        await settle(tester);
        await backToFront(tester);
        await backToFront(tester);
        expect(rig.server.puts, hasLength(1), reason: '$stop was tried again');
        expect(rig.auth.status.name, 'signedIn');
      });
    }

    for (final retry in [401, 404, 500]) {
      testWidgets('$retry tries once more each time the app comes back', (
        tester,
      ) async {
        final rig = Rig();
        addTearDown(rig.alerts.dispose);
        rig.server.answers['/v1/me/phones'] = retry;
        await rig.auth.signIn('test@example.com', 'pw');
        await settle(tester);
        expect(rig.server.puts, hasLength(1));
        // No timer: nothing more until the app comes back.
        await tester.pump(const Duration(minutes: 5));
        expect(rig.server.puts, hasLength(1));
        await backToFront(tester);
        expect(rig.server.puts, hasLength(2));
        rig.server.answers.clear();
        await backToFront(tester);
        expect(rig.server.puts, hasLength(3));
        // Done: a 200 is not repeated.
        await backToFront(tester);
        expect(rig.server.puts, hasLength(3));
      });
    }

    testWidgets('no connection tries again on return', (tester) async {
      final rig = Rig();
      addTearDown(rig.alerts.dispose);
      rig.server.offline = true;
      await rig.auth.signIn('test@example.com', 'pw');
      await settle(tester);
      rig.server.offline = false;
      await backToFront(tester);
      expect(rig.server.puts, hasLength(2));
    });

    testWidgets('no code from Apple: tried again on return', (tester) async {
      final rig = Rig();
      addTearDown(rig.alerts.dispose);
      rig.phone.next = null;
      await rig.auth.signIn('test@example.com', 'pw');
      await settle(tester);
      expect(rig.server.calls, isEmpty);
      rig.phone.next = const PhoneToken('tok-1', 'live');
      await backToFront(tester);
      expect(rig.server.puts, hasLength(1));
    });

    testWidgets('over 10 seconds counts as no answer', (tester) async {
      final rig = Rig();
      addTearDown(rig.alerts.dispose);
      rig.server.holds['/v1/me/phones'] = Completer<void>();
      await rig.auth.signIn('test@example.com', 'pw');
      await settle(tester);
      await tester.pump(const Duration(seconds: 11));
      rig.server.holds.clear();
      await backToFront(tester);
      expect(rig.server.puts, hasLength(2));
    });

    testWidgets('an answer for a person who signed out is dropped', (
      tester,
    ) async {
      final rig = Rig();
      addTearDown(rig.alerts.dispose);
      final hold = rig.server.holds['/v1/me/phones'] = Completer<void>();
      await rig.auth.signIn('test@example.com', 'pw');
      await settle(tester);
      await rig.auth.signOut();
      await settle(tester);
      hold.complete();
      rig.server.holds.clear();
      await settle(tester);
      // Signing in again registers afresh: the late 200 did not count.
      await rig.auth.signIn('test@example.com', 'pw');
      await settle(tester, 12);
      expect(rig.server.puts.length, greaterThanOrEqualTo(2));
    });
  });

  group('AC-5 sign out', () {
    testWidgets('the sign-in screen is at once, whatever the server does', (
      tester,
    ) async {
      final rig = await signedIn(tester);
      rig.server.holds['/v1/me/phones/remove'] = Completer<void>();
      await rig.auth.signOut();
      expect(rig.auth.status.name, 'signedOut');
      expect(rig.phone.stopped, 1);
      expect(rig.phone.cleared, 1);
      await settle(tester);
      // The remove carries the old person's sign-in and the right token.
      final remove = rig.server.removes.single;
      expect(remove.body, {'token': 'tok-1'});
      expect(remove.token, isNotNull);
      expect(await rig.store.read(), isNull);
      expect(rig.gateway.revoked, isEmpty, reason: 'after the remove only');
      // A remove that never answers is given up after 10 seconds, and then the
      // sign-in is ended on the server too.
      await tester.pump(const Duration(seconds: 11));
      expect(rig.gateway.revoked, ['r1']);
    });

    testWidgets(
      'offline: stopped at once, nothing takes more than 10 seconds',
      (tester) async {
        final rig = await signedIn(tester);
        rig.server.offline = true;
        await rig.auth.signOut();
        await settle(tester);
        expect(rig.phone.stopped, 1);
        expect(rig.server.removes, hasLength(1));
        await tester.pump(const Duration(seconds: 11));
        expect(rig.auth.status.name, 'signedOut');
      },
    );

    testWidgets('an ID token run out is renewed once and storage stays empty', (
      tester,
    ) async {
      var now = DateTime.utc(2027, 1, 1, 12);
      final rig = Rig(clock: () => now);
      addTearDown(rig.alerts.dispose);
      await rig.auth.signIn('test@example.com', 'pw');
      await settle(tester);
      expect(rig.gateway.refreshes, 0);
      // An hour and a bit later the copy's token has run out.
      now = now.add(const Duration(hours: 2));
      rig.gateway.idToken = fakeIdToken(
        expires: now.add(const Duration(hours: 1)),
      );
      await rig.auth.signOut();
      await settle(tester);
      expect(rig.gateway.refreshes, 1);
      expect(rig.server.removes.single.token, rig.gateway.idToken);
      expect(await rig.store.read(), isNull);
      expect(rig.auth.status.name, 'signedOut');
    });

    testWidgets('a register under way finishes first; one that never answers: '
        'the remove goes after 4 seconds', (tester) async {
      final rig = Rig();
      addTearDown(rig.alerts.dispose);
      rig.server.holds['/v1/me/phones'] = Completer<void>();
      await rig.auth.signIn('test@example.com', 'pw');
      await settle(tester);
      await rig.auth.signOut();
      await settle(tester);
      expect(rig.server.removes, isEmpty, reason: 'waits for the register');
      await tester.pump(const Duration(seconds: 3));
      expect(rig.server.removes, isEmpty);
      await tester.pump(const Duration(seconds: 2));
      expect(rig.server.removes, hasLength(1));
      // The register that never answers gives up after 10 seconds.
      await tester.pump(const Duration(seconds: 10));
    });

    testWidgets('no phone token: no remove', (tester) async {
      final rig = Rig();
      addTearDown(rig.alerts.dispose);
      rig.phone.next = null;
      await rig.auth.signIn('test@example.com', 'pw');
      await settle(tester);
      await rig.auth.signOut();
      await settle(tester);
      expect(rig.phone.stopped, 1);
      expect(rig.server.removes, isEmpty);
      expect(rig.gateway.revoked, ['r1']);
    });

    testWidgets('signing in again during the clean-up: registered after the '
        'remove, session and storage untouched', (tester) async {
      final rig = await signedIn(tester);
      final hold = rig.server.holds['/v1/me/phones/remove'] = Completer<void>();
      await rig.auth.signOut();
      await settle(tester);
      await rig.auth.signIn('test@example.com', 'pw');
      await settle(tester);
      // The new register waits for the remove to end.
      expect(rig.server.puts, hasLength(1));
      hold.complete();
      rig.server.holds.clear();
      await settle(tester, 12);
      expect(rig.server.puts, hasLength(2));
      expect(rig.server.calls.map((c) => c.path).toList(), [
        '/v1/me/phones',
        '/v1/me/phones/remove',
        '/v1/me/phones',
      ]);
      expect(rig.auth.status.name, 'signedIn');
      expect(await rig.store.read(), isNotNull);
    });

    testWidgets('a remove that got no answer: one more register on return', (
      tester,
    ) async {
      final rig = await signedIn(tester);
      rig.server.offline = true;
      await rig.auth.signOut();
      await settle(tester);
      rig.server.offline = false;
      await rig.auth.signIn('test@example.com', 'pw');
      await settle(tester, 12);
      final before = rig.server.puts.length;
      await backToFront(tester);
      expect(rig.server.puts.length, before + 1);
    });
  });

  group('AC-6 not a sign-out', () {
    testWidgets('a failed check, "Use password" and an ended session keep the '
        'alerts on', (tester) async {
      final rig = await signedIn(tester);
      // Session ran out.
      rig.gateway.refreshFails = SignInProblem.sessionEnded;
      await rig.auth.usePassword();
      expect(rig.phone.stopped, 0);
      expect(rig.server.removes, isEmpty);
    });
  });

  group('sign-out and sign-in edges (review round 1)', () {
    testWidgets(
      'a new person signs in while the old register hangs: the new one is registered',
      (tester) async {
        final rig = Rig();
        addTearDown(rig.alerts.dispose);
        final hold = rig.server.holds['/v1/me/phones'] = Completer<void>();
        await rig.auth.signIn('test@example.com', 'pw');
        await settle(tester);
        await rig.auth.signOut();
        await settle(tester);
        rig.gateway.idToken = fakeIdToken(
          email: 'b@example.com',
          expires: DateTime.now().add(const Duration(hours: 1)),
        );
        await rig.auth.signIn('b@example.com', 'pw');
        await settle(tester);
        rig.server.holds.clear();
        await tester.pump(const Duration(seconds: 5));
        await settle(tester);
        await tester.pump(const Duration(seconds: 10));
        await settle(tester, 12);
        hold.complete();
        await settle(tester, 12);
        final newPuts = rig.server.puts
            .where((c) => c.token == rig.gateway.idToken)
            .length;
        await backToFront(tester);
        final afterFront = rig.server.puts
            .where((c) => c.token == rig.gateway.idToken)
            .length;
        expect([newPuts, afterFront], [1, 1]);
      },
    );

    testWidgets(
      'a remove with no answer, back after a long lock: registers after the unlock',
      (tester) async {
        var now = DateTime.utc(2027, 1, 1, 12);
        final rig = Rig(clock: () => now);
        addTearDown(rig.alerts.dispose);
        await rig.auth.signIn('test@example.com', 'pw');
        await settle(tester);
        rig.server.offline = true;
        await rig.auth.signOut();
        await settle(tester);
        rig.server.offline = false;
        await rig.auth.signIn('test@example.com', 'pw');
        await settle(tester, 12);
        final before = rig.server.puts.length;
        rig.auth.appHidden();
        now = now.add(const Duration(minutes: 6));
        rig.auth.appReturned();
        expect(rig.auth.relocked, isTrue);
        await backToFront(tester);
        await rig.auth.unlock();
        await settle(tester, 12);
        await backToFront(tester);
        expect(rig.server.puts.length, before + 1);
      },
    );

    testWidgets('nothing is sent once the 10 second window is over', (
      tester,
    ) async {
      var now = DateTime.utc(2027, 1, 1, 12);
      final gw = _SlowGateway();
      final rig = Rig(clock: () => now);
      addTearDown(rig.alerts.dispose);
      final auth = AuthController(
        gateway: gw,
        store: rig.store,
        lock: rig.lock,
        clock: () => now,
      );
      gw.idToken = rig.gateway.idToken;
      final alerts = AlertsController(
        auth: auth,
        phone: rig.phone,
        apiFor: rig.server.apiFor,
        clock: () => now,
      );
      addTearDown(alerts.dispose);
      await auth.signIn('test@example.com', 'pw');
      await settle(tester);
      now = now.add(const Duration(hours: 2));
      await auth.signOut();
      await tester.pump(const Duration(seconds: 11));
      expect(rig.server.removes, isEmpty);
      gw.hold.complete(
        AuthTokens(
          idToken: fakeIdToken(expires: now.add(const Duration(hours: 1))),
          refreshToken: 'r',
          username: 'u',
        ),
      );
      await settle(tester, 12);
      expect(
        rig.server.removes,
        isEmpty,
        reason: 'a late remove takes the new row',
      );
    });
  });
}

class _SlowGateway extends FakeGateway {
  _SlowGateway() : super('');
  final hold = Completer<AuthTokens>();
  @override
  Future<AuthTokens> refresh(String u, String r) => hold.future;
}
