import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:people_mobile/api/api_client.dart';
import 'package:people_mobile/auth/auth_controller.dart';
import 'package:people_mobile/auth/auth_words.dart';
import 'package:people_mobile/auth/session_store.dart';
import 'package:people_mobile/config/app_config.dart';
import 'package:people_mobile/manager/needs_controller.dart';
import 'package:people_mobile/manager/needs_reads.dart';
import 'package:people_mobile/auth/rights.dart';

import '../auth/fakes.dart';
import '../onboarding/fake_server.dart';
import 'stand_in.dart';

/// NH-554 step A, A-19 to A-23 and AC-9, AC-10: when the person, the company
/// or a right changes, the app starts afresh and nothing begun under the old
/// sign-in is sent under the new one.
void main() {
  group('a call begun for one sign-in is never sent under another', () {
    late DateTime now;
    late FakeGateway gateway;
    late AuthController auth;
    late int sent;
    late ApiClient client;
    late String identity;

    String token(List<String> groups, {String tenant = 'ten_a'}) => fakeIdToken(
      email: 'p@example.com',
      groups: groups,
      tenantId: tenant,
      expires: now.add(const Duration(hours: 1)),
    );

    setUp(() async {
      now = DateTime.now();
      gateway = FakeGateway(token(['employee']));
      auth = AuthController(
        gateway: gateway,
        store: MemorySessionStore(),
        lock: FakeLock(),
        clock: () => now,
      );
      await auth.signIn('p@example.com', 'pw');
      identity = auth.user!.identity;
      sent = 0;
      client = ApiClient(
        config: const AppConfig(
          apiBaseUrl: 'https://api.test',
          cognitoRegion: 'r',
          cognitoUserPoolId: 'p',
          cognitoClientId: 'c',
        ),
        tokenProvider: () => auth.idTokenFor(identity),
        httpClient: MockClient((request) async {
          sent++;
          return http.Response('{}', 200);
        }),
      );
    });

    test('its own sign-in: the call goes', () async {
      await client.putJson('/v1/me/x', {'a': 1});
      expect(sent, 1);
    });

    test('a renewal brings another company: nothing is sent', () async {
      gateway.idToken = token(['employee'], tenant: 'ten_b');
      now = now.add(const Duration(hours: 2));
      await expectLater(
        client.putJson('/v1/me/x', {'a': 1}),
        throwsA(isA<SignInChanged>()),
      );
      expect(sent, 0);
    });

    test('a renewal takes a right away: nothing is sent', () async {
      gateway.idToken = token(['employee', 'manager']);
      now = now.add(const Duration(hours: 2));
      await expectLater(
        client.putJson('/v1/me/x', {'a': 1}),
        throwsA(isA<SignInChanged>()),
      );
      expect(sent, 0);
    });

    test('a renewal that changes nothing: the call goes', () async {
      gateway.idToken = token(['employee']);
      now = now.add(const Duration(hours: 2));
      await client.putJson('/v1/me/x', {'a': 1});
      expect(sent, 1);
    });

    test('the session ending on renewal sends nothing, not even without a '
        'sign-in', () async {
      gateway.refreshFails = SignInProblem.sessionEnded;
      now = now.add(const Duration(hours: 2));
      await expectLater(
        client.putJson('/v1/me/x', {'a': 1}),
        throwsA(isA<SignInChanged>()),
      );
      expect(sent, 0);
    });

    test('after a change an old screen\'s call is not sent either', () async {
      gateway.idToken = token(['employee', 'admin']);
      now = now.add(const Duration(hours: 2));
      await auth.idToken();
      await expectLater(
        client.getJson('/v1/me/x'),
        throwsA(isA<SignInChanged>()),
      );
      expect(sent, 0);
    });
  });

  test('AC-10 an answer that comes after a change draws nothing', () async {
    final server = StandIn()..feedback = [feedbackRow('i1', 'Thandi', 'Zulu')];
    var mine = true;
    final c = NeedsController(
      reads: NeedsReads(
        main: ApiClient(
          config: const AppConfig(
            apiBaseUrl: 'https://$apiHost',
            cognitoRegion: 'r',
            cognitoUserPoolId: 'p',
            cognitoClientId: 'c',
          ),
          tokenProvider: () async => 't',
          httpClient: server.client,
        ),
        recruitment: ApiClient(
          config: const AppConfig(
            apiBaseUrl: 'https://$talentHost',
            cognitoRegion: 'r',
            cognitoUserPoolId: 'p',
            cognitoClientId: 'c',
          ),
          tokenProvider: () async => 't',
          httpClient: server.client,
        ),
      ),
      rights: Rights.fromGroups(['manager']),
      stillMine: () => mine,
    );
    final read = c.load();
    mine = false;
    await read;
    expect(c.items, isNull);
    // And one that was kept is gone the moment it is told.
    mine = true;
    await c.load();
    expect(c.items, isNotEmpty);
    c.forget();
    expect(c.items, isNull);
  });

  group('AC-9 the open app', () {
    late StandIn server;
    late Harness h;

    Future<void> openAccount(WidgetTester tester) async {
      await tester.tap(find.bySemanticsLabel('Account'));
      await tester.pumpAndSettle();
      expect(find.text('Sign out'), findsOneWidget);
    }

    testWidgets('a role added: every panel closes and the tabs are new', (
      tester,
    ) async {
      server = StandIn();
      h = Harness(tester, server);
      await h.start(['employee'], mine: FakeServer());
      await openAccount(tester);
      await h.renewWith(h.tokenFor(['hr_staff']));
      expect(find.text('Sign out'), findsNothing);
      expect(find.text('Search'), findsOneWidget);
      expect(find.text('Batsi'), findsOneWidget);
    });

    testWidgets('a role removed: the panel closes, the list is gone', (
      tester,
    ) async {
      server = StandIn();
      h = Harness(tester, server);
      await h.start(['employee', 'manager'], mine: FakeServer());
      await openAccount(tester);
      await h.renewWith(h.tokenFor(['employee']));
      expect(find.text('Sign out'), findsNothing);
      expect(find.text('Hi Ayanda'), findsOneWidget);
    });

    testWidgets('a manager right added or removed: the list comes and goes', (
      tester,
    ) async {
      server = StandIn()
        ..candidatePages = [
          [candidate('c1', 'Sipho Dube', due: '2027-01-03T08:00:00Z')],
        ];
      h = Harness(tester, server);
      await h.start(['employee'], mine: FakeServer());
      expect(find.text('Sipho Dube'), findsNothing);
      expect(server.to('/v1/candidates'), isEmpty);
      await h.renewWith(h.tokenFor(['employee', 'manager']));
      expect(find.text('Sipho Dube'), findsOneWidget);
      // And removed again: the list is gone and nothing more is asked for it.
      final asked = server.calls.length;
      await h.renewWith(h.tokenFor(['employee']));
      expect(find.text('Sipho Dube'), findsNothing);
      expect(
        server.calls.skip(asked).where((c) => c.contains('/v1/candidates')),
        isEmpty,
      );
    });

    testWidgets('every call of the signed-in screen is bound to its sign-in', (
      tester,
    ) async {
      // A call begun on a screen drawn for one sign-in must stop if that
      // sign-in changes (A-23): the screen never hands out the plain token.
      final source = File('lib/screens/home_screen.dart').readAsStringSync();
      expect(source.contains('tokenProvider: auth.idToken'), isFalse);
      expect(source.contains('idTokenFor(user.identity)'), isTrue);
    });

    testWidgets('another company: panels close, kept answers are read again', (
      tester,
    ) async {
      server = StandIn();
      h = Harness(tester, server);
      final mine = FakeServer();
      await h.start(['employee'], mine: mine);
      final before = mine.calls.length;
      await openAccount(tester);
      await h.renewWith(
        h.tokenFor(['employee'], tenant: 'ten_bbbbbbbbbbbbbbbbbbbbbbbbbb'),
      );
      expect(find.text('Sign out'), findsNothing);
      // Home started afresh: it asked for its own answers again.
      expect(mine.calls.length, greaterThan(before));
    });

    testWidgets('no role left: signed out with today\'s words', (tester) async {
      server = StandIn();
      h = Harness(tester, server);
      await h.start(['employee'], mine: FakeServer());
      await openAccount(tester);
      await h.renewWith(h.tokenFor(['guest']));
      expect(h.auth.user, isNull);
      expect(h.auth.problem, SignInProblem.noAccess);
      expect(find.text('Sign out'), findsNothing);
    });

    testWidgets('nothing changed, or a pause alone: the open panel stays', (
      tester,
    ) async {
      server = StandIn();
      h = Harness(tester, server);
      await h.start(['employee'], mine: FakeServer());
      await openAccount(tester);
      await h.renewWith(h.tokenFor(['employee']));
      expect(find.text('Sign out'), findsOneWidget);
      await h.renewWith(h.tokenFor(['employee'], paused: true));
      expect(find.text('Sign out'), findsOneWidget);
      expect(h.auth.user!.companyPaused, isTrue);
    });
  });
}
