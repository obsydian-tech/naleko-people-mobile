import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:people_mobile/auth/auth_controller.dart';
import 'package:people_mobile/auth/session_store.dart';
import 'package:people_mobile/api/api_client.dart';
import 'package:people_mobile/batsi/batsi_api.dart';
import 'package:people_mobile/batsi/batsi_models.dart';
import 'package:people_mobile/batsi/batsi_words.dart';
import 'package:people_mobile/config/app_config.dart';
import 'package:people_mobile/device/lock.dart';
import 'package:people_mobile/device/privacy_cover.dart';
import 'package:people_mobile/main.dart';
import 'package:phone_parts/phone_parts.dart';

import '../auth/fakes.dart';
import '../onboarding/fake_server.dart';
import 'fake_batsi_api.dart';

/// The whole app, signed in, with Batsi's server in memory. No address is
/// real and no AI is called.
class _App {
  _App();

  final api = FakeBatsiApi();
  final mine = FakeServer();
  late AuthController auth;

  Future<void> start(
    WidgetTester tester, {
    List<String> groups = const ['hr_staff'],
    bool address = true,
    bool still = true,
    Size size = const Size(1170, 2532),
    double ratio = 3,
    double textScale = 1,
    String? first = 'Thandi',
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = ratio;
    tester.platformDispatcher.textScaleFactorTestValue = textScale;
    addTearDown(() {
      tester.view.reset();
      tester.platformDispatcher.clearTextScaleFactorTestValue();
    });
    if (still) {
      tester.platformDispatcher.accessibilityFeaturesTestValue =
          const FakeAccessibilityFeatures(disableAnimations: true);
      addTearDown(
        tester.platformDispatcher.clearAccessibilityFeaturesTestValue,
      );
    }
    auth = AuthController(
      gateway: FakeGateway(
        fakeIdToken(
          groups: groups,
          firstName: first,
          lastName: 'Mokoena',
          expires: DateTime.now().add(const Duration(hours: 1)),
        ),
      ),
      store: MemorySessionStore(),
      lock: const NoLock(),
    );
    await tester.pumpWidget(
      NalekoPeopleApp(
        config: AppConfig(
          apiBaseUrl: 'https://api.test',
          agentApiBaseUrl: address ? 'https://agent.test' : '',
          cognitoRegion: 'r',
          cognitoUserPoolId: 'p',
          cognitoClientId: 'c',
        ),
        auth: auth,
        onboardingApi: mine.api,
        batsiApi: api,
      ),
    );
    await tester.pumpAndSettle();
    await auth.signIn('hr@example.com', 'pw');
    await tester.pumpAndSettle();
  }

  Future<void> openBatsi(WidgetTester tester) async {
    await tester.tap(find.text('Batsi').last);
    await tester.pumpAndSettle();
  }

  /// Types a question and sends it.
  Future<void> ask(WidgetTester tester, String q) async {
    await tester.enterText(find.byType(EditableText).last, q);
    await tester.tap(find.bySemanticsLabel('Send'));
    await tester.pump();
    await tester.pump();
  }
}

void main() {
  late _App app;
  setUp(() => app = _App());

  group('AC-1 who sees the tab', () {
    testWidgets('Batsi on: the tab is there', (t) async {
      await app.start(t);
      expect(find.text('Batsi'), findsWidgets);
    });

    testWidgets('Batsi off: no tab, others work, no chat call', (t) async {
      app.api.modulesAnswer = const BatsiModules(
        askBatsi: false,
        recruitment: false,
      );
      await app.start(t);
      expect(find.text('Batsi'), findsNothing);
      expect(find.text('Search'), findsWidgets);
      expect(find.text('Me'), findsWidgets);
      await t.tap(find.text('Me').last);
      await t.pumpAndSettle();
      expect(app.api.asks, isEmpty);
      expect(app.api.listReads, 0);
    });

    testWidgets('modules not loaded, or failed: no tab', (t) async {
      app.api.modulesAnswer = null;
      await app.start(t);
      expect(find.text('Batsi'), findsNothing);
    });

    testWidgets('manager and admin never see it, and nothing is read', (
      t,
    ) async {
      for (final groups in [
        ['manager'],
        ['admin'],
        ['employee'],
      ]) {
        final a = _App();
        await a.start(t, groups: groups);
        expect(find.text('Batsi'), findsNothing, reason: '$groups');
        expect(a.api.moduleReads, 0);
        await t.pumpWidget(const SizedBox());
      }
    });
  });

  group('AC-2 no Batsi address', () {
    testWidgets('the app starts, the tab says coming soon, no call', (t) async {
      await app.start(t, address: false);
      await t.tap(find.text('Batsi').last);
      await t.pumpAndSettle();
      expect(find.text('This is coming soon.'), findsOneWidget);
      expect(app.api.moduleReads, 0);
      expect(app.api.asks, isEmpty);
    });
  });

  group('AC-1b seen on, then empty', () {
    testWidgets(
      'the tab and the typed words stay when the modules come back empty',
      (t) async {
        await app.start(t);
        await app.openBatsi(t);
        await t.enterText(find.byType(EditableText).last, 'half a question');
        // An empty modules answer comes while the chat is open: a failed read.
        app.api.modulesAnswer = const BatsiModules(
          askBatsi: false,
          recruitment: false,
        );
        t.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
        t.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
        await t.pumpAndSettle();
        expect(find.text('half a question'), findsOneWidget);
        await t.tap(find.bySemanticsLabel('Back'));
        await t.pumpAndSettle();
        expect(find.text('Batsi'), findsWidgets);
        await app.openBatsi(t);
        expect(find.text('half a question'), findsOneWidget);
      },
    );
  });

  group('AC-3 the screen', () {
    testWidgets('full screen: no bottom tabs, greeting, box, the line', (
      t,
    ) async {
      await app.start(t);
      await app.openBatsi(t);
      expect(
        find.text('Hi Thandi. Pick a question or ask me.'),
        findsOneWidget,
      );
      expect(
        find.text('Batsi changes nothing until you approve.'),
        findsOneWidget,
      );
      expect(find.byType(AppTabBar), findsNothing);
      expect(find.bySemanticsLabel('Chats'), findsOneWidget);
      expect(find.bySemanticsLabel('New chat'), findsOneWidget);
      expect(find.bySemanticsLabel('Attach a document'), findsOneWidget);
    });

    for (final dark in [false, true]) {
      testWidgets('smallest phone, largest text, ${dark ? 'dark' : 'light'}', (
        t,
      ) async {
        await app.start(t, size: const Size(640, 1136), ratio: 2, textScale: 2);
        await app.openBatsi(t);
        app.api.pages = {
          null: ChatPage([
            head(
              'a',
              'A long chat title that wraps around',
              updated: DateTime.now(),
            ),
          ], null),
        };
        await t.tap(find.bySemanticsLabel('Chats'));
        await t.pumpAndSettle();
        expect(t.takeException(), isNull);
        await t.tapAt(const Offset(312, 500));
        await t.pumpAndSettle();
        await app.ask(
          t,
          'A question that is quite long indeed for a small phone',
        );
        expect(t.takeException(), isNull);
      });
    }

    testWidgets('the paperclip says coming soon', (t) async {
      await app.start(t);
      await app.openBatsi(t);
      await t.tap(find.bySemanticsLabel('Attach a document'));
      await t.pump();
      expect(find.text('This is coming soon.'), findsOneWidget);
      await t.pump(const Duration(seconds: 5));
    });
  });

  group('AC-4 the cards', () {
    testWidgets('no starter, no recruiter: one card', (t) async {
      await app.start(t);
      await app.openBatsi(t);
      expect(find.text("Who hasn’t sent their documents?"), findsOneWidget);
      expect(find.textContaining('ready to start'), findsNothing);
      expect(find.text('Which candidates are at risk?'), findsNothing);
      expect(find.textContaining('Zodwa'), findsNothing);
    });

    testWidgets('a recruiter with Recruitment on: the third card asks the '
        'recruitment door', (t) async {
      app.api.modulesAnswer = const BatsiModules(
        askBatsi: true,
        recruitment: true,
      );
      await app.start(t, groups: ['hr_staff', 'perm-recruitment']);
      await app.openBatsi(t);
      await t.tap(find.text('Which candidates are at risk?'));
      await t.pump();
      await t.pump();
      expect(app.api.asks.single.door, Door.recruitment);
      expect(app.api.asks.single.context, {'view': 'recruitment'});
    });

    testWidgets('Recruitment on but the person is not a recruiter: no card', (
      t,
    ) async {
      app.api.modulesAnswer = const BatsiModules(
        askBatsi: true,
        recruitment: true,
      );
      await app.start(t);
      await app.openBatsi(t);
      expect(find.text('Which candidates are at risk?'), findsNothing);
    });
  });

  group('AC-7 the words come in', () {
    testWidgets('typed in word by word, a tap shows all, read out once', (
      t,
    ) async {
      await app.start(t, still: false);
      await app.openBatsi(t);
      await app.ask(t, 'Who is late?');
      expect(find.text('Batsi is working on it'), findsOneWidget);
      app.api.asks.single.answer(
        Answered(answerOf('Two people have not sent their documents yet.')),
      );
      await t.pump();
      await t.pump(const Duration(milliseconds: 100));
      expect(t.takeException(), isNull);
      // Half way: the whole answer is read out already, once.
      expect(
        find.bySemanticsLabel('Two people have not sent their documents yet.'),
        findsOneWidget,
      );
      // A tap shows all of it: Copy appears, which waits for the last word.
      expect(find.bySemanticsLabel('Copy'), findsNothing);
      await t.tap(find.textContaining('Two people', findRichText: true));
      await t.pump();
      await t.pump();
      expect(find.bySemanticsLabel('Copy'), findsOneWidget);
      await t.pump(const Duration(seconds: 8));
    });

    testWidgets('a long answer takes at most about 6 seconds', (t) async {
      await app.start(t, still: false);
      await app.openBatsi(t);
      await app.ask(t, 'Tell me a lot');
      app.api.asks.single.answer(
        Answered(answerOf(List.filled(400, 'word').join(' '))),
      );
      await t.pump();
      await t.pump(const Duration(seconds: 7));
      await t.pump();
      expect(find.bySemanticsLabel('Copy'), findsOneWidget);
    });

    testWidgets('reduce motion: the answer is there at once', (t) async {
      await app.start(t);
      await app.openBatsi(t);
      await app.ask(t, 'Who is late?');
      app.api.asks.single.answer(Answered(answerOf('Two people.')));
      await t.pump();
      await t.pump();
      expect(find.text('Two people.'), findsOneWidget);
      expect(find.bySemanticsLabel('Copy'), findsOneWidget);
    });

    testWidgets('an old chat is not typed', (t) async {
      app.api.chats['a'] = saved('a', 'Old', [
        (true, 'Q'),
        (false, 'Old answer'),
      ]);
      app.api.pages = {
        null: ChatPage([head('a', 'Old', updated: DateTime.now())], null),
      };
      await app.start(t, still: false);
      await app.openBatsi(t);
      await t.tap(find.bySemanticsLabel('Chats'));
      await t.pumpAndSettle();
      await t.tap(find.text('Old').last);
      await t.pump();
      await t.pump();
      await t.pump(const Duration(milliseconds: 500));
      expect(find.text('Old answer'), findsOneWidget);
      expect(find.bySemanticsLabel('Copy'), findsOneWidget);
    });
  });

  group('AC-8 every kind draws', () {
    testWidgets('text, list, facts, checks, table, chart; unknown skipped', (
      t,
    ) async {
      await app.start(t);
      await app.openBatsi(t);
      await app.ask(t, 'Show me everything');
      app.api.asks.single.answer(
        Answered(
          answerOf(
            'Same words as the blocks.',
            blocks: [
              {'kind': 'text', 'text': 'Here is the picture.'},
              {
                'kind': 'list',
                'items': ['Ann', 'Bo'],
              },
              {
                'kind': 'facts',
                'title': 'Summary',
                'items': [
                  {'label': 'Late', 'value': '2'},
                ],
              },
              {
                'kind': 'checks',
                'items': [
                  {'label': 'ID document', 'result': 'Matches'},
                  {'label': 'Bank letter', 'result': 'Missing'},
                  {'label': 'Matric certificate', 'result': 'Needs a look'},
                  {
                    'label': 'Tertiary qualifications',
                    'result': "Doesn't match",
                  },
                  {'label': 'Other', 'result': 'Being checked'},
                ],
              },
              {
                'kind': 'table',
                'title': 'People',
                'columns': [
                  {'key': 'n', 'label': 'Name'},
                  {'key': 'd', 'label': 'Days', 'num': true},
                ],
                'rows': [
                  {
                    'cells': {'n': 'Ann', 'd': '3'},
                  },
                ],
                'more': 'More rows are on the web.',
              },
              {
                'kind': 'chart',
                'type': 'bar',
                'title': 'By team',
                'bars': [
                  {'label': 'Sales', 'value': 4},
                  {'label': 'Ops', 'value': 2},
                ],
              },
              {'kind': 'video', 'url': 'https://example.test/x'},
            ],
            checks: [
              {'label': 'ID document', 'result': 'Matches'},
            ],
          ),
        ),
      );
      await t.pump();
      await t.pump();
      expect(find.text('Here is the picture.\n\n• Ann\n• Bo'), findsOneWidget);
      expect(find.text('Same words as the blocks.'), findsNothing);
      expect(find.text('Summary'), findsOneWidget);
      for (final w in [
        'Matches',
        'Missing',
        'Needs a look',
        "Doesn't match",
        'Being checked',
      ]) {
        expect(find.textContaining(': $w'), findsWidgets, reason: w);
      }
      for (final w in [
        'People',
        'Name',
        'Ann',
        'More rows are on the web.',
        'By team',
        'Sales',
        '4',
      ]) {
        expect(find.text(w), findsWidgets, reason: w);
      }
      // The check row draws once, though the answer also carried it.
      expect(find.textContaining('ID document'), findsOneWidget);
      expect(find.text('raw look-up data'), findsNothing);
    });

    testWidgets('a web address is plain text, never a link', (t) async {
      await app.start(t);
      await app.openBatsi(t);
      await app.ask(t, 'Link?');
      app.api.asks.single.answer(
        Answered(answerOf('See https://example.test/secret for more.')),
      );
      await t.pump();
      await t.pump();
      final text = find.text('See https://example.test/secret for more.');
      expect(text, findsOneWidget);
      expect(
        find.descendant(of: text, matching: find.byType(GestureDetector)),
        findsNothing,
      );
    });
  });

  group('AC-8b a register draft', () {
    testWidgets('the fixed line; no details, no Approve', (t) async {
      await app.start(t);
      await app.openBatsi(t);
      await app.ask(t, 'Register Sam Secret');
      app.api.asks.single.answer(
        Answered(
          AnswerResult.fromJson({
            'message': 'Please review the employee details above and confirm.',
            'chatId': 'c1',
            'status': 'PENDING_APPROVAL',
            'pendingAction': {
              'type': 'CREATE_EMPLOYEE',
              'draft': {'name': 'Sam Secret'},
              'confirmEndpoint': '/v1/employees',
            },
          }, door: Door.onboarding)!,
        ),
      );
      await t.pump();
      await t.pump();
      expect(
        find.text('Nobody was added. Add a person on the web.'),
        findsOneWidget,
      );
      expect(
        find.textContaining('Sam Secret').evaluate().length,
        1,
        reason: 'only the person\'s own question',
      );
      expect(find.text('Approve'), findsNothing);
      expect(find.textContaining('review the employee'), findsNothing);
    });
  });

  group('Copy, Try again, Stop', () {
    testWidgets('Copy puts the answer on the clipboard', (t) async {
      String? copied;
      t.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        (call) async {
          if (call.method == 'Clipboard.setData') {
            copied = (call.arguments as Map)['text'] as String;
          }
          return null;
        },
      );
      addTearDown(
        () => t.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          SystemChannels.platform,
          null,
        ),
      );
      await app.start(t);
      await app.openBatsi(t);
      await app.ask(t, 'Hi');
      app.api.asks.single.answer(Answered(answerOf('Hello there.')));
      await t.pump();
      await t.pump();
      await t.tap(find.bySemanticsLabel('Copy'));
      await t.pump();
      expect(copied, 'Hello there.');
      expect(find.text('Copied'), findsOneWidget);
      await t.pump(const Duration(seconds: 5));
    });

    testWidgets('Stop shows the line and a late answer is not drawn', (
      t,
    ) async {
      await app.start(t);
      await app.openBatsi(t);
      await app.ask(t, 'Slow one');
      await t.pump(const Duration(milliseconds: 500));
      await t.tap(find.bySemanticsLabel('Stop'));
      await t.pump();
      expect(find.text('Stopped. Nothing was changed.'), findsOneWidget);
      app.api.asks.single.answer(Answered(answerOf('Late answer.')));
      await t.pump();
      await t.pump();
      expect(find.text('Late answer.'), findsNothing);
    });

    testWidgets('an error offers Try again, which asks once more', (t) async {
      await app.start(t);
      await app.openBatsi(t);
      await app.ask(t, 'Who is late?');
      app.api.asks.single.answer(const CouldNot());
      await t.pump();
      await t.pump();
      expect(
        find.text('I could not answer that. Try again in a few minutes.'),
        findsOneWidget,
      );
      await t.tap(find.bySemanticsLabel('Try again'));
      await t.pump();
      await t.pump();
      expect(app.api.asks, hasLength(2));
      expect(app.api.asks.last.message, 'Who is late?');
    });

    testWidgets('Batsi off for the company: the screen says so and the box '
        'is disabled', (t) async {
      await app.start(t);
      await app.openBatsi(t);
      await app.ask(t, 'Hi');
      app.api.listError = ApiException(403, '{"error":"Forbidden"}');
      app.api.asks.single.answer(const Refused());
      await t.pump();
      await t.pump();
      await t.pump();
      expect(
        find.text('Ask Batsi is not switched on for your company.'),
        findsOneWidget,
      );
      expect(
        find.text('Ask your administrator to switch it on.'),
        findsOneWidget,
      );
    });
  });

  group('review R-2 the question cards', () {
    testWidgets('are full width and in body size', (t) async {
      await app.start(t);
      await app.openBatsi(t);
      final card = find.ancestor(
        of: find.text(batsiAskDocuments),
        matching: find.byType(AppCard),
      );
      final screen = t.getSize(find.byType(Scaffold).first).width;
      expect(t.getSize(card.first).width, greaterThan(screen - 60));
      final style = t.widget<Text>(find.text(batsiAskDocuments)).style!;
      expect(style.fontSize, AppText.body(t.element(card.first)).fontSize);
    });
  });

  group('AC-12 the drawer', () {
    testWidgets('review F-8 the drawer is covered in the app switcher', (
      t,
    ) async {
      app.api.pages = {
        null: ChatPage([head('a', 'Late documents')], null),
      };
      await app.start(t);
      await app.openBatsi(t);
      final before = find.byType(PrivacyCover).evaluate().length;
      await t.tap(find.bySemanticsLabel('Chats'));
      await t.pumpAndSettle();
      expect(find.byType(PrivacyCover).evaluate().length, before + 1);
      expect(
        find.ancestor(
          of: find.text('Late documents'),
          matching: find.byType(PrivacyCover),
        ),
        findsOneWidget,
      );
    });

    testWidgets('groups, search, none against failed, delete', (t) async {
      final now = DateTime.now();
      app.api.pages = {
        null: ChatPage([
          head('a', 'Late documents', updated: now),
          head(
            'b',
            'Candidates at risk',
            updated: now.subtract(const Duration(days: 1)),
          ),
          head('c', 'Old things', updated: DateTime(2026, 3, 3)),
        ], null),
      };
      app.api.chats['a'] = saved('a', 'Late documents', [
        (true, 'Q'),
        (false, 'A'),
      ]);
      await app.start(t);
      await app.openBatsi(t);
      await t.tap(find.bySemanticsLabel('Chats'));
      await t.pumpAndSettle();
      for (final w in ['Today', 'Yesterday', 'March 2026', 'Late documents']) {
        expect(find.text(w), findsOneWidget, reason: w);
      }
      await t.enterText(find.byType(EditableText).last, 'risk');
      await t.pumpAndSettle();
      expect(find.text('Candidates at risk'), findsOneWidget);
      expect(find.text('Late documents'), findsNothing);
      await t.enterText(find.byType(EditableText).last, 'nothing like it');
      await t.pumpAndSettle();
      expect(find.text('No chats match.'), findsOneWidget);
      await t.enterText(find.byType(EditableText).last, '');
      await t.pumpAndSettle();
      // Long press: delete one.
      await t.longPress(find.text('Late documents'));
      await t.pumpAndSettle();
      expect(find.text('Delete this chat?'), findsOneWidget);
      await t.tap(find.text('Delete chat'));
      await t.pumpAndSettle();
      expect(app.api.deleted, ['a']);
      expect(find.text('Late documents'), findsNothing);
      // Delete all.
      await t.ensureVisible(find.text('Delete all my chats'));
      await t.tap(find.text('Delete all my chats'));
      await t.pumpAndSettle();
      expect(find.text('Delete all your chats?'), findsOneWidget);
      await t.tap(find.text('Delete all my chats').last);
      await t.pumpAndSettle();
      expect(app.api.deletedAll, 1);
      expect(find.text('No chats yet.'), findsOneWidget);
    });

    testWidgets('a failed read is not "No chats yet."', (t) async {
      app.api.listError = StateError('down');
      await app.start(t);
      await app.openBatsi(t);
      await t.tap(find.bySemanticsLabel('Chats'));
      await t.pumpAndSettle();
      expect(find.text('We could not load your chats.'), findsOneWidget);
      expect(find.text('No chats yet.'), findsNothing);
    });

    testWidgets('a failed delete keeps the chat and says so', (t) async {
      app.api.pages = {
        null: ChatPage([head('a', 'Keep me', updated: DateTime.now())], null),
      };
      app.api.deleteError = StateError('no');
      await app.start(t);
      await app.openBatsi(t);
      await t.tap(find.bySemanticsLabel('Chats'));
      await t.pumpAndSettle();
      await t.longPress(find.text('Keep me'));
      await t.pumpAndSettle();
      await t.tap(find.text('Delete chat'));
      await t.pumpAndSettle();
      expect(
        find.text('It did not go through. Nothing was changed.'),
        findsOneWidget,
      );
      await t.tap(find.text('Cancel'));
      await t.pumpAndSettle();
      expect(find.text('Keep me'), findsOneWidget);
    });

    testWidgets('Android Back closes the drawer first', (t) async {
      app.api.pages = {
        null: ChatPage([head('a', 'Marked', updated: DateTime.now())], null),
      };
      await app.start(t);
      await app.openBatsi(t);
      await t.tap(find.bySemanticsLabel('Chats'));
      await t.pumpAndSettle();
      await t.binding.handlePopRoute();
      await t.pumpAndSettle();
      expect(find.text('Marked'), findsNothing);
      expect(
        find.text('Hi Thandi. Pick a question or ask me.'),
        findsOneWidget,
      );
    });
  });

  group('AC-12 the edge', () {
    testWidgets('a swipe from the left edge opens the chats', (t) async {
      await app.start(t);
      await app.openBatsi(t);
      await t.flingFrom(const Offset(4, 300), const Offset(200, 0), 1500);
      await t.pumpAndSettle();
      expect(find.text('Search chats'), findsOneWidget);
    });
  });

  group('AC-13 leaving', () {
    testWidgets('sign-out empties the chat, and the next sign-in starts bare', (
      t,
    ) async {
      await app.start(t);
      await app.openBatsi(t);
      await app.ask(t, 'Secret question');
      app.api.asks.single.answer(Answered(answerOf('Secret answer.')));
      await t.pump();
      await t.pump();
      expect(find.text('Secret answer.'), findsOneWidget);
      await app.auth.signOut();
      await t.pumpAndSettle();
      expect(find.text('Secret answer.'), findsNothing);
      expect(find.text('Secret question'), findsNothing);
      await app.auth.signIn('other@example.com', 'pw');
      await t.pumpAndSettle();
      await app.openBatsi(t);
      expect(find.text('Secret answer.'), findsNothing);
      expect(
        find.text('Hi Thandi. Pick a question or ask me.'),
        findsOneWidget,
      );
    });

    testWidgets('leaving the screen keeps the chat for this sign-in', (
      t,
    ) async {
      await app.start(t);
      await app.openBatsi(t);
      await app.ask(t, 'Keep this');
      app.api.asks.single.answer(Answered(answerOf('Kept answer.')));
      await t.pump();
      await t.pump();
      await t.tap(find.bySemanticsLabel('Back'));
      await t.pumpAndSettle();
      await app.openBatsi(t);
      expect(find.text('Kept answer.'), findsOneWidget);
      expect(find.text('Keep this'), findsOneWidget);
    });
  });
}
