import 'package:flutter_test/flutter_test.dart';
import 'package:people_mobile/alerts/alert_kinds.dart';
import 'package:people_mobile/alerts/alert_phone.dart';
import 'package:people_mobile/alerts/alert_taps.dart';
import 'package:people_mobile/auth/signed_in_user.dart';

import 'fakes.dart';

/// NH-529 section 5.1 and 5.2: which taps count, and the one that waits.
void main() {
  late DateTime now;
  late AlertTaps taps;

  setUp(() {
    now = DateTime.utc(2027, 1, 1, 12);
    taps = AlertTaps(clock: () => now);
  });

  bool receive(AlertResponse r) => taps.receive(r, checkInApp: true);

  test('AC-7 a normal tap for a known kind waits, with its id', () {
    expect(receive(tapOf('id_waiting', id: 'doc-9')), isTrue);
    final tap = taps.waiting!;
    expect(tap.kind.kind, 'id_waiting');
    expect(tap.id, 'doc-9');
  });

  test('AC-7 twice for one tap: one opens, also when the second copy comes '
      'after the first was handed on', () {
    expect(receive(tapOf('id_waiting', alertId: 'a1')), isTrue);
    expect(receive(tapOf('id_waiting', alertId: 'a1')), isFalse);
    expect(taps.take(), isNotNull);
    // The second copy, later: still dropped.
    expect(receive(tapOf('id_waiting', alertId: 'a1')), isFalse);
    expect(taps.waiting, isNull);
  });

  test('AC-7 two different taps: the newest wins', () {
    receive(tapOf('id_waiting', id: 'one', alertId: 'a1'));
    receive(tapOf('id_sent_back', id: 'two', alertId: 'a2'));
    expect(taps.waiting!.kind.kind, 'id_sent_back');
    expect(taps.waiting!.id, 'two');
  });

  test('AC-7 a swipe away does not count, also after a real tap', () {
    expect(receive(tapOf('id_waiting', alertId: 'a1', action: 'dismiss')), isFalse);
    expect(taps.waiting, isNull);
    // A swipe of the same alert does not cancel the tap that came first.
    expect(receive(tapOf('id_waiting', alertId: 'a2')), isTrue);
    expect(receive(tapOf('id_waiting', alertId: 'a2', action: 'dismiss')), isFalse);
    expect(taps.waiting, isNotNull);
  });

  test('AC-7 no kind, a kind that is not text, or an unknown kind: the app as '
      'normal', () {
    expect(
      receive(
        const AlertResponse(alertId: 'x', action: 'default', data: {}),
      ),
      isFalse,
    );
    expect(
      receive(
        const AlertResponse(
          alertId: 'y',
          action: 'default',
          data: {'kind': 7},
        ),
      ),
      isFalse,
    );
    expect(receive(tapOf('hr_replied', alertId: 'z')), isFalse);
    expect(receive(tapOf('something_new', alertId: 'w')), isFalse);
    expect(taps.waiting, isNull);
  });

  test('AC-7 an id with odd letters, or 101 long, opens Home only', () {
    for (final bad in ['a b', 'a/b', '../x', 'é', 'x' * 101, '']) {
      receive(tapOf('id_waiting', id: bad, alertId: 'n${bad.length}$bad'));
      expect(taps.waiting!.id, isNull, reason: bad);
    }
    receive(tapOf('id_waiting', id: 'x' * 100, alertId: 'ok'));
    expect(taps.waiting!.id, 'x' * 100);
    // A number where text belongs.
    receive(
      const AlertResponse(
        alertId: 'num',
        action: 'default',
        data: {'kind': 'id_waiting', 'document_id': 12},
      ),
    );
    expect(taps.waiting!.id, isNull);
  });

  test('a tap is given up after 15 minutes, and handed on only once', () {
    receive(tapOf('id_waiting'));
    now = now.add(const Duration(minutes: 14, seconds: 59));
    expect(taps.waiting, isNotNull);
    now = now.add(const Duration(seconds: 2));
    expect(taps.waiting, isNull);
    receive(tapOf('id_waiting', alertId: 'b'));
    expect(taps.take(), isNotNull);
    expect(taps.take(), isNull);
  });

  test('AC-15 a made-up kind added only to the list is taken like the rest', () {
    const extra = AlertKind(
      'made_up',
      AppRole.employee,
      'thing_id',
      AlertOpens.documentsPanel,
    );
    final own = AlertTaps(clock: () => now, kinds: [...alertKinds, extra]);
    expect(
      own.receive(
        const AlertResponse(
          alertId: 'q',
          action: 'default',
          data: {'kind': 'made_up', 'thing_id': 'abc'},
        ),
        checkInApp: true,
      ),
      isTrue,
    );
    expect(own.waiting!.id, 'abc');
    // `hr_replied` is not on the list yet: it is NH-543 step C's one line.
    expect(alertKindFor('hr_replied'), isNull);
  });

  test('the list has the three kinds for the right roles', () {
    expect(alertKindFor('id_waiting')!.role, AppRole.hr);
    expect(alertKindFor('id_sent_back')!.role, AppRole.employee);
    expect(alertKindFor('id_accepted')!.role, AppRole.employee);
  });
}
