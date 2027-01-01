import 'package:flutter_test/flutter_test.dart';
import 'package:people_mobile/api/api_client.dart';
import 'package:people_mobile/batsi/batsi_api.dart';
import 'package:people_mobile/batsi/batsi_controller.dart';

import 'fake_batsi_api.dart';

void main() {
  for (final code in [403, 404]) {
    testWidgets('R-1 the server refuses the read ($code): the line ends', (
      t,
    ) async {
      final api = FakeBatsiApi();
      final c = BatsiController(api: api);
      api.chats['c'] = saved('c', 'T', [(true, 'Q'), (false, 'A')]);
      await c.openChat(head('c', 'T'));
      c.send('Second');
      await t.pump();
      await t.pump();
      api.asks.last.answer(const Lost());
      api.chatError = ApiException(code, '{"error":"x"}');
      for (var i = 0; i < 600; i++) {
        await t.pump(const Duration(seconds: 1));
        await t.pump();
      }
      final still = c.thinking;
      final reads = api.chatReads;
      c.forget();
      await t.pump(const Duration(seconds: 2));
      c.dispose();
      expect(
        still,
        isFalse,
        reason: 'still thinking after 10 minutes, $reads reads',
      );
    });
  }
}
