import 'package:flutter_test/flutter_test.dart';
import 'package:people_mobile/batsi/batsi_models.dart';
import 'package:people_mobile/batsi/batsi_words.dart';
import 'package:people_mobile/batsi/chat_groups.dart';
import 'package:people_mobile/batsi/redact.dart';

import 'fake_batsi_api.dart';

void main() {
  group('the number rule is the server\'s (NH-547 4.6)', () {
    test('six digits go, with up to three marks between', () {
      expect(redactNumbers('call 0821234567 now'), 'call [removed] now');
      expect(redactNumbers('082 123 4567'), '[removed]');
      expect(redactNumbers('0821 - 234 - 567'), '[removed]');
      expect(redactNumbers('five 12345 stays'), 'five 12345 stays');
      // Four marks between is a column gap, not joined.
      expect(redactNumbers('123 ,,,, 456'), '123 ,,,, 456');
    });

    test('a date in digits goes too, and a passport-like code', () {
      expect(redactNumbers('starts 2027-01-15'), 'starts [removed]');
      // The digit rule runs first, as on the server, so the letter stays.
      expect(redactNumbers('A12345678 here'), 'A[removed] here');
    });

    test('titles join spaces and cut at 80 like the server', () {
      expect(chatTitleOf('  Who   is\nlate? '), 'Who is late?');
      final long = List.filled(100, 'a').join();
      final title = chatTitleOf(long);
      expect(title.length, 80);
      expect(title.endsWith('…'), isTrue);
      expect(chatTitleOf('ID 8001015009087 ok'), 'ID [removed] ok');
    });
  });

  group('what an answer is drawn from (4.4)', () {
    test('blocks win over the message, and the words come from them', () {
      final r = answerOf(
        'Same words.',
        blocks: [
          {'kind': 'text', 'text': 'Two people are late.'},
          {
            'kind': 'list',
            'items': ['Ann', 'Bo'],
            'ordered': true,
          },
          {
            'kind': 'facts',
            'title': 'Summary',
            'items': [
              {'label': 'Late', 'value': '2'},
            ],
          },
        ],
      );
      final m = r.message;
      expect(m.spoken, 'Two people are late.\n\n1. Ann\n2. Bo');
      expect(m.spoken.contains('Same words.'), isFalse);
      expect(m.extras.single, isA<FactsBlock>());
      expect(m.copyText.contains('Same words.'), isFalse);
      expect(m.copyText, contains('Late: 2'));
    });

    test('no blocks: the message is drawn and copied', () {
      final m = answerOf('Plain words.').message;
      expect(m.spoken, 'Plain words.');
      expect(m.copyText, 'Plain words.');
    });

    test('check rows draw once, whether fresh, stored or a block', () {
      final fresh = answerOf(
        'One sentence.',
        checks: [
          {'label': 'ID document', 'result': 'Matches'},
        ],
      ).message;
      expect(fresh.extras.whereType<ChecksBlock>(), hasLength(1));
      final both = answerOf(
        'x',
        blocks: [
          {
            'kind': 'checks',
            'items': [
              {'label': 'ID document', 'result': 'Matches'},
            ],
          },
        ],
        checks: [
          {'label': 'ID document', 'result': 'Matches'},
        ],
      ).message;
      expect(both.extras.whereType<ChecksBlock>(), hasLength(1));
      expect('ID document: Matches'.allMatches(both.copyText), hasLength(1));
    });

    test('an unknown kind is skipped and the text still shows', () {
      final m = answerOf(
        'x',
        blocks: [
          {'kind': 'hologram', 'text': 'no'},
          {'kind': 'text', 'text': 'Kept.'},
        ],
      ).message;
      expect(m.blocks, hasLength(1));
      expect(m.spoken, 'Kept.');
    });

    test('tables keep 5 columns and 25 rows, and a chart needs two bars', () {
      final table =
          AnswerBlock.listFrom([
                {
                  'kind': 'table',
                  'columns': [
                    for (var i = 0; i < 7; i++) {'key': 'c$i', 'label': 'C$i'},
                  ],
                  'rows': [
                    for (var i = 0; i < 40; i++)
                      {
                        'cells': {'c0': 'r$i'},
                      },
                  ],
                  'more': 'More on the web',
                },
              ]).single
              as TableBlock;
      expect(table.columns, hasLength(5));
      expect(table.rows, hasLength(25));
      expect(table.more, 'More on the web');
      expect(
        AnswerBlock.listFrom([
          {
            'kind': 'chart',
            'type': 'bar',
            'bars': [
              {'label': 'a', 'value': 1},
            ],
          },
        ]),
        isEmpty,
      );
    });

    test('raw look-up data is never kept', () {
      final r = answerOf('x', checks: const []);
      // Only the words, blocks and check rows exist on the result.
      expect(r.message.toString(), isNot(contains('raw look-up data')));
    });

    test('a register draft: the fixed line, no details', () {
      final r = AnswerResult.fromJson({
        'message': 'Please review the employee details above and confirm.',
        'chatId': 'chat_1',
        'status': 'PENDING_APPROVAL',
        'pendingAction': {
          'type': 'CREATE_EMPLOYEE',
          'draft': {'name': 'Sam Secret', 'idNumber': '8001015009087'},
          'confirmEndpoint': '/v1/employees',
        },
      }, door: Door.onboarding)!;
      expect(r.message.text, batsiWords.registerDraft);
      // The recruitment door never makes a register draft (review S-3).
      final other = AnswerResult.fromJson({
        'message': 'I suggested moving Lee to Offer.',
        'chatId': 'chat_1',
        'status': 'PENDING_APPROVAL',
        'pendingAction': {'type': 'propose_stage_change'},
      }, door: Door.recruitment)!;
      expect(other.message.text, 'I suggested moving Lee to Offer.');
      expect(r.message.blocks, isEmpty);
      expect(r.chatId, 'chat_1');
    });

    test('a register draft from history (the tool is named)', () {
      final chat = saved(
        'c',
        'T',
        [
          (true, 'Register Sam'),
          (false, 'Please review the employee details above.'),
        ],
        tools: ['onboard_new_employee'],
      );
      expect(chat.messages.last.message.text, batsiWords.registerDraft);
    });

    test('AI_DISABLED has no chat id', () {
      final r = AnswerResult.fromJson({
        'message': 'AI skipped',
        'status': 'AI_DISABLED',
        'conversationId': 'staff-1',
      })!;
      expect(r.disabled, isTrue);
      expect(r.chatId, isNull);
    });
  });

  group('the list under its headings (4.7, phone time)', () {
    test('around midnight', () {
      final now = DateTime(2027, 1, 10, 0, 5);
      expect(groupOf(DateTime(2027, 1, 10, 0, 1), now), 'Today');
      expect(groupOf(DateTime(2027, 1, 9, 23, 59), now), 'Yesterday');
      expect(groupOf(DateTime(2027, 1, 3, 12), now), 'Previous 7 days');
      expect(groupOf(DateTime(2027, 1, 2, 12), now), 'January 2027');
      expect(groupOf(DateTime(2026, 11, 2, 12), now), 'November 2026');
    });

    test('newest first under their headings', () {
      final now = DateTime(2027, 1, 10, 12);
      final groups = groupChats([
        head('a', 'Old', updated: DateTime(2026, 11, 2)),
        head('b', 'New', updated: DateTime(2027, 1, 10, 9)),
        head('c', 'Newer', updated: DateTime(2027, 1, 10, 11)),
      ], now);
      expect(groups.map((g) => g.$1), ['Today', 'November 2026']);
      expect(groups.first.$2.map((c) => c.id), ['c', 'b']);
    });
  });
}
