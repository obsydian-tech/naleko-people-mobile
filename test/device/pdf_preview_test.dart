import 'dart:typed_data';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:people_mobile/device/pdf_preview.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

  final calls = <String>[];

  void answer(int? pages) {
    calls.clear();
    messenger.setMockMethodCallHandler(PhonePdfPreview.channel, (call) async {
      final args = call.arguments as Map;
      calls.add('${call.method} ${args['id']}');
      return call.method == 'open' ? pages : null;
    });
    addTearDown(
      () => messenger.setMockMethodCallHandler(PhonePdfPreview.channel, null),
    );
  }

  final bytes = Uint8List.fromList([0x25, 0x50, 0x44, 0x46, 1]);

  test('up to 20 pages opens with the real count', () async {
    answer(20);
    final pages = await const PhonePdfPreview().open(bytes);
    expect(pages?.count, 20);
  });

  test('more than 20 pages is refused, never cut to 20', () async {
    answer(21);
    expect(await const PhonePdfPreview().open(bytes), isNull);
    // The document Swift opened is let go at once.
    expect(calls.map((c) => c.split(' ').first), ['open', 'close']);
  });

  test('each document has its own number; a close names its own', () async {
    answer(1);
    final first = await const PhonePdfPreview().open(bytes);
    final second = await const PhonePdfPreview().open(bytes);
    await first!.close();
    final ids = calls.map((c) => c.split(' ')[1]).toList();
    expect(ids[0], isNot(ids[1]));
    expect(calls.last, 'close ${ids[0]}');
    expect(second, isNotNull);
  });

  test('no pages, no answer, an empty or a huge file: refused', () async {
    answer(0);
    expect(await const PhonePdfPreview().open(bytes), isNull);
    answer(null);
    expect(await const PhonePdfPreview().open(bytes), isNull);
    answer(2);
    expect(await const PhonePdfPreview().open(Uint8List(0)), isNull);
    expect(
      await const PhonePdfPreview().open(Uint8List(PdfLimits.mostBytes + 1)),
      isNull,
    );
  });
}
