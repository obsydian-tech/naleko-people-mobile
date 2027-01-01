import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:people_mobile/api/api_client.dart';
import 'package:people_mobile/batsi/batsi_api.dart';
import 'package:people_mobile/batsi/batsi_controller.dart';
import 'package:people_mobile/batsi/batsi_models.dart';
import 'package:people_mobile/batsi/batsi_words.dart';
import 'package:people_mobile/batsi/redact.dart';

import 'fake_batsi_api.dart';

/// The chat's logic with a pretend server. Time is the test's own: no wait is
/// real, and no AI is called.
class _Rig {
  _Rig({bool Function()? locked, this.onClosed}) : api = FakeBatsiApi() {
    chat = BatsiController(
      api: api,
      isLocked: locked ?? () => false,
      onClosed: onClosed,
    );
  }

  final FakeBatsiApi api;
  final VoidCallback? onClosed;
  late final BatsiController chat;

  List<String> get shown => [
    for (final m in chat.messages) '${m.mine ? 'me' : 'batsi'}:${m.text}',
  ];
}

Future<void> _let(WidgetTester t, [int seconds = 0]) async {
  await t.pump(Duration(seconds: seconds));
  await t.pump();
}

/// The Stop button listens a moment after a question left.
Future<void> _armed(WidgetTester t) =>
    t.pump(const Duration(milliseconds: 400));

void main() {
  group('AC-5 which door, and what is sent', () {
    testWidgets('a new chat: onboarding door, view today', (t) async {
      final r = _Rig();
      r.chat.send('Who is late?');
      await _let(t);
      final ask = r.api.asks.single;
      expect(ask.door, Door.onboarding);
      expect(ask.context, {'view': 'today'});
      expect(ask.chatId, isNull);
      ask.answer(Answered(answerOf('Two.')));
      await _let(t);
      r.chat.dispose();
    });

    testWidgets('the recruitment card: recruitment door', (t) async {
      final r = _Rig();
      r.chat.askCard('Which candidates are at risk?');
      await _let(t);
      expect(r.api.asks.single.door, Door.recruitment);
      expect(r.api.asks.single.context, {'view': 'recruitment'});
      r.api.asks.single.answer(Answered(answerOf('None.', chatId: 'chat_r')));
      await _let(t);
      // The chat stays on its door.
      r.chat.finishTyping();
      r.chat.send('And next week?');
      await _let(t);
      expect(r.api.asks.last.door, Door.recruitment);
      expect(r.api.asks.last.chatId, 'chat_r');
      r.chat.dispose();
    });

    testWidgets('an old chat follows its own mark', (t) async {
      final r = _Rig();
      r.api.chats['old_r'] = saved('old_r', 'Rec', [(true, 'Q'), (false, 'A')]);
      r.api.chats['old_o'] = saved('old_o', 'Onb', [(true, 'Q'), (false, 'A')]);
      await r.chat.openChat(head('old_r', 'Rec', door: Door.recruitment));
      r.chat.send('More?');
      await _let(t);
      expect(r.api.asks.last.door, Door.recruitment);
      expect(r.api.asks.last.chatId, 'old_r');
      r.api.asks.last.answer(Answered(answerOf('Yes.', chatId: 'old_r')));
      await _let(t);
      await r.chat.openChat(head('old_o', 'Onb'));
      r.chat.send('More?');
      await _let(t);
      expect(r.api.asks.last.door, Door.onboarding);
      expect(r.api.asks.last.context, {'view': 'today'});
      r.chat.dispose();
    });

    testWidgets('from a record: view person, and New chat clears it', (
      t,
    ) async {
      final r = _Rig();
      r.chat.looking = (id: 'emp_1', name: 'Zodwa Nkosi');
      r.chat.send('Is she ready?');
      await _let(t);
      expect(r.api.asks.single.context, {
        'view': 'person',
        'employeeId': 'emp_1',
      });
      r.api.asks.single.answer(Answered(answerOf('Yes.')));
      await _let(t);
      r.chat.newChat();
      expect(r.chat.looking, isNull);
      r.chat.send('Next?');
      await _let(t);
      expect(r.api.asks.last.context, {'view': 'today'});
      r.chat.dispose();
    });

    testWidgets('the cards: a real starter, a recruiter', (t) async {
      final api = FakeBatsiApi();
      final none = BatsiController(api: api);
      expect(none.cards(canRecruit: false), [
        "Who hasn’t sent their documents?",
      ]);
      final some = BatsiController(
        api: api,
        starter: () => const Starter('Ayesha Dlamini', 'Monday'),
      );
      expect(some.cards(canRecruit: true), [
        "Who hasn’t sent their documents?",
        'Is Ayesha Dlamini ready to start on Monday?',
        'Which candidates are at risk?',
      ]);
      none.dispose();
      some.dispose();
    });
  });

  group('AC-6 one question at a time', () {
    testWidgets('two fast taps make one call, later ones carry the chat id', (
      t,
    ) async {
      final r = _Rig();
      r.chat.send('First');
      r.chat.send('First');
      await _let(t);
      expect(r.api.asks, hasLength(1));
      r.api.asks.single.answer(Answered(answerOf('One.', chatId: 'chat_9')));
      await _let(t);
      r.chat.finishTyping();
      r.chat.send('Second');
      await _let(t);
      expect(r.api.asks.last.chatId, 'chat_9');
      r.api.asks.last.answer(Answered(answerOf('Two.', chatId: 'chat_9')));
      await _let(t);
      r.chat.finishTyping();
      r.chat.send('Third');
      await _let(t);
      expect(r.api.asks.last.chatId, 'chat_9');
      r.chat.dispose();
    });

    testWidgets(
      'empty or spaces do nothing; a tap right after Send is not Stop',
      (t) async {
        final r = _Rig();
        r.chat.send('   ');
        await _let(t);
        expect(r.api.asks, isEmpty);
        r.chat.send('Hi');
        await _let(t);
        r.chat.stop();
        expect(r.chat.thinking, isTrue);
        await _armed(t);
        r.chat.stop();
        expect(r.chat.thinking, isFalse);
        r.chat.dispose();
      },
    );
  });

  group('AC-9 Stop', () {
    testWidgets('a late answer is never drawn, nor in another chat', (t) async {
      final r = _Rig();
      r.api.chats['other'] = saved('other', 'Other', [
        (true, 'Q'),
        (false, 'A'),
      ]);
      r.chat.send('Slow one');
      await _let(t);
      await _armed(t);
      r.chat.stop();
      expect(r.shown.last, 'batsi:Stopped. Nothing was changed.');
      r.api.asks.single.answer(Answered(answerOf('Late!', chatId: 'late_1')));
      await _let(t);
      expect(r.shown.join(), isNot(contains('Late!')));
      expect(r.chat.chatId, isNull);
      // Another chat opened meanwhile gets nothing either.
      r.chat.send('Second');
      await _let(t);
      await _armed(t);
      r.chat.stop();
      await r.chat.openChat(head('other', 'Other'));
      r.api.asks.last.answer(Answered(answerOf('Later!', chatId: 'late_2')));
      await _let(t);
      expect(r.shown.join(), isNot(contains('Later!')));
      expect(r.chat.chatId, 'other');
      r.chat.dispose();
    });

    testWidgets('after Stop in a new chat the next question starts another', (
      t,
    ) async {
      final r = _Rig();
      r.chat.send('One');
      await _let(t);
      await _armed(t);
      r.chat.stop();
      r.chat.send('Two');
      await _let(t);
      expect(r.api.asks.last.chatId, isNull);
      r.chat.dispose();
    });

    testWidgets('Stop while typing shows the rest at once', (t) async {
      final r = _Rig();
      r.chat.send('Q');
      await _let(t);
      r.api.asks.single.answer(Answered(answerOf('All the words.')));
      await _let(t);
      expect(r.chat.typing, isTrue);
      r.chat.stop();
      expect(r.chat.typing, isFalse);
      expect(r.chat.messages.last.text, 'All the words.');
      r.chat.dispose();
    });
  });

  group('AC-10 every row', () {
    testWidgets('AI_DISABLED has no chat id; the next question starts new', (
      t,
    ) async {
      final r = _Rig();
      r.chat.send('Hi');
      await _let(t);
      r.api.asks.single.answer(
        Answered(answerOf('AI skipped', chatId: null, status: 'AI_DISABLED')),
      );
      await _let(t);
      expect(r.shown.last, 'batsi:AI skipped');
      expect(r.chat.chatId, isNull);
      r.chat.finishTyping();
      r.chat.send('Again');
      await _let(t);
      expect(r.api.asks.last.chatId, isNull);
      expect(r.chat.chats, isEmpty);
      r.chat.dispose();
    });

    testWidgets('403 then the list also 403: Batsi is off', (t) async {
      var closed = 0;
      final r = _Rig(onClosed: () => closed++);
      r.api.listError = ApiException(403, '{"error":"Forbidden"}');
      r.chat.send('Hi');
      await _let(t);
      r.api.asks.single.answer(const Refused());
      await _let(t);
      expect(r.chat.off, isTrue);
      expect(closed, 1);
      r.chat.send('More');
      await _let(t);
      expect(r.api.asks, hasLength(1), reason: 'the box is disabled');
      r.chat.dispose();
    });

    testWidgets('403 with the list working closes that chat only', (t) async {
      final r = _Rig();
      r.api.chats['rec'] = saved('rec', 'Rec', [(true, 'Q'), (false, 'A')]);
      r.chat.send('Hi');
      await _let(t);
      r.api.asks.single.answer(const Refused());
      await _let(t);
      expect(r.chat.off, isFalse);
      expect(r.shown.last, 'batsi:${batsiWords.error}');
      expect(r.chat.messages.last.note, Note.plain, reason: 'no Try again');
      await r.chat.openChat(head('rec', 'Rec', door: Door.recruitment));
      r.chat.send('Still works');
      await _let(t);
      expect(r.api.asks.last.chatId, 'rec');
      r.chat.dispose();
    });

    testWidgets('403 Company paused follows the paused rule', (t) async {
      final r = _Rig();
      r.chat.send('Hi');
      await _let(t);
      r.api.asks.single.answer(const Refused(paused: true));
      await _let(t);
      expect(r.shown.last, 'batsi:Changes are switched off for now.');
      expect(r.chat.off, isFalse);
      r.chat.dispose();
    });

    testWidgets('404 on an open chat: the question goes back in the box', (
      t,
    ) async {
      final r = _Rig();
      r.api.chats['c'] = saved('c', 'T', [(true, 'Q'), (false, 'A')]);
      await r.chat.openChat(head('c', 'T'));
      r.chat.send('Still there?');
      await _let(t);
      r.api.asks.single.answer(const ChatMissing());
      await _let(t);
      expect(r.chat.draft.text, 'Still there?');
      expect(r.chat.messages.last.note, Note.openFailed);
      expect(r.shown.last, 'batsi:We could not open this chat.');
      r.chat.dispose();
    });

    testWidgets('429: the limit in minutes, and no Try again', (t) async {
      final r = _Rig();
      r.chat.send('Hi');
      await _let(t);
      r.api.asks.single.answer(const HourlyLimit(61));
      await _let(t);
      expect(
        r.shown.last,
        'batsi:You have reached the hourly limit for questions. Try again in 2 minutes.',
      );
      expect(r.chat.messages.last.note, Note.plain);
      r.chat.dispose();
    });

    testWidgets('busy gateway, 500 and a second 401: error and Try again', (
      t,
    ) async {
      for (final outcome in <AskOutcome>[
        const CouldNot(),
        const SignInRefused(),
      ]) {
        final r = _Rig();
        r.chat.send('Hi');
        await _let(t);
        r.api.asks.single.answer(outcome);
        await _let(t);
        expect(r.shown.last, 'batsi:${batsiWords.error}');
        expect(r.chat.messages.last.note, Note.retry);
        expect(r.chat.canAskAgain, isTrue);
        r.chat.dispose();
      }
    });

    testWidgets('offline: nothing sent, the question stays in the box', (
      t,
    ) async {
      final r = _Rig();
      r.chat.send('Hi');
      await _let(t);
      r.api.asks.single.answer(const Offline());
      await _let(t);
      expect(r.chat.draft.text, 'Hi');
      expect(r.shown, ['batsi:${batsiWords.offline}']);
      r.chat.dispose();
    });

    testWidgets('Try again asks the same question in the same chat', (t) async {
      final r = _Rig();
      r.chat.send('Who is late?');
      await _let(t);
      r.api.asks.single.answer(Answered(answerOf('Two.', chatId: 'c1')));
      await _let(t);
      r.chat.finishTyping();
      r.chat.send('And now?');
      await _let(t);
      r.api.asks.last.answer(const CouldNot());
      await _let(t);
      r.chat.tryAgain();
      await _let(t);
      expect(r.api.asks, hasLength(3));
      expect(r.api.asks.last.message, 'And now?');
      expect(r.api.asks.last.chatId, 'c1');
      expect(r.chat.messages.where((m) => m.mine).map((m) => m.text), [
        'Who is late?',
        'And now?',
      ]);
      r.chat.dispose();
    });
  });

  group('AC-11 a lost answer', () {
    testWidgets('found in an open chat; never a second POST', (t) async {
      final r = _Rig();
      r.api.chats['c'] = saved('c', 'T', [(true, 'Q'), (false, 'A')]);
      await r.chat.openChat(head('c', 'T'));
      r.chat.send('What about Sam?');
      await _let(t);
      r.api.asks.single.answer(const Lost());
      await _let(t);
      expect(r.chat.thinking, isTrue);
      // Nothing saved yet at the first look.
      await _let(t, 5);
      expect(r.chat.thinking, isTrue);
      r.api.chats['c'] = saved('c', 'T', [
        (true, 'Q'),
        (false, 'A'),
        (true, 'What about Sam?'),
        (false, 'Sam is fine.'),
      ]);
      await _let(t, 10);
      expect(r.chat.thinking, isFalse);
      expect(r.shown.last, 'batsi:Sam is fine.');
      expect(r.api.asks, hasLength(1));
      r.chat.dispose();
    });

    testWidgets('found in a new chat', (t) async {
      final r = _Rig();
      r.api.pages = {
        null: ChatPage([head('older', 'Something else')], null),
      };
      r.chat.send('Who has not sent papers?');
      await _let(t);
      r.api.asks.single.answer(const Lost());
      await _let(t);
      r.api.pages = {
        null: ChatPage([
          head('fresh', 'Who has not sent papers?'),
          head('older', 'Something else'),
        ], null),
      };
      r.api.chats['fresh'] = saved('fresh', 'Who has not sent papers?', [
        (true, 'Who has not sent papers?'),
        (false, 'Three people.'),
      ]);
      await _let(t, 6);
      expect(r.shown.last, 'batsi:Three people.');
      expect(r.chat.chatId, 'fresh');
      expect(r.api.asks, hasLength(1));
      r.chat.dispose();
    });

    testWidgets('not found: only the last look, after 65 seconds, says so', (
      t,
    ) async {
      final r = _Rig();
      r.chat.send('Anything?');
      await _let(t);
      r.api.asks.single.answer(const Lost());
      await _let(t);
      await _let(t, 40);
      expect(r.chat.thinking, isTrue, reason: 'still looking at 40 s');
      await _let(t, 20);
      expect(r.chat.thinking, isTrue, reason: 'not before 65 s');
      await _let(t, 10);
      expect(r.chat.thinking, isFalse);
      expect(r.shown.last, 'batsi:${batsiWords.error}');
      expect(r.chat.messages.last.note, Note.retry);
      expect(r.api.asks, hasLength(1));
      r.chat.dispose();
    });

    testWidgets('two chats fit: neither is taken', (t) async {
      final r = _Rig();
      r.chat.send('Same question');
      await _let(t);
      r.api.asks.single.answer(const Lost());
      await _let(t);
      r.api.pages = {
        null: ChatPage([
          head('a', 'Same question'),
          head('b', 'Same question'),
        ], null),
      };
      for (final id in ['a', 'b']) {
        r.api.chats[id] = saved(id, 'Same question', [
          (true, 'Same question'),
          (false, 'X'),
        ]);
      }
      await _let(t, 80);
      expect(r.chat.chatId, isNull);
      expect(r.shown.last, 'batsi:${batsiWords.error}');
      r.chat.dispose();
    });

    testWidgets('the list was never read: a lost answer is "not found"', (
      t,
    ) async {
      final r = _Rig();
      r.api.listError = StateError('no line');
      r.chat.send('Hello');
      await _let(t);
      r.api.asks.single.answer(const Lost());
      await _let(t);
      r.api.listError = null;
      r.api.pages = {
        null: ChatPage([head('fresh', 'Hello')], null),
      };
      r.api.chats['fresh'] = saved('fresh', 'Hello', [
        (true, 'Hello'),
        (false, 'Hi'),
      ]);
      await _let(t, 80);
      expect(r.chat.chatId, isNull, reason: 'never a guess');
      expect(r.shown.last, 'batsi:${batsiWords.error}');
      r.chat.dispose();
    });

    testWidgets('a line that broke after 3 seconds still waits until 65', (
      t,
    ) async {
      final r = _Rig();
      r.chat.send('Quick break');
      await _let(t);
      await _let(t, 3);
      r.api.asks.single.answer(const Lost());
      await _let(t);
      await _let(t, 30);
      expect(r.chat.thinking, isTrue);
      await _let(t, 40);
      expect(r.chat.thinking, isFalse);
      r.chat.dispose();
    });

    testWidgets('the phone clock plays no part (server times are ignored)', (
      t,
    ) async {
      final r = _Rig();
      r.chat.send('Clock test');
      await _let(t);
      r.api.asks.single.answer(const Lost());
      await _let(t);
      r.api.pages = {
        null: ChatPage([
          ChatHead(
            id: 'fresh',
            title: 'Clock test',
            updated: DateTime(1999),
            door: Door.onboarding,
          ),
        ], null),
      };
      r.api.chats['fresh'] = saved('fresh', 'Clock test', [
        (true, 'Clock test'),
        (false, 'Fine.'),
      ]);
      await _let(t, 6);
      expect(r.shown.last, 'batsi:Fine.');
      r.chat.dispose();
    });

    testWidgets('a question with a date in digits is still found', (t) async {
      final r = _Rig();
      const q = 'Who starts on 2027-01-15?';
      r.chat.send(q);
      await _let(t);
      r.api.asks.single.answer(const Lost());
      await _let(t);
      final title = chatTitleOf(q);
      expect(title, 'Who starts on [removed]?');
      r.api.pages = {
        null: ChatPage([head('fresh', title)], null),
      };
      r.api.chats['fresh'] = saved('fresh', title, [
        (true, storedTextOf(q)),
        (false, 'Two people.'),
      ]);
      await _let(t, 6);
      expect(r.shown.last, 'batsi:Two people.');
      r.chat.dispose();
    });

    testWidgets('a lost answer in an open chat: not the same question', (
      t,
    ) async {
      final r = _Rig();
      r.api.chats['c'] = saved('c', 'T', [(true, 'Q'), (false, 'A')]);
      await r.chat.openChat(head('c', 'T'));
      r.chat.send('Mine');
      await _let(t);
      r.api.asks.single.answer(const Lost());
      await _let(t);
      // Someone else's question landed in the chat instead.
      r.api.chats['c'] = saved('c', 'T', [
        (true, 'Q'),
        (false, 'A'),
        (true, 'Another question'),
        (false, 'B'),
      ]);
      await _let(t, 80);
      expect(r.shown.last, 'batsi:${batsiWords.error}');
      r.chat.dispose();
    });
  });

  group('AC-12 the list', () {
    testWidgets('several pages, at most 20', (t) async {
      final r = _Rig();
      r.api.pages = {
        for (var i = 0; i < 30; i++)
          (i == 0 ? null : 't$i'): ChatPage([
            head('c$i', 'Chat $i'),
          ], 't${i + 1}'),
      };
      await r.chat.loadChats();
      expect(r.chat.chats, hasLength(20));
      expect(r.chat.listComplete, isFalse);
      expect(r.chat.listState, ListState.ok);
      r.chat.dispose();
    });

    testWidgets('failed is not the same as none', (t) async {
      final r = _Rig();
      r.api.listError = StateError('down');
      await r.chat.loadChats();
      expect(r.chat.listState, ListState.failed);
      r.api.listError = null;
      await r.chat.loadChats();
      expect(r.chat.listState, ListState.ok);
      expect(r.chat.chats, isEmpty);
      r.chat.dispose();
    });

    testWidgets('delete one, delete all, and a failed delete keeps the chat', (
      t,
    ) async {
      final r = _Rig();
      r.api.pages = {
        null: ChatPage([head('a', 'A'), head('b', 'B')], null),
      };
      await r.chat.loadChats();
      r.api.deleteError = StateError('no');
      expect(await r.chat.deleteChat(r.chat.chats.first), isFalse);
      expect(r.chat.chats, hasLength(2));
      r.api.deleteError = null;
      expect(await r.chat.deleteChat(r.chat.chats.first), isTrue);
      expect(r.chat.chats.map((c) => c.id), ['b']);
      expect(await r.chat.deleteAll(), isTrue);
      expect(r.chat.chats, isEmpty);
      expect(r.api.deletedAll, 1);
      r.chat.dispose();
    });

    testWidgets('deleting the open chat gives a new one; not while answering', (
      t,
    ) async {
      final r = _Rig();
      r.api.chats['a'] = saved('a', 'A', [(true, 'Q'), (false, 'A')]);
      r.api.pages = {
        null: ChatPage([head('a', 'A')], null),
      };
      await r.chat.loadChats();
      await r.chat.openChat(r.chat.chats.single);
      r.chat.send('More');
      await _let(t);
      expect(await r.chat.deleteChat(head('a', 'A')), isFalse);
      r.api.asks.single.answer(const CouldNot());
      await _let(t);
      expect(await r.chat.deleteChat(head('a', 'A')), isTrue);
      expect(r.chat.chatId, isNull);
      expect(r.chat.messages, isEmpty);
      r.chat.dispose();
    });

    testWidgets('opening a chat while answering counts as Stop first', (
      t,
    ) async {
      final r = _Rig();
      r.api.chats['a'] = saved('a', 'A', [(true, 'Q'), (false, 'A')]);
      r.chat.send('Slow');
      await _let(t);
      await _armed(t);
      await r.chat.openChat(head('a', 'A'));
      expect(r.chat.thinking, isFalse);
      r.api.asks.single.answer(Answered(answerOf('Late', chatId: 'z')));
      await _let(t);
      expect(r.shown.join(), isNot(contains('Late')));
      r.chat.dispose();
    });

    testWidgets('a chat that will not open says so', (t) async {
      final r = _Rig();
      r.api.chatError = ApiException(404, '{}');
      await r.chat.openChat(head('gone', 'Gone'));
      expect(r.chat.openFailed, isTrue);
      expect(r.shown.last, 'batsi:${batsiWords.openFailed}');
      r.chat.dispose();
    });
  });

  group('AC-13 coming back and leaving', () {
    testWidgets('forget empties everything and drops a late answer', (t) async {
      final r = _Rig();
      r.chat.send('Secret question');
      await _let(t);
      r.chat.draft.text = 'typed words';
      r.chat.forget();
      r.api.asks.single.answer(Answered(answerOf('Late secret')));
      await _let(t);
      expect(r.chat.messages, isEmpty);
      expect(r.chat.draft.text, isEmpty);
      expect(r.chat.chats, isEmpty);
      expect(r.chat.chatId, isNull);
      r.chat.dispose();
    });

    testWidgets('while locked an answer waits, and no read starts', (t) async {
      var locked = false;
      final r = _Rig(locked: () => locked);
      r.chat.send('Hi');
      await _let(t);
      locked = true;
      r.api.asks.single.answer(Answered(answerOf('Waiting answer')));
      await _let(t);
      expect(r.chat.messages.map((m) => m.text), ['Hi']);
      final reads = r.api.listReads;
      await r.chat.loadChats();
      expect(r.api.listReads, reads);
      locked = false;
      await _let(t, 2);
      expect(r.shown.last, 'batsi:Waiting answer');
      r.chat.dispose();
    });

    testWidgets('typed words and the chat stay in memory across screens', (
      t,
    ) async {
      final r = _Rig();
      r.chat.send('Hi');
      await _let(t);
      r.api.asks.single.answer(Answered(answerOf('Hello')));
      await _let(t);
      r.chat.finishTyping();
      r.chat.draft.text = 'half a ques';
      // A screen is thrown away and another comes: the controller is the same.
      expect(r.chat.draft.text, 'half a ques');
      expect(r.chat.messages, hasLength(2));
      r.chat.dispose();
    });
  });
}
