import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:people_mobile/api/api_client.dart';
import 'package:people_mobile/batsi/batsi_api.dart';
import 'package:people_mobile/batsi/batsi_controller.dart';
import 'package:people_mobile/batsi/batsi_models.dart';

import 'fake_batsi_api.dart';

Future<void> let(WidgetTester t, [int s = 0]) async {
  await t.pump(Duration(seconds: s));
  await t.pump();
}

class SlowList extends FakeBatsiApi {
  int delay = 0;
  @override
  Future<ChatPage> listChats({String? next}) async {
    final d = delay;
    delay = 0;
    if (d > 0) await Future<void>.delayed(Duration(seconds: d));
    return super.listChats(next: next);
  }
}

void main() {
  testWidgets('P1 stopped, next question lost: its kept answer is found', (
    t,
  ) async {
    final api = FakeBatsiApi();
    final c = BatsiController(api: api);
    api.chats['c'] = saved('c', 'T', [(true, 'Q'), (false, 'A')]);
    await c.openChat(head('c', 'T'));
    c.send('First');
    await let(t);
    await t.pump(const Duration(milliseconds: 400));
    c.stop();
    c.send('Second');
    await let(t);
    api.asks.last.answer(const Lost());
    api.chats['c'] = saved('c', 'T', [
      (true, 'Q'),
      (false, 'A'),
      (true, 'First'),
      (false, 'A1'),
      (true, 'Second'),
      (false, 'A2'),
    ]);
    for (var i = 0; i < 80; i++) {
      await let(t, 1);
    }
    final last = c.messages.last.text;
    c.dispose();
    expect(last, 'A2');
  });
  testWidgets('P1b answer kept from the web meanwhile: right answer is shown', (
    t,
  ) async {
    final api = FakeBatsiApi();
    final c = BatsiController(api: api);
    api.chats['c'] = saved('c', 'T', [(true, 'Q'), (false, 'A')]);
    await c.openChat(head('c', 'T'));
    c.send('Second');
    await let(t);
    api.asks.last.answer(const Lost());
    api.chats['c'] = saved('c', 'T', [
      (true, 'Q'),
      (false, 'A'),
      (true, 'Second'),
      (false, 'A2'),
      (true, 'Web'),
      (false, 'W'),
    ]);
    for (var i = 0; i < 80; i++) {
      await let(t, 1);
    }
    final last = c.messages.last.text;
    c.dispose();
    expect(last, 'A2');
  });
  testWidgets('P2 Try again in another chat asks that chat its own question', (
    t,
  ) async {
    final api = FakeBatsiApi();
    final c = BatsiController(api: api);
    c.send('About Sam');
    await let(t);
    api.asks.last.answer(Answered(answerOf('ok', chatId: 'a')));
    await let(t);
    c.finishTyping();
    api.chats['b'] = saved('b', 'About Lee', [
      (true, 'About Lee'),
      (false, 'Lee ok'),
    ]);
    await c.openChat(head('b', 'About Lee'));
    c.tryAgain();
    await let(t);
    final m = api.asks.last.message;
    c.dispose();
    expect(m, 'About Lee');
  });
  testWidgets(
    'P3 last look is 65 s after the question left, not after the tap',
    (t) async {
      final api = SlowList()..delay = 20;
      final c = BatsiController(api: api);
      c.send('New one');
      await let(t);
      for (var i = 0; i < 20; i++) {
        await let(t, 1);
      }
      expect(api.asks, hasLength(1));
      api.asks.last.answer(const Lost());
      await let(t);
      var s = 0;
      while (c.thinking && s < 120) {
        await let(t, 1);
        s++;
      }
      c.dispose();
      expect(s, greaterThanOrEqualTo(65));
    },
  );
  testWidgets('P4 locked between tap and send: lost answer still found', (
    t,
  ) async {
    final api = FakeBatsiApi();
    var locked = true;
    final c = BatsiController(api: api, isLocked: () => locked);
    c.send('New one');
    await let(t, 2);
    locked = false;
    await let(t, 2);
    api.asks.last.answer(const Lost());
    api.pages = {
      null: ChatPage([head('n', 'New one')], null),
    };
    api.chats['n'] = saved('n', 'New one', [(true, 'New one'), (false, 'Yes')]);
    for (var i = 0; i < 80; i++) {
      await let(t, 1);
    }
    final last = c.messages.last.text;
    c.dispose();
    expect(last, 'Yes');
  });
  test('P5 a line that broke while reading is lost, not offline', () {
    for (final m in ['Read failed', 'Write failed']) {
      for (final o in ['No route to host', 'Network is unreachable']) {
        expect(
          connectionNeverOpened(SocketException(m, osError: OSError(o, 65))),
          isFalse,
          reason: '$m $o',
        );
      }
    }
    expect(
      connectionNeverOpened(
        SocketException(
          'Connection failed',
          osError: const OSError('Network is unreachable', 51),
        ),
      ),
      isTrue,
    );
  });
  test('P6 a recruitment suggestion is not a register draft', () {
    final r = AnswerResult.fromJson({
      'message': 'I suggested moving Lee to Offer.',
      'chatId': 'x',
      'status': 'PENDING_APPROVAL',
      'toolCallsMade': [
        {'tool': 'propose_stage_change', 'isError': false},
      ],
      'pendingAction': {
        'actionId': '1',
        'type': 'propose_stage_change',
        'message': 'm',
      },
    })!;
    expect(r.message.text, 'I suggested moving Lee to Offer.');
  });
  testWidgets(
    'P8 cannot read at the last look: keeps looking, never says not found',
    (t) async {
      final api = FakeBatsiApi();
      final c = BatsiController(api: api);
      api.chats['c'] = saved('c', 'T', [(true, 'Q'), (false, 'A')]);
      await c.openChat(head('c', 'T'));
      c.send('Second');
      await let(t);
      api.asks.last.answer(const Lost());
      api.chatError = const SocketException('Failed host lookup');
      for (var i = 0; i < 100; i++) {
        await let(t, 1);
      }
      // Still thinking, no "could not" line, asked only once.
      expect(c.thinking, isTrue);
      expect(c.messages.last.note, isNull);
      expect(api.asks.length, 1);
      // The line comes back: the next look finds the answer.
      api.chatError = null;
      api.chats['c'] = saved('c', 'T', [
        (true, 'Q'),
        (false, 'A'),
        (true, 'Second'),
        (false, 'A2'),
      ]);
      for (var i = 0; i < 20; i++) {
        await let(t, 1);
      }
      expect(c.messages.last.text, 'A2');
      expect(api.asks.length, 1);
      c.dispose();
    },
  );
  testWidgets('P8b Stop works while it keeps looking', (t) async {
    final api = FakeBatsiApi();
    final c = BatsiController(api: api);
    api.chats['c'] = saved('c', 'T', [(true, 'Q'), (false, 'A')]);
    await c.openChat(head('c', 'T'));
    c.send('Second');
    await let(t);
    api.asks.last.answer(const Lost());
    api.chatError = const SocketException('Failed host lookup');
    for (var i = 0; i < 80; i++) {
      await let(t, 1);
    }
    expect(c.thinking, isTrue);
    await t.pump(const Duration(milliseconds: 400));
    c.stop();
    await let(t, 2);
    expect(c.thinking, isFalse);
    c.dispose();
  });

  testWidgets('S-2 a later read that says on clears "off"', (t) async {
    final api = FakeBatsiApi();
    final c = BatsiController(api: api);
    api.listError = ApiException(403, 'no');
    await c.loadChats();
    await let(t);
    expect(c.off, isTrue);
    c.clearOff();
    expect(c.off, isFalse);
    c.dispose();
  });
}
