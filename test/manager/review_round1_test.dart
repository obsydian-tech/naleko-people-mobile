import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:people_mobile/auth/auth_controller.dart';
import 'package:people_mobile/auth/session_store.dart';
import 'package:people_mobile/company_colour.dart';
import 'package:people_mobile/help/help_tab.dart';
import 'package:people_mobile/hr/hr_home.dart';
import 'package:people_mobile/manager/needs_view.dart';
import 'package:people_mobile/me/me_page.dart';
import 'package:people_mobile/onboarding/words.dart';

import '../auth/fakes.dart';
import '../help/harness.dart' show answerNo;
import '../hr/fake_hr_server.dart';
import '../me/fake_me_server.dart';
import '../onboarding/fake_server.dart';
import 'stand_in.dart';

/// NH-554 step A, review round 1: a pause at a renewal, what Help and HR
/// keep, the company colour, and the AC-9 screens that need a real save.
void main() {
  const b = 'ten_bbbbbbbbbbbbbbbbbbbbbbbbbb';

  /// The person changes to company B at the next call. Nothing is pumped:
  /// what the old screen still holds is looked at the moment it changes,
  /// before anything can be drawn again.
  Future<void> changeNow(Harness h, List<String> groups) async {
    h.gateway.idToken = h.tokenFor(groups, tenant: b);
    h.now = h.now.add(const Duration(hours: 2));
    await h.auth.idToken();
  }

  group('F-1 a pause at a renewal is used at once', () {
    testWidgets('paused at a renewal', (t) async {
      final h = Harness(t, StandIn());
      await h.start(['employee'], mine: FakeServer());
      expect(find.text(onboardingWords.paused), findsNothing);
      await h.renewWith(h.tokenFor(['employee'], paused: true));
      expect(find.text(onboardingWords.paused), findsOneWidget);
    });

    testWidgets('not paused any more at a renewal', (t) async {
      final h = Harness(t, StandIn());
      await h.start(['employee'], mine: FakeServer());
      await h.renewWith(h.tokenFor(['employee'], paused: true, tenant: b));
      expect(find.text(onboardingWords.paused), findsOneWidget);
      await h.renewWith(h.tokenFor(['employee'], tenant: b));
      expect(find.text(onboardingWords.paused), findsNothing);
    });

    testWidgets('a renewal that says the same does not undo a pause found '
        'by the server', (t) async {
      final mine = FakeServer();
      final h = Harness(t, StandIn());
      await h.start(['employee'], mine: mine);
      // Unpaused in the token, paused by an answer.
      await h.renewWith(h.tokenFor(['employee']));
      expect(find.text(onboardingWords.paused), findsNothing);
    });
  });

  testWidgets('F-1 a pause that ends at a renewal lets Me save again', (
    t,
  ) async {
    final me = FakeMeServer();
    final h = Harness(t, StandIn()..me = me);
    await h.start(['employee'], mine: FakeServer());
    await h.renewWith(h.tokenFor(['employee'], paused: true));
    await t.tap(find.text('Me').last);
    await t.pumpAndSettle();
    // A save found the pause too (as the server says it).
    t.widget<MePage>(find.byType(MePage)).holder.markPaused();
    await h.renewWith(h.tokenFor(['employee']));
    await t.tap(find.byKey(const Key('row-phone')));
    await t.pumpAndSettle();
    await t.enterText(find.byKey(const Key('field-phone')), '082 000 1111');
    await t.pump();
    await t.tap(find.byKey(const Key('save-details')));
    await t.pumpAndSettle();
    expect(me.patches, hasLength(1));
    await t.pump(const Duration(seconds: 5));
  });

  group('F-2 Help and HR keep nothing at the change', () {
    testWidgets('a typed question is gone at the change itself', (t) async {
      final h = Harness(t, StandIn());
      await h.start(['employee'], mine: FakeServer());
      await t.tap(find.text('Help').last);
      await t.pumpAndSettle();
      final store = t.widget<HelpTab>(find.byType(HelpTab)).store;
      store.compose.text = 'words for company A';
      h.gateway.idToken = h.tokenFor(['employee'], tenant: b);
      h.now = h.now.add(const Duration(hours: 2));
      await h.auth.idToken();
      expect(store.compose.text, isEmpty);
      expect(store.questions, isNull);
      await t.pumpAndSettle();
    });

    testWidgets('HR\'s list of names is gone at the change itself', (t) async {
      final h = Harness(t, StandIn());
      await h.start(['hr_staff'], hrApi: FakeHrServer().api);
      final handle = t.widget<HrHome>(find.byType(HrHome)).handle!;
      expect(handle.holdsNames!(), isTrue);
      await changeNow(h, ['hr_staff']);
      expect(handle.holdsNames!(), isFalse);
      await t.pumpAndSettle();
    });
  });

  test('F-3 a company colour read begun for A is not applied to B', () async {
    var now = DateTime.now();
    String tok(String ten) => fakeIdToken(
      email: 'p@e.com',
      groups: ['employee'],
      tenantId: ten,
      expires: now.add(const Duration(hours: 1)),
    );
    final g = FakeGateway(tok('ten_a'));
    final auth = AuthController(
      gateway: g,
      store: MemorySessionStore(),
      lock: FakeLock(),
      clock: () => now,
    );
    final asked = <Completer<ColourAnswer>>[];
    final c = CompanyColour(
      auth: auth,
      store: MemorySessionStore(),
      clock: () => now,
      fetch: () {
        final x = Completer<ColourAnswer>();
        asked.add(x);
        return x.future;
      },
    );
    c.opened();
    await auth.signIn('p@e.com', 'pw');
    await Future<void>.delayed(Duration.zero);
    g.idToken = tok('ten_b');
    now = now.add(const Duration(hours: 2));
    await auth.idToken();
    asked.first.complete(const ColourIs('FF0000'));
    await Future<void>.delayed(Duration.zero);
    expect(c.colour, isNull);
    expect(asked.length, 2);
    // B's own answer is drawn.
    asked.last.complete(const ColourIs('00FF00'));
    await Future<void>.delayed(Duration.zero);
    expect(c.colour, isNotNull);
  });

  group('T-1 what the change must empty', () {
    testWidgets('"My info" opens Me, not another tab', (t) async {
      final h = Harness(t, StandIn()..me = FakeMeServer());
      await h.start(['employee', 'manager'], mine: FakeServer());
      await t.tap(find.text('My info'));
      await t.pumpAndSettle();
      expect(find.byKey(const Key('row-bank')), findsOneWidget);
    });

    testWidgets('Me\'s kept answer is gone at the change itself', (t) async {
      final server = StandIn()..me = FakeMeServer();
      final h = Harness(t, server);
      await h.start(['employee'], mine: FakeServer());
      await t.tap(find.text('Me').last);
      await t.pumpAndSettle();
      final holder = t.widget<MePage>(find.byType(MePage)).holder;
      expect(holder.page, isNotNull);
      await changeNow(h, ['employee']);
      expect(holder.page, isNull);
      await t.pumpAndSettle();
    });

    testWidgets('the list is gone at the change itself', (t) async {
      final server = StandIn()
        ..candidatePages = [
          [candidate('c1', 'Sipho Dube', due: '2027-01-03T08:00:00Z')],
        ];
      final h = Harness(t, server);
      await h.start(['manager']);
      expect(find.text('Sipho Dube'), findsOneWidget);
      final needs = t.widget<NeedsView>(find.byType(NeedsView)).controller;
      expect(needs.items, isNotEmpty);
      await changeNow(h, ['manager']);
      expect(needs.items, isNull);
      await t.pumpAndSettle();
    });
  });

  group('T-2 AC-9 at screen level', () {
    testWidgets('bank details open while the company changes', (t) async {
      final server = StandIn()..me = FakeMeServer();
      final h = Harness(t, server);
      await h.start(['employee'], mine: FakeServer());
      await t.tap(find.text('Me').last);
      await t.pumpAndSettle();
      await t.tap(find.byKey(const Key('row-bank')));
      await t.pumpAndSettle();
      expect(find.byKey(const Key('secret-bank_account')), findsOneWidget);
      final before = server.to('/v1/me/details').length;
      await h.renewWith(h.tokenFor(['employee'], tenant: b));
      // The panel is closed and Home starts on Home, with nothing kept.
      expect(find.byKey(const Key('secret-bank_account')), findsNothing);
      expect(find.text('Hi Ayanda'), findsOneWidget);
      await t.tap(find.text('Me').last);
      await t.pumpAndSettle();
      expect(server.to('/v1/me/details').length, greaterThan(before));
    });

    testWidgets('a details save whose own renewal brings company B sends '
        'nothing', (t) async {
      final me = FakeMeServer();
      final server = StandIn()..me = me;
      final h = Harness(t, server);
      await h.start(['employee'], mine: FakeServer());
      await t.tap(find.text('Me').last);
      await t.pumpAndSettle();
      await t.tap(find.byKey(const Key('row-phone')));
      await t.pumpAndSettle();
      await t.enterText(find.byKey(const Key('field-phone')), '082 000 1111');
      await t.pump();
      // The sign-in runs out, and its renewal is for company B.
      h.gateway.idToken = h.tokenFor(['employee'], tenant: b);
      h.now = h.now.add(const Duration(hours: 2));
      await t.tap(find.byKey(const Key('save-details')));
      await t.pumpAndSettle();
      expect(me.patches, isEmpty);
      expect(server.calls.where((c) => c.contains('PATCH')), isEmpty);
      expect(t.takeException(), isNull);
    });

    testWidgets('a question to HR whose own renewal brings company B sends '
        'nothing', (t) async {
      final server = StandIn();
      final h = Harness(t, server);
      await h.start(['employee'], mine: FakeServer());
      await t.tap(find.text('Ask HR').first);
      await t.pumpAndSettle();
      await t.enterText(find.byType(TextField).first, 'Words for company A');
      await t.pump();
      h.gateway.idToken = h.tokenFor(['employee'], tenant: b);
      h.now = h.now.add(const Duration(hours: 2));
      await answerNo(t);
      await t.tap(find.text('Send to HR'));
      await t.pumpAndSettle();
      expect(
        server.calls.where((c) => c.contains('POST /v1/help-desk/questions')),
        isEmpty,
      );
      expect(t.takeException(), isNull);
    });
  });

  group('T-3 the list is covered when the app is not in front', () {
    for (final groups in [
      ['manager'],
      ['employee', 'manager'],
    ]) {
      testWidgets('$groups', (t) async {
        final server = StandIn()
          ..candidatePages = [
            [candidate('c1', 'Sipho Dube', due: '2027-01-03T08:00:00Z')],
          ];
        final h = Harness(t, server);
        await h.start(groups, mine: FakeServer());
        expect(find.text('Sipho Dube'), findsOneWidget);
        expect(find.byKey(const Key('privacy-cover')), findsNothing);
        t.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
        await t.pump();
        expect(find.byKey(const Key('privacy-cover')), findsWidgets);
        t.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
        await t.pumpAndSettle();
        expect(find.byKey(const Key('privacy-cover')), findsNothing);
      });
    }
  });
}
