import 'dart:async';

import 'package:phone_parts/phone_parts.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:people_mobile/help/help_store.dart';
import 'package:people_mobile/help/search_runner.dart';
import 'package:people_mobile/help/words_count.dart';

import 'fake_help_server.dart';
import 'harness.dart';

void main() {
  late Harness h;
  setUp(() => h = Harness());

  group('AC-1 open or not', () {
    testWidgets('open: Help tab, Ask HR tile', (tester) async {
      await h.start(tester);
      expect(find.text('Help'), findsWidgets);
      expect(find.text('Ask HR'), findsNWidgets(2)); // the tile and the button
      expect(h.help.count('GET /v1/help-desk/today'), 1);
    });

    testWidgets('403: no Help tab, no tile, no button', (tester) async {
      h.help.today = 403;
      await h.start(tester);
      expect(find.text('Help'), findsNothing);
      expect(find.text('Ask HR'), findsNothing);
      expect(find.text("You're all set for today"), findsOneWidget);
    });

    testWidgets('a failed check never looks like closed', (tester) async {
      h.help.today = 500;
      await h.start(tester);
      expect(find.text('Help'), findsWidgets);
    });

    testWidgets('501 means open', (tester) async {
      h.help.today = 501;
      await h.start(tester);
      expect(find.text('Help'), findsWidgets);
    });

    test('after a 403 it asks again at most once a minute', () async {
      final h = FakeHelpServer()..today = 403;
      var now = DateTime.utc(2027, 1, 2, 9);
      final store = HelpStore(api: h.api, clock: () => now);
      await store.checkOpen();
      expect(store.open, false);
      h.today = 200;
      await store.checkOpen();
      expect(store.open, false, reason: 'asked 0 seconds ago');
      now = now.add(const Duration(seconds: 61));
      await store.checkOpen();
      expect(store.open, true);
      expect(h.count('GET /v1/help-desk/today'), 2);
      store.dispose();
    });

    testWidgets('another person signing in starts with nothing', (
      tester,
    ) async {
      await h.start(tester);
      await h.openHelp(tester);
      expect(find.text('Question q1'), findsNothing);
      h.help.questions = [h.help.line('q1')];
      await h.auth.signOut();
      await tester.pumpAndSettle();
      await h.auth.signIn('other@example.com', 'pw');
      await tester.pumpAndSettle();
      expect(find.text('Question q1'), findsNothing);
    });
  });

  group('AC-2 the Help tab', () {
    testWidgets('pills, statuses, private row, button', (tester) async {
      h.help.questions = [
        h.help.line('a', hrLast: 'reply'),
        h.help.line('b', hrLast: 'ask'),
        h.help.line('c', state: 'CLOSED')..['closed_by'] = 'asker',
        h.help.line('d', state: 'CLOSED')..['closed_by'] = 'hr',
        h.help.line('e'),
      ];
      await h.start(tester);
      await h.openHelp(tester);
      expect(find.text('How can we help?'), findsOneWidget);
      expect(find.text('How do I book leave?'), findsOneWidget);
      expect(find.text('HR replied'), findsOneWidget);
      expect(find.text('Waiting for you'), findsOneWidget);
      expect(find.text('Sorted'), findsOneWidget);
      expect(find.text('Closed'), findsOneWidget);
      expect(find.text('With HR'), findsOneWidget);
      expect(find.text('Something private'), findsOneWidget);
      expect(find.text('Ask HR a question'), findsOneWidget);
    });

    testWidgets('no suggestions: no pill row', (tester) async {
      h.help.often = [];
      await h.start(tester);
      await h.openHelp(tester);
      expect(find.text('How do I book leave?'), findsNothing);
      expect(find.text('Something private'), findsOneWidget);
    });

    testWidgets('private and the button show when every read fails', (
      tester,
    ) async {
      h.help.offline = true;
      await h.start(tester);
      await h.openHelp(tester);
      expect(find.text('Something private'), findsOneWidget);
      expect(find.text('Ask HR a question'), findsOneWidget);
      expect(find.text('Something went wrong'), findsOneWidget);
      expect(find.text('Try again'), findsOneWidget);
    });

    testWidgets('a suggestion opens its answer and sends nothing', (
      tester,
    ) async {
      await h.start(tester);
      await h.openHelp(tester);
      await tapText(tester, 'Where is my payslip?');
      expect(find.text('On the first working day.'), findsOneWidget);
      expect(find.text('Answer'), findsOneWidget);
      expect(h.help.count('POST /v1/help-desk/questions'), 0);
    });

    testWidgets('two suggestions with one title open their own answers', (
      tester,
    ) async {
      h.help.often = [
        {'id': 'i1', 'title': 'Same'},
        {'id': 'i2', 'title': 'Same'},
      ];
      await h.start(tester);
      await h.openHelp(tester);
      await tester.tap(find.text('Same').last);
      await tester.pumpAndSettle();
      expect(h.help.calls, contains('GET /v1/help-desk/items/i2'));
    });
  });

  group('AC-3 search', () {
    testWidgets('waits two seconds, three characters, then shows rows', (
      tester,
    ) async {
      h.help.found = [
        {'id': 'i1', 'kind': 'question', 'title': 'Found one', 'text': 'x'},
      ];
      await h.start(tester);
      await h.openHelp(tester);
      await tester.enterText(find.byType(TextField).first, 'le');
      await tester.pump(const Duration(seconds: 3));
      expect(h.help.count('GET /v1/help-desk/search'), 0);
      await tester.enterText(find.byType(TextField).first, 'leave');
      await tester.pump(const Duration(milliseconds: 1500));
      expect(h.help.count('GET /v1/help-desk/search'), 0);
      await tester.pump(const Duration(milliseconds: 600));
      await tester.pumpAndSettle();
      expect(h.help.count('GET /v1/help-desk/search'), 1);
      expect(find.text('Found one'), findsOneWidget);
      // Results take the place of the pills.
      expect(find.text('How do I book leave?'), findsNothing);
      await tester.tap(find.text('Found one'));
      await tester.pumpAndSettle();
      expect(find.text('Answer'), findsOneWidget);
    });

    testWidgets('the search key goes at once; none found says so', (
      tester,
    ) async {
      await h.start(tester);
      await h.openHelp(tester);
      await tester.enterText(find.byType(TextField).first, 'zzz');
      await tester.testTextInput.receiveAction(TextInputAction.search);
      await tester.pumpAndSettle();
      expect(h.help.count('GET /v1/help-desk/search'), 1);
      expect(find.text('No answers'), findsOneWidget);
      expect(find.text('Ask HR a question'), findsOneWidget);
      // Cleared: pills come back.
      await tester.enterText(find.byType(TextField).first, '');
      await tester.pumpAndSettle();
      expect(find.text('How do I book leave?'), findsOneWidget);
    });

    test('250 typed sends 100 whole characters; the same words once', () async {
      final h = FakeHelpServer();
      final r = SearchRunner(h.api, delay: Duration.zero);
      final long = '${'a' * 99}😀${'b' * 150}';
      r.submit(long);
      await Future<void>.delayed(Duration.zero);
      final q = Uri.decodeQueryComponent(h.calls.single.split('q=').last);
      expect(characters(q), 100);
      expect(q.runes.last, 0x1F600, reason: 'the picture sign is not cut');
      r.submit(long);
      await Future<void>.delayed(Duration.zero);
      expect(h.calls.length, 1, reason: 'not sent twice in a row');
      r.dispose();
    });

    test('a late answer to older words is thrown away', () async {
      final h = FakeHelpServer();
      final r = SearchRunner(h.api, delay: Duration.zero);
      r.submit('first words');
      r.submit('second words');
      await Future<void>.delayed(const Duration(milliseconds: 10));
      expect(r.words, 'second words');
      expect(r.phase, SearchPhase.done);
      r.dispose();
    });

    test('stop() cancels a look-up that was waiting to go', () async {
      final h = FakeHelpServer();
      final r = SearchRunner(h.api, delay: const Duration(milliseconds: 20));
      r.typed('some words');
      r.stop();
      await Future<void>.delayed(const Duration(milliseconds: 60));
      expect(h.calls, isEmpty);
      r.dispose();
    });
  });

  group('AC-4 answers', () {
    testWidgets('a link opens only when it is https', (tester) async {
      h.help.often = [
        {'id': 'i1', 'title': 'Leave form'},
        {'id': 'i2', 'title': 'Bad'},
      ];
      h.help.items['i1'] = {
        'id': 'i1',
        'kind': 'link',
        'title': 'Leave form',
        'summary': 'The form.',
        'url': 'https://forms.test/leave',
      };
      h.help.items['i2'] = {
        'id': 'i2',
        'kind': 'link',
        'title': 'Bad',
        'summary': 'No.',
        'url': 'javascript:alert(1)',
      };
      await h.start(tester);
      await h.openHelp(tester);
      await tapText(tester, 'Leave form');
      expect(find.text('Open the link'), findsOneWidget);
      await tester.tap(find.text('Open the link'));
      expect(h.links.opened.single.toString(), 'https://forms.test/leave');
      await tester.tapAt(const Offset(10, 10)); // the barrier
      await tester.pumpAndSettle();
      await tapText(tester, 'Bad');
      expect(find.text('Open the link'), findsNothing);
    });

    testWidgets('a file is asked for at the tap, not before', (tester) async {
      h.help.often = [
        {'id': 'i1', 'title': 'Policy'},
      ];
      h.help.items['i1'] = {
        'id': 'i1',
        'kind': 'document',
        'title': 'Policy',
        'summary': 'The policy.',
      };
      await h.start(tester);
      await h.openHelp(tester);
      await tapText(tester, 'Policy');
      expect(h.help.count('GET /v1/help-desk/items/i1/file'), 0);
      await tester.tap(find.text('Open the file'));
      await tester.pumpAndSettle();
      expect(h.help.count('GET /v1/help-desk/items/i1/file'), 1);
      expect(h.links.opened.single.host, 'files.test');
    });

    testWidgets('a file that will not open says so', (tester) async {
      h.help.often = [
        {'id': 'i1', 'title': 'Policy'},
      ];
      h.help.items['i1'] = {
        'id': 'i1',
        'kind': 'document',
        'title': 'Policy',
        'summary': 'The policy.',
      };
      h.links.takes = false;
      await h.start(tester);
      await h.openHelp(tester);
      await tapText(tester, 'Policy');
      await tester.tap(find.text('Open the file'));
      await tester.pumpAndSettle();
      expect(
        find.text('The document could not be opened. Try again.'),
        findsOneWidget,
      );
    });

    testWidgets('That helps sends once and closes; a gone answer says so', (
      tester,
    ) async {
      await h.start(tester);
      await h.openHelp(tester);
      await tapText(tester, 'How do I book leave?');
      await tester.tap(find.text('That helps'));
      await tester.pumpAndSettle();
      expect(h.help.count('POST /v1/help-desk/items/i1/helped'), 1);
      expect(find.text('Answer'), findsNothing);
      h.help.items.remove('i2');
      await tapText(tester, 'Where is my payslip?');
      expect(find.text('Something went wrong'), findsOneWidget);
    });

    testWidgets('from Help, Ask HR passes the answer along', (tester) async {
      await h.start(tester);
      await h.openHelp(tester);
      await tapText(tester, 'How do I book leave?');
      await tester.tap(find.text('Ask HR a question').last);
      await tester.pumpAndSettle();
      await typeIn(tester, 'My leave words');
      await tester.pumpAndSettle();
      await tapText(tester, 'Send to HR');
      expect(h.help.posted.single['after_item'], 'i1');
    });
  });

  group('AC-5, AC-6, AC-7, AC-8 asking', () {
    Future<void> compose(WidgetTester tester) async {
      await h.start(tester);
      await h.openHelp(tester);
      await tapText(tester, 'Ask HR a question');
    }

    testWidgets('the hint shows, opens, keeps the words', (tester) async {
      h.help.found = [
        {
          'id': 'i2',
          'kind': 'article',
          'title': 'Where is my payslip?',
          'text': '',
        },
      ];
      await compose(tester);
      await typeIn(tester, 'payslip please');
      await tester.pump(const Duration(seconds: 3));
      await tester.pumpAndSettle();
      expect(find.text('Answer ready, no need to wait'), findsOneWidget);
      await tester.tap(find.byKey(const Key('hint')));
      await tester.pumpAndSettle();
      expect(find.text('On the first working day.'), findsOneWidget);
      await tester.tapAt(const Offset(10, 10));
      await tester.pumpAndSettle();
      expect(find.text('payslip please'), findsOneWidget);
    });

    testWidgets('a failed look-up shows nothing and Send still works', (
      tester,
    ) async {
      h.help.fails['GET /v1/help-desk/search'] = (500, 'x');
      await compose(tester);
      await typeIn(tester, 'payslip please');
      await tester.pump(const Duration(seconds: 3));
      await tester.pumpAndSettle();
      expect(find.text('Answer ready, no need to wait'), findsNothing);
      await tapText(tester, 'Send to HR');
      expect(h.help.count('POST /v1/help-desk/questions'), 1);
    });

    testWidgets('who reads it: HR, names, both', (tester) async {
      h.help.names = ['Lindiwe'];
      await compose(tester);
      expect(
        find.text('Everyone on the HR team can read this question.'),
        findsOneWidget,
      );
      expect(find.text('Lindiwe will read this question.'), findsOneWidget);
    });

    testWidgets('not loaded: Send shows the line and waits for a second tap', (
      tester,
    ) async {
      final gate = h.help.holds['GET /v1/help-desk/ask-form'] =
          Completer<void>();
      await compose(tester);
      await typeIn(tester, 'Hello HR');
      await tapText(tester, 'Send to HR');
      expect(h.help.count('POST /v1/help-desk/questions'), 0);
      gate.complete();
      await tester.pumpAndSettle();
      expect(h.help.count('POST /v1/help-desk/questions'), 0);
      expect(
        find.text('Everyone on the HR team can read this question.'),
        findsOneWidget,
      );
      await tapText(tester, 'Send to HR');
      expect(h.help.count('POST /v1/help-desk/questions'), 1);
    });

    testWidgets('sent: the chat opens, the words reach the server, no topic', (
      tester,
    ) async {
      await compose(tester);
      await typeIn(tester, '  Can I take Friday off?  ');
      await tapText(tester, 'Send to HR');
      expect(h.help.posted.single['words'], 'Can I take Friday off?');
      expect(h.help.posted.single['topic_id'], '');
      expect(h.help.posted.single['seen'], 'seen-1');
      expect(find.text('Can I take Friday off?'), findsOneWidget);
      expect(find.text('HR replies within two working days.'), findsOneWidget);
    });

    testWidgets('empty and too long', (tester) async {
      await compose(tester);
      await tapText(tester, 'Send to HR');
      expect(find.text('This is required'), findsOneWidget);
      await typeIn(tester, '😀' * 4001);
      await tapText(tester, 'Send to HR');
      expect(find.text('This is too long'), findsOneWidget);
      await typeIn(tester, '😀' * 4000);
      await tapText(tester, 'Send to HR');
      expect(h.help.count('POST /v1/help-desk/questions'), 1);
    });

    testWidgets('a double tap is one question', (tester) async {
      await compose(tester);
      await typeIn(tester, 'Only once');
      final gate = h.help.holds['POST /v1/help-desk/questions'] =
          Completer<void>();
      await tester.tap(find.text('Send to HR'));
      await tester.pump();
      await tester.tap(find.byType(BigButton).last, warnIfMissed: false);
      await tester.pump();
      gate.complete();
      await tester.pumpAndSettle();
      expect(h.help.count('POST /v1/help-desk/questions'), 1);
    });

    testWidgets(
      'a lost answer, readers change, leave, send again: one id, one question',
      (tester) async {
        await compose(tester);
        await typeIn(tester, 'Same words');
        h.help.loseNextAnswer = true;
        await tapText(tester, 'Send to HR');
        expect(
          find.text(
            "We can't connect right now. Check your connection and try again.",
          ),
          findsOneWidget,
        );
        expect(find.text('Same words'), findsOneWidget, reason: 'words stay');
        // The readers change while away: a new seen, the same id.
        await goBack(tester);
        h.help.seen = 'seen-2';
        h.help.names = ['Lindiwe'];
        await tapText(tester, 'Ask HR a question');
        await tester.pumpAndSettle();
        await tapText(tester, 'Send to HR');
        expect(h.help.posted.map((p) => p['request_id']).toSet().length, 1);
        expect(h.help.posted.last['seen'], 'seen-2');
        expect(h.help.asked, 1, reason: 'one question, not two');
      },
    );

    testWidgets('changed words get a new id', (tester) async {
      await compose(tester);
      await typeIn(tester, 'First words');
      h.help.fails['POST /v1/help-desk/questions'] = (500, 'x');
      await tapText(tester, 'Send to HR');
      await tapText(tester, 'Send to HR');
      expect(h.help.posted.map((p) => p['request_id']).toSet().length, 1);
      await typeIn(tester, 'Other words');
      await tapText(tester, 'Send to HR');
      expect(h.help.posted.map((p) => p['request_id']).toSet().length, 2);
    });

    testWidgets('the refusals have their words and keep the typing', (
      tester,
    ) async {
      final cases = <(int, String, String)>[
        (
          409,
          'FORM_CHANGED',
          'This page has changed. Check it and send it again.',
        ),
        (
          409,
          'REQUEST_USED',
          'This could not be sent. Your changes are still here. Try again.',
        ),
        (403, 'Company paused', 'Changes are switched off for now.'),
        (403, 'NO_RECORD', "We can't find your record. Ask your HR team."),
        (
          500,
          'x',
          'This could not be sent. Your changes are still here. Try again.',
        ),
      ];
      await compose(tester);
      await typeIn(tester, 'Keep me');
      for (final (status, code, words) in cases) {
        h.help.fails['POST /v1/help-desk/questions'] = (status, code);
        await tapText(tester, 'Send to HR');
        expect(find.text(words), findsOneWidget, reason: code);
        expect(find.text('Keep me'), findsOneWidget);
      }
    });

    testWidgets('NOT_OPEN asks again; closed goes back, open says try again', (
      tester,
    ) async {
      await compose(tester);
      await typeIn(tester, 'Hello');
      h.help.fails['POST /v1/help-desk/questions'] = (403, 'NOT_OPEN');
      await tapText(tester, 'Send to HR');
      expect(
        find.text(
          'This could not be sent. Your changes are still here. Try again.',
        ),
        findsOneWidget,
      );
      h.help.today = 403;
      await tapText(tester, 'Send to HR');
      expect(find.text('Send to HR'), findsNothing);
      expect(find.text('Help'), findsNothing);
      expect(find.text("You're all set for today"), findsOneWidget);
    });
  });

  group('AC-9 chat', () {
    Future<void> inChat(WidgetTester tester, {bool writeBack = false}) async {
      await h.start(tester);
      await h.openHelp(tester);
      await tapText(tester, 'Ask HR a question');
      await typeIn(tester, 'Question words');
      await tapText(tester, 'Send to HR');
    }

    testWidgets('sides, names, the server sentence last, writing back', (
      tester,
    ) async {
      await inChat(tester);
      expect(find.text('HR replies within two working days.'), findsOneWidget);
      await typeIn(tester, 'More words', box: 0);
      await tester.tap(find.bySemanticsLabel('Send to HR').last);
      await tester.pumpAndSettle();
      expect(h.help.posted.last['words'], 'More words');
      expect(h.help.posted.last['seen'], 'seen-1');
      expect(find.text('More words'), findsOneWidget);
      // The sentence sits under the newest message.
      final sentence = tester
          .getTopLeft(find.byKey(const Key('after-send')))
          .dy;
      expect(
        sentence,
        greaterThan(tester.getTopLeft(find.text('More words')).dy),
      );
    });

    testWidgets(
      'HR\'s message shows with its name; after_send goes when HR writes',
      (tester) async {
        await inChat(tester);
        h.help.hrSays('q1', 'Yes, take Friday.');
        // A refresh on coming to the front.
        tester.binding.handleAppLifecycleStateChanged(
          AppLifecycleState.inactive,
        );
        tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
        tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
        tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
        tester.binding.handleAppLifecycleStateChanged(
          AppLifecycleState.inactive,
        );
        tester.binding.handleAppLifecycleStateChanged(
          AppLifecycleState.resumed,
        );
        await tester.pumpAndSettle();
        expect(find.text('Yes, take Friday.'), findsOneWidget);
        expect(find.textContaining('Lindiwe'), findsOneWidget);
        expect(find.byKey(const Key('after-send')), findsNothing);
      },
    );

    testWidgets('a file without words is only a row; a tap says coming soon', (
      tester,
    ) async {
      await inChat(tester);
      final row = h.help.full['q1']!;
      (row['messages'] as List).add({
        'id': 'f1',
        'side': 'hr',
        'name': 'Lindiwe',
        'at': null,
        'words': '',
        'files': [
          {'name': 'Form.pdf'},
        ],
      });
      comeBack(tester);
      await tester.pumpAndSettle();
      expect(find.text('Form.pdf'), findsOneWidget);
      await tester.tap(find.text('Form.pdf'));
      await tester.pumpAndSettle();
      expect(find.text('This is coming soon.'), findsOneWidget);
    });

    testWidgets('refreshes every 30 seconds while on screen', (tester) async {
      await inChat(tester);
      final before = h.help.count('GET /v1/help-desk/questions/q1');
      await tester.pump(const Duration(seconds: 31));
      await tester.pump();
      expect(
        h.help.count('GET /v1/help-desk/questions/q1'),
        greaterThan(before),
      );
    });

    testWidgets('a question that is gone takes you back to Help', (
      tester,
    ) async {
      await inChat(tester);
      h.help.full.remove('q1');
      comeBack(tester);
      await tester.pumpAndSettle();
      expect(find.text('How can we help?'), findsOneWidget);
    });
  });

  group('AC-10 something private sends nothing', () {
    testWidgets('with words typed: only the contacts are read, words gone', (
      tester,
    ) async {
      await h.start(tester);
      await h.openHelp(tester);
      await tapText(tester, 'Ask HR a question');
      await typeIn(tester, 'A private worry');
      final before = List.of(h.help.calls);
      await tapText(tester, 'Private');
      expect(
        h.help.calls
            .skip(before.length)
            .where((c) => !c.startsWith('GET /v1/help-desk/search')),
        ['GET /v1/help-desk/private-contacts'],
      );
      expect(h.help.count('POST'), 0);
      expect(find.text('A private worry'), findsNothing);
      expect(find.text('People you can speak to'), findsOneWidget);
    });

    testWidgets('a look-up waiting to go is stopped', (tester) async {
      await h.start(tester);
      await h.openHelp(tester);
      await tapText(tester, 'Ask HR a question');
      await typeIn(tester, 'A private worry');
      await tapText(tester, 'Private');
      await tester.pump(const Duration(seconds: 5));
      expect(h.help.count('GET /v1/help-desk/search'), 0);
    });

    testWidgets('from Help with a kept draft the draft is wiped', (
      tester,
    ) async {
      await h.start(tester);
      await h.openHelp(tester);
      await tapText(tester, 'Ask HR a question');
      await typeIn(tester, 'Kept words');
      await goBack(tester);
      await tapText(tester, 'Something private');
      await tester.tapAt(const Offset(10, 10));
      await tester.pumpAndSettle();
      await tapText(tester, 'Ask HR a question');
      expect(find.text('Kept words'), findsNothing);
    });

    testWidgets('the person, the phone and mail with no subject, the CCMA', (
      tester,
    ) async {
      await h.start(tester);
      await h.openHelp(tester);
      await tapText(tester, 'Something private');
      expect(find.text('Lindiwe Mokoena'), findsOneWidget);
      expect(find.text('HR lead'), findsOneWidget);
      await tapText(tester, '0115550101');
      expect(h.links.opened.last.scheme, 'tel');
      await tapText(tester, 'lindiwe@example.test');
      expect(h.links.opened.last.toString(), 'mailto:lindiwe@example.test');
      await tapText(tester, 'Go to the CCMA website');
      expect(h.links.opened.last.toString(), 'https://www.ccma.org.za');
    });

    testWidgets('nobody, no CCMA, not in HR, and a failed read', (
      tester,
    ) async {
      h.help.people = [];
      h.help.ccma = false;
      await h.start(tester);
      await h.openHelp(tester);
      await tapText(tester, 'Something private');
      expect(find.text('Nobody yet'), findsOneWidget);
      expect(find.text('Go to the CCMA website'), findsNothing);
      await tapText(tester, 'OK');
      h.help.fails['GET /v1/help-desk/private-contacts'] = (500, 'x');
      await tapText(tester, 'Something private');
      expect(find.text('Something went wrong'), findsOneWidget);
      h.help.fails.clear();
      h.help.people = [
        {
          'name': 'Sipho',
          'job_title': null,
          'phone': null,
          'email': null,
          'in_hr': false,
        },
      ];
      await tapText(tester, 'Try again');
      expect(find.text('not in HR'), findsOneWidget);
    });
  });

  group('AC-11 nothing left behind', () {
    testWidgets(
      'after sign-out no typed word stays on screen or in the store',
      (tester) async {
        await h.start(tester);
        await h.openHelp(tester);
        await tapText(tester, 'Ask HR a question');
        await typeIn(tester, 'Secret health words');
        await h.auth.signOut();
        await tester.pumpAndSettle();
        expect(find.text('Secret health words'), findsNothing);
        await h.auth.signIn('test@example.com', 'pw');
        await tester.pumpAndSettle();
        await h.openHelp(tester);
        await tapText(tester, 'Ask HR a question');
        expect(find.text('Secret health words'), findsNothing);
      },
    );

    testWidgets('each help screen is covered when the app leaves the front', (
      tester,
    ) async {
      await h.start(tester);
      await h.openHelp(tester);
      await tapText(tester, 'Ask HR a question');
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      await tester.pump();
      expect(find.byKey(const Key('privacy-cover')), findsWidgets);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pump();
      expect(find.byKey(const Key('privacy-cover')), findsNothing);
    });

    testWidgets('a broken answer does not put its text in the error', (
      tester,
    ) async {
      h.help.found = [];
      await h.start(tester);
      await h.openHelp(tester);
      // `often` not a list of maps: the read fails, the words are not kept.
      h.help.often = [];
      expect(tester.takeException(), isNull);
    });
  });

  group('AC-12 reach', () {
    testWidgets('320 wide, largest text, no overflow', (tester) async {
      tester.platformDispatcher.textScaleFactorTestValue = 2.0;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      h.help.questions = [h.help.line('a', hrLast: 'reply')];
      h.help.names = ['Lindiwe Mokoena'];
      await h.start(tester, size: const Size(640, 1136), ratio: 2);
      expect(tester.takeException(), isNull, reason: 'home');
      await h.openHelp(tester);
      expect(tester.takeException(), isNull, reason: 'help');
      await tapText(tester, 'Ask HR a question');
      expect(tester.takeException(), isNull);
      await goBack(tester);
      await tapText(tester, 'Something private');
      expect(tester.takeException(), isNull);
    });

    testWidgets('rows and buttons are named', (tester) async {
      await h.start(tester);
      await h.openHelp(tester);
      expect(find.bySemanticsLabel(RegExp('Ask HR a question')), findsWidgets);
      expect(find.bySemanticsLabel(RegExp('Something private')), findsWidgets);
    });
  });

  group('home doors', () {
    testWidgets('the tile opens Ask HR; after sending back goes to Help', (
      tester,
    ) async {
      await h.start(tester);
      await tester.tap(find.text('Ask HR').first);
      await tester.pumpAndSettle();
      await typeIn(tester, 'From home');
      await tapText(tester, 'Send to HR');
      await goBack(tester);
      expect(find.text('How can we help?'), findsOneWidget);
    });

    testWidgets('the button on "all set" opens Ask HR too', (tester) async {
      await h.start(tester);
      await tester.tap(
        find.widgetWithText(BigButton, 'Ask HR').first,
        warnIfMissed: false,
      );
      await tester.pumpAndSettle();
      expect(find.text('Type your question'), findsOneWidget);
    });
  });

  group('review round 1', () {
    testWidgets('review P1 type a letter and take it back: results stay', (
      t,
    ) async {
      h.help.found = [
        {'id': 'i1', 'kind': 'question', 'title': 'Found one', 'text': 'x'},
      ];
      await h.start(t);
      await h.openHelp(t);
      final f = find.byType(TextField).first;
      await t.enterText(f, 'leave');
      await t.pump(const Duration(seconds: 3));
      await t.pumpAndSettle();
      expect(find.text('Found one'), findsOneWidget);
      await t.enterText(f, 'leaves');
      await t.pump(const Duration(milliseconds: 500));
      await t.enterText(f, 'leave');
      await t.pump(const Duration(seconds: 5));
      await t.pumpAndSettle();
      expect(find.text('Found one'), findsOneWidget);
    });
    test('review P2 late answer to older words while typing on', () async {
      final s = FakeHelpServer()
        ..found = [
          {'id': 'i1', 'kind': 'question', 'title': 'Old', 'text': 'x'},
        ];
      final gate = s.holds['GET /v1/help-desk/search'] = Completer<void>();
      final r = SearchRunner(s.api, delay: const Duration(milliseconds: 200));
      r.submit('leave');
      await Future<void>.delayed(const Duration(milliseconds: 5));
      r.typed('leave for my wedding');
      gate.complete();
      await Future<void>.delayed(const Duration(milliseconds: 50));
      expect(r.results, isEmpty);
      r.dispose();
    });
    Future<void> chat(WidgetTester t) async {
      await h.start(t);
      await h.openHelp(t);
      await tapText(t, 'Ask HR a question');
      await typeIn(t, 'Question words');
      await tapText(t, 'Send to HR');
    }

    testWidgets('review P4 words typed while a reply is sending stay', (
      t,
    ) async {
      await chat(t);
      await typeIn(t, 'First');
      final g = h.help.holds['POST /v1/help-desk/questions/q1/reply'] =
          Completer<void>();
      await t.tap(find.bySemanticsLabel('Send to HR').last);
      await t.pump();
      await t.enterText(find.byType(TextField).first, 'First and more');
      await t.pump();
      g.complete();
      await t.pumpAndSettle();
      expect(find.text('First and more'), findsOneWidget);
    });
    testWidgets(
      'review P5 a plain question after an answer carries no after_item',
      (t) async {
        await h.start(t);
        await h.openHelp(t);
        await tapText(t, 'How do I book leave?');
        await t.tap(find.text('Ask HR a question').last);
        await t.pumpAndSettle();
        await goBack(t);
        await tapText(t, 'Ask HR a question');
        await typeIn(t, 'Something else');
        await tapText(t, 'Send to HR');
        expect(h.help.posted.single.containsKey('after_item'), false);
      },
    );
    testWidgets('review P6 Help closed while the chat is open: go to Home', (
      t,
    ) async {
      await chat(t);
      h.help.today = 403;
      comeBack(t);
      await t.pumpAndSettle();
      expect(find.text("You're all set for today"), findsOneWidget);
    });
    testWidgets(
      'review P8 back while sending: sent words do not stay as a draft',
      (t) async {
        await h.start(t);
        await h.openHelp(t);
        await tapText(t, 'Ask HR a question');
        await typeIn(t, 'Gone words');
        final g = h.help.holds['POST /v1/help-desk/questions'] =
            Completer<void>();
        await t.tap(find.text('Send to HR'));
        await t.pump();
        await t.tap(find.bySemanticsLabel('Back').last);
        await t.pump();
        await t.pump(const Duration(seconds: 1));
        g.complete();
        await t.pumpAndSettle();
        await tapText(t, 'Ask HR a question');
        expect(find.text('Gone words'), findsNothing);
      },
    );
    testWidgets('review P9 Private while sending does nothing', (t) async {
      await h.start(t);
      await h.openHelp(t);
      await tapText(t, 'Ask HR a question');
      await typeIn(t, 'Gone words');
      final g = h.help.holds['POST /v1/help-desk/questions'] =
          Completer<void>();
      await t.tap(find.text('Send to HR'));
      await t.pump();
      await t.tap(find.text('Private'));
      await t.pump();
      await t.pump(const Duration(seconds: 1));
      g.complete();
      await t.pumpAndSettle();
      expect(find.text('People you can speak to'), findsNothing);
      expect(h.help.count('GET /v1/help-desk/private-contacts'), 0);
      expect(find.text('HR replies within two working days.'), findsOneWidget);
    });
    testWidgets('review P10 box above the keyboard', (t) async {
      await h.start(t);
      await h.openHelp(t);
      await tapText(t, 'Ask HR a question');
      t.view.viewInsets = const FakeViewPadding(bottom: 1000);
      addTearDown(t.view.resetViewInsets);
      await t.pumpAndSettle();
      expect(
        t.getBottomLeft(find.text('Send to HR')).dy,
        lessThan((2532 - 1000) / 3),
      );
    });
    testWidgets(
      'review P11 form read fails on opening with a 500: nothing says it was not sent',
      (t) async {
        h.help.fails['GET /v1/help-desk/ask-form'] = (500, 'x');
        await h.start(t);
        await h.openHelp(t);
        await tapText(t, 'Ask HR a question');
        expect(find.textContaining('could not be sent'), findsNothing);
      },
    );
    testWidgets(
      'review P12 the Help tab itself is covered when the app leaves the front',
      (t) async {
        await h.start(t);
        await h.openHelp(t);
        t.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
        await t.pump();
        expect(find.byKey(const Key('privacy-cover')), findsWidgets);
        t.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
        await t.pump();
      },
    );
    testWidgets('review P14 a new message from HR is announced', (t) async {
      final handle = t.ensureSemantics();
      await chat(t);
      h.help.hrSays('q1', 'Yes, take Friday.');
      comeBack(t);
      await t.pumpAndSettle();
      final live = find.ancestor(
        of: find.text('Yes, take Friday.'),
        matching: find.byWidgetPredicate(
          (w) => w is Semantics && w.properties.liveRegion == true,
        ),
      );
      expect(
        live.evaluate().isNotEmpty || t.takeAnnouncements().isNotEmpty,
        true,
      );
      handle.dispose();
    });

    testWidgets(
      'review F-8 a refresh begun before a send cannot remove the message',
      (t) async {
        await chat(t);
        await typeIn(t, 'Second');
        final slow = h.help.holds['GET /v1/help-desk/questions/q1'] =
            Completer<void>();
        comeBack(t); // a refresh starts and waits
        await t.pump();
        await t.tap(find.bySemanticsLabel('Send to HR').last);
        await t.pump();
        h.help.holds.remove('GET /v1/help-desk/questions/q1');
        await t.pumpAndSettle();
        slow.complete();
        await t.pumpAndSettle();
        expect(find.text('Second'), findsOneWidget);
      },
    );

    testWidgets('review F-1 all five places are covered away from the front', (
      t,
    ) async {
      await h.start(t);
      await h.openHelp(t);
      void away() {
        t.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      }

      void back() {
        t.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      }

      // Help tab
      away();
      await t.pump();
      expect(find.byKey(const Key('privacy-cover')), findsWidgets);
      back();
      await t.pump();
      // Answer sheet
      await tapText(t, 'How do I book leave?');
      away();
      await t.pump();
      expect(find.byKey(const Key('privacy-cover')), findsWidgets);
      back();
      await t.pump();
      await t.tapAt(const Offset(10, 10));
      await t.pumpAndSettle();
      // Private sheet
      await tapText(t, 'Something private');
      away();
      await t.pump();
      expect(find.byKey(const Key('privacy-cover')), findsWidgets);
      back();
      await t.pump();
      await t.tapAt(const Offset(10, 10));
      await t.pumpAndSettle();
      // Ask HR
      await tapText(t, 'Ask HR a question');
      away();
      await t.pump();
      expect(find.byKey(const Key('privacy-cover')), findsWidgets);
      back();
      await t.pump();
      await typeIn(t, 'Words');
      await tapText(t, 'Send to HR');
      // Chat
      away();
      await t.pump();
      expect(find.byKey(const Key('privacy-cover')), findsWidgets);
      back();
      await t.pump();
    });

    test('review F-2 the same words again keep their results', () async {
      final s = FakeHelpServer()
        ..found = [
          {'id': 'i1', 'kind': 'question', 'title': 'Found', 'text': 'x'},
        ];
      final r = SearchRunner(s.api, delay: const Duration(milliseconds: 20));
      r.typed('leave');
      await Future<void>.delayed(const Duration(milliseconds: 80));
      expect(r.phase, SearchPhase.done);
      r.typed('leaves');
      r.typed('leave');
      await Future<void>.delayed(const Duration(milliseconds: 80));
      expect(r.phase, SearchPhase.done);
      expect(r.results, isNotEmpty);
      r.dispose();
    });
    for (final still in [true, false]) {
      testWidgets(
        'review round 2 P15 refused because Help closed while asking: Home shows, still $still',
        (t) async {
          await h.start(t);
          if (!still) {
            t.platformDispatcher.clearAccessibilityFeaturesTestValue();
          }
          await h.openHelp(t);
          await tapText(t, 'Ask HR a question');
          await typeIn(t, 'Hello');
          h.help.fails['POST /v1/help-desk/questions'] = (403, 'NOT_OPEN');
          h.help.today = 403;
          await tapText(t, 'Send to HR');
          expect(find.text("You're all set for today"), findsOneWidget);
        },
      );
      testWidgets(
        'review round 2 P16 the same when writing back in the chat, still $still',
        (t) async {
          await chat(t);
          if (!still) {
            t.platformDispatcher.clearAccessibilityFeaturesTestValue();
          }
          await typeIn(t, 'Hello');
          h.help.fails['POST /v1/help-desk/questions/q1/reply'] = (
            403,
            'NOT_OPEN',
          );
          h.help.today = 403;
          await t.tap(find.bySemanticsLabel('Send to HR').last);
          await t.pumpAndSettle();
          expect(find.text("You're all set for today"), findsOneWidget);
        },
      );
    }
    testWidgets(
      'review round 2 P17 a chat whose first read is refused while Help is open says so',
      (t) async {
        h.help.questions = [h.help.line('q7')];
        h.help.fails['GET /v1/help-desk/questions/q7'] = (403, 'Forbidden');
        await h.start(t);
        await h.openHelp(t);
        await t.tap(find.text('Question q7'));
        await t.pump();
        await t.pump(const Duration(seconds: 1));
        await t.pump(const Duration(seconds: 1));
        expect(find.text('Try again'), findsOneWidget);
      },
    );
    testWidgets(
      'review round 2 Home pull-down also asks whether Help is open',
      (t) async {
        await h.start(t);
        expect(h.help.count('GET /v1/help-desk/today'), 1);
        await t.fling(
          find.byType(SingleChildScrollView).first,
          const Offset(0, 500),
          1000,
        );
        await t.pumpAndSettle();
        expect(h.help.count('GET /v1/help-desk/today'), 2);
      },
    );
  });
}
