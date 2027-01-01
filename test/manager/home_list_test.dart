import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:people_mobile/config/app_config.dart';
import 'package:people_mobile/device/privacy_cover.dart';

import '../onboarding/fake_server.dart';
import 'stand_in.dart';

/// NH-554 step A, AC-4 to AC-8b: Me, and the waiting list on Home.
void main() {
  late StandIn server;
  late Harness h;

  Future<void> start(
    WidgetTester tester,
    List<String> groups, {
    FakeServer? mine,
  }) async {
    server = StandIn();
    h = Harness(tester, server);
    await h.start(groups, mine: mine);
  }

  Future<void> again(WidgetTester tester) async {
    await tester.ensureVisible(find.byKey(const Key('needs-try-again')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('needs-try-again')));
    await tester.pumpAndSettle();
  }

  group('AC-4 Me without details', () {
    for (final groups in [
      ['manager'],
      ['admin'],
    ]) {
      testWidgets('$groups: who they are, the look, Sign out, nothing else', (
        tester,
      ) async {
        await start(tester, groups);
        await tester.tap(find.text('Me').last);
        await tester.pumpAndSettle();
        expect(find.text('Ayanda Test'), findsOneWidget);
        expect(find.text('person@example.com'), findsOneWidget);
        expect(find.text('Sign out'), findsOneWidget);
        expect(find.text('Auto'), findsOneWidget);
        expect(find.text('Light'), findsOneWidget);
        expect(find.text('Dark'), findsOneWidget);
        expect(find.textContaining('My details'), findsNothing);
        expect(find.textContaining('Bank'), findsNothing);
        expect(find.textContaining('coming soon'), findsNothing);
        expect(find.textContaining('Alerts'), findsNothing);
        // No round initials button on these pages.
        expect(find.bySemanticsLabel('Account'), findsNothing);
        await tester.tap(find.text('Sign out'));
        await tester.pumpAndSettle();
        expect(h.auth.user, isNull);
        expect(find.text('Sign in'), findsWidgets);
      });
    }
  });

  group('AC-5 the list', () {
    testWidgets('all four kinds, with their words, chips and buttons', (
      tester,
    ) async {
      await start(tester, ['manager', 'admin', 'perm-approve-offers']);
      // (the list is already read once; read again with content)
      server
        ..feedback = [
          feedbackRow('i1', 'Thandi', 'Zulu', due: '2027-01-05T08:00:00Z'),
        ]
        ..candidatePages = [
          [candidate('c1', 'Sipho Dube', due: '2027-01-03T08:00:00Z')],
        ]
        ..offerPages = [
          [offer('o1', 'Lerato Nel')],
        ]
        ..requestPages = [
          [request('r1', 'Naledi Mokoena', 'bank_account')],
        ];
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();
      expect(find.text('4 things need you'), findsOneWidget);
      expect(find.text('Sipho Dube'), findsOneWidget);
      expect(find.text('Waiting for your decision.'), findsOneWidget);
      expect(find.text('Decide'), findsOneWidget);
      expect(find.text('Thandi Zulu'), findsOneWidget);
      expect(
        find.textContaining('Your interview feedback is owed.'),
        findsOneWidget,
      );
      expect(find.text('Give feedback'), findsOneWidget);
      expect(find.text('Offer for Lerato Nel'), findsOneWidget);
      expect(find.textContaining('Waiting for your approval.'), findsOneWidget);
      expect(find.text('Review'), findsOneWidget);
      expect(find.text('Naledi Mokoena'), findsOneWidget);
      expect(
        find.textContaining('New bank account to approve.'),
        findsOneWidget,
      );
      expect(find.text('Check'), findsOneWidget);
      expect(find.textContaining('Interviews'), findsWidgets);
      expect(find.textContaining('Offer approval'), findsOneWidget);
      expect(find.textContaining('Employee record'), findsOneWidget);
    });

    testWidgets('other kinds of request use the web\'s words', (tester) async {
      await start(tester, ['admin']);
      server.requestPages = [
        [
          request('r1', 'A One', 'legal_name'),
          request('r2', 'B Two', 'id_number'),
          request('r3', 'C Three', 'tax_number'),
          request('r4', 'D Four', 'date_of_birth'),
        ],
      ];
      await tester.tap(find.text('Me').last);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Home').last);
      await tester.pumpAndSettle();
      expect(
        find.textContaining('Asked to change the legal name'),
        findsOneWidget,
      );
      expect(
        find.textContaining('Asked to change the ID number'),
        findsOneWidget,
      );
      expect(
        find.textContaining('Asked to change the tax number'),
        findsOneWidget,
      );
      expect(
        find.textContaining('Asked to change the date of birth'),
        findsOneWidget,
      );
    });

    testWidgets('order: due first, then longest waiting, then the offers; '
        'an own offer is left out; nothing twice; every page is read', (
      tester,
    ) async {
      await start(tester, ['manager', 'admin', 'perm-approve-offers']);
      server
        ..feedback = [
          feedbackRow('i1', 'Late', 'Due', due: '2027-01-09T08:00:00Z'),
        ]
        ..candidatePages = [
          [
            candidate('c1', 'Early Due', due: '2027-01-02T08:00:00Z'),
            candidate('c2', 'Newer Wait', since: '2027-01-01T08:00:00Z'),
          ],
          [
            candidate('c3', 'Older Wait', since: '2026-12-01T08:00:00Z'),
            // The same candidate twice: listed once.
            candidate('c1', 'Early Due', due: '2027-01-02T08:00:00Z'),
          ],
        ]
        ..offerPages = [
          [offer('o1', 'Mine Offer', mine: true), offer('o2', 'Other Offer')],
        ]
        ..requestPages = [
          [
            request(
              'r1',
              'Request Person',
              'legal_name',
              at: '2026-12-15T08:00:00Z',
            ),
          ],
        ];
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();
      double at(String t) => tester.getTopLeft(find.text(t)).dy;
      final order = [
        'Early Due',
        'Late Due',
        'Older Wait',
        'Request Person',
        'Newer Wait',
        'Offer for Other Offer',
      ];
      for (var i = 0; i + 1 < order.length; i++) {
        expect(at(order[i]) < at(order[i + 1]), isTrue, reason: order[i]);
      }
      expect(find.text('Early Due'), findsOneWidget);
      expect(find.textContaining('Mine Offer'), findsNothing);
      expect(find.text('6 things need you'), findsOneWidget);
      expect(server.to('/v1/candidates').length, greaterThanOrEqualTo(2));
      expect(server.calls.where((c) => c.contains('nextToken=1')), isNotEmpty);
    });

    testWidgets('a button says it is coming soon until its screen is built', (
      tester,
    ) async {
      await start(tester, ['manager']);
      server.candidatePages = [
        [candidate('c1', 'Sipho Dube', due: '2027-01-03T08:00:00Z')],
      ];
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Decide'));
      await tester.pump();
      expect(find.text('This is coming soon.'), findsOneWidget);
      await tester.pump(const Duration(seconds: 5));
      await tester.pumpAndSettle();
    });

    testWidgets('nothing waiting and nothing missing: "Nothing needs you"', (
      tester,
    ) async {
      await start(tester, ['manager']);
      expect(find.text('Nothing needs you'), findsOneWidget);
      expect(find.text('Company settings are on the web.'), findsNothing);
    });

    testWidgets('an admin alone also reads that company settings are on the '
        'web', (tester) async {
      await start(tester, ['admin']);
      expect(find.text('Nothing needs you'), findsOneWidget);
      expect(find.text('Company settings are on the web.'), findsOneWidget);
    });
  });

  group(
    'AC-6 one part failing never hides the others, and never says nothing',
    () {
      /// A manager who is also an admin and an approver has five reads.
      Future<void> withOneFailing(
        WidgetTester tester,
        void Function(StandIn s) fail,
      ) async {
        await start(tester, ['manager', 'admin', 'perm-approve-offers']);
        server
          ..feedback = [
            feedbackRow('i1', 'Thandi', 'Zulu', due: '2027-01-05T08:00:00Z'),
          ]
          ..candidatePages = [
            [candidate('c1', 'Sipho Dube', due: '2027-01-03T08:00:00Z')],
          ]
          ..offerPages = [
            [offer('o1', 'Lerato Nel')],
          ]
          ..requestPages = [
            [request('r1', 'Naledi Mokoena', 'bank_account')],
          ];
        fail(server);
        tester.binding.handleAppLifecycleStateChanged(
          AppLifecycleState.inactive,
        );
        tester.binding.handleAppLifecycleStateChanged(
          AppLifecycleState.resumed,
        );
        await tester.pump(const Duration(seconds: 31));
        await tester.pumpAndSettle();
      }

      void otherThree(String gone) {
        final all = {
          'feedback': 'Thandi Zulu',
          'decision': 'Sipho Dube',
          'offer': 'Offer for Lerato Nel',
          'request': 'Naledi Mokoena',
        };
        for (final e in all.entries) {
          if (e.key == gone) {
            expect(find.text(e.value), findsNothing);
          } else {
            expect(find.text(e.value), findsOneWidget, reason: e.key);
          }
        }
        expect(find.text('Some things could not be loaded.'), findsOneWidget);
        expect(find.text('Try again'), findsOneWidget);
        expect(find.text('Nothing needs you'), findsNothing);
      }

      final faults = <String, (String, void Function(StandIn))>{
        '403 feedback': ('feedback', (s) => s.status['/v1/feedback-due'] = 403),
        '500 candidates': ('decision', (s) => s.status['/v1/candidates'] = 500),
        'timeout offers': ('offer', (s) => s.hang.add('/v1/offers')),
        'bad answer requests': (
          'request',
          (s) => s.garbage.add('/v1/people/requests'),
        ),
      };
      for (final e in faults.entries) {
        testWidgets('${e.key}: the other three show, the line shows', (
          tester,
        ) async {
          await withOneFailing(tester, e.value.$2);
          otherThree(e.value.$1);
          // Try again recovers once the fault is gone.
          server
            ..status.clear()
            ..hang.clear()
            ..garbage.clear();
          await again(tester);
          expect(find.text('Some things could not be loaded.'), findsNothing);
          expect(find.text('4 things need you'), findsOneWidget);
        });
      }

      testWidgets('feedback saying there is more is missing, not complete', (
        tester,
      ) async {
        await withOneFailing(tester, (s) => s.feedbackMore = true);
        expect(find.text('Thandi Zulu'), findsOneWidget);
        expect(find.text('Some things could not be loaded.'), findsOneWidget);
      });

      testWidgets('ten pages and more is missing, not complete', (
        tester,
      ) async {
        await withOneFailing(tester, (s) {
          s.requestPages = [
            for (var i = 0; i < 12; i++)
              [request('r$i', 'Person $i', 'legal_name')],
          ];
        });
        expect(find.text('Some things could not be loaded.'), findsOneWidget);
        // Ten pages were read, not twelve.
        expect(server.to('/v1/people/requests').length - 1, 10);
      });

      testWidgets('the modules read failing: the admin part still shows, no '
          'recruitment call, no "nothing"', (tester) async {
        await start(tester, ['manager', 'admin']);
        server
          ..modules = null
          ..requestPages = [
            [request('r1', 'Naledi Mokoena', 'bank_account')],
          ];
        tester.binding.handleAppLifecycleStateChanged(
          AppLifecycleState.inactive,
        );
        tester.binding.handleAppLifecycleStateChanged(
          AppLifecycleState.resumed,
        );
        await tester.pumpAndSettle();
        expect(find.text('Naledi Mokoena'), findsOneWidget);
        expect(find.text('Some things could not be loaded.'), findsOneWidget);
        expect(find.text('Nothing needs you'), findsNothing);
      });

      testWidgets('the modules read failing on a manager alone never says '
          '"nothing"', (tester) async {
        server = StandIn()..modules = null;
        h = Harness(tester, server);
        await h.start(['manager']);
        expect(find.text('Some things could not be loaded.'), findsOneWidget);
        expect(find.text('Nothing needs you'), findsNothing);
        expect(server.to('/v1/feedback-due'), isEmpty);
      });

      testWidgets('no recruitment address in the build while Recruitment is on '
          'is missing, and nothing is called elsewhere', (tester) async {
        server = StandIn();
        h = Harness(tester, server);
        await h.start(
          ['manager'],
          withConfig: const AppConfig(
            apiBaseUrl: 'https://$apiHost',
            cognitoRegion: 'r',
            cognitoUserPoolId: 'p',
            cognitoClientId: 'c',
          ),
        );
        expect(find.text('Some things could not be loaded.'), findsOneWidget);
        expect(find.text('Nothing needs you'), findsNothing);
        expect(server.to('/v1/feedback-due'), isEmpty);
        expect(server.to('/v1/candidates'), isEmpty);
        expect(server.to('/v1/offers'), isEmpty);
      });
    },
  );

  group('AC-7 Recruitment off', () {
    testWidgets('no recruitment call, no missing line, requests still read', (
      tester,
    ) async {
      server = StandIn()..modules = [];
      h = Harness(tester, server);
      await h.start(['manager', 'admin', 'perm-approve-offers']);
      expect(server.to('/v1/feedback-due'), isEmpty);
      expect(server.to('/v1/candidates'), isEmpty);
      expect(server.to('/v1/offers'), isEmpty);
      expect(server.to('/v1/people/requests'), isNotEmpty);
      expect(find.text('Some things could not be loaded.'), findsNothing);
      expect(find.text('Nothing needs you'), findsOneWidget);
    });
  });

  group('AC-8 an employee with an extra role', () {
    testWidgets('own Home first, the list under it', (tester) async {
      final mine = FakeServer();
      await start(tester, ['employee', 'manager'], mine: mine);
      server.candidatePages = [
        [candidate('c1', 'Sipho Dube', due: '2027-01-03T08:00:00Z')],
      ];
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();
      expect(find.text('Hi Ayanda'), findsOneWidget);
      expect(find.text('1 thing needs you'), findsOneWidget);
      expect(find.text('Sipho Dube'), findsOneWidget);
      expect(
        tester.getTopLeft(find.text('Hi Ayanda')).dy <
            tester.getTopLeft(find.text('1 thing needs you')).dy,
        isTrue,
      );
    });

    testWidgets('an empty list draws no section at all', (tester) async {
      await start(tester, ['employee', 'manager'], mine: FakeServer());
      expect(find.text('Hi Ayanda'), findsOneWidget);
      expect(find.text('Nothing needs you'), findsNothing);
      expect(find.textContaining('things need you'), findsNothing);
      expect(find.text('Some things could not be loaded.'), findsNothing);
    });

    testWidgets('pulling down reads the list again', (tester) async {
      await start(tester, ['employee', 'manager'], mine: FakeServer());
      final before = server.to('/v1/candidates').length;
      await tester.fling(find.text('Hi Ayanda'), const Offset(0, 400), 1000);
      await tester.pumpAndSettle();
      expect(server.to('/v1/candidates').length, greaterThan(before));
    });
  });

  group('AC-8b pull down for people with no employee Home', () {
    testWidgets('a manager alone reads the list again', (tester) async {
      await start(tester, ['manager']);
      final before = server.to('/v1/feedback-due').length;
      await tester.fling(
        find.text('Nothing needs you'),
        const Offset(0, 400),
        1000,
      );
      await tester.pumpAndSettle();
      expect(server.to('/v1/feedback-due').length, greaterThan(before));
    });
  });

  group('AC-12 names stay in the app switcher cover', () {
    testWidgets('the list sits inside the privacy cover', (tester) async {
      await start(tester, ['manager']);
      expect(find.byType(PrivacyCover), findsWidgets);
    });
  });
}
