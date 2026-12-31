import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:people_mobile/ui/parts.dart';
import 'package:people_mobile/ui/photo_parts.dart';

import 'ui_test.dart' show open, shell;

Widget _on(Widget child) => Scaffold(body: Center(child: child));

void main() {
  testWidgets('four tabs fit a small phone', (tester) async {
    await open(
      tester,
      home: shell(count: 4),
      size: const Size(320, 568),
      textScale: 2,
    );
    expect(tester.takeException(), isNull);
    await tester.tap(find.text('More'));
    await tester.pumpAndSettle();
    expect(find.text('More screen'), findsOneWidget);
  });

  testWidgets('a locked panel cannot be closed, then can', (tester) async {
    final locked = ValueNotifier(true);
    addTearDown(locked.dispose);
    await open(
      tester,
      home: _on(
        Builder(
          builder: (context) => QuietLink(
            label: 'Open',
            onTap: () => showAppSheet<void>(
              context,
              locked: locked,
              builder: (_) =>
                  const SizedBox(height: 300, child: Text('Inside')),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();
    await tester.tapAt(const Offset(20, 60));
    await tester.pumpAndSettle();
    await tester.fling(find.text('Inside'), const Offset(0, 300), 2000);
    await tester.pumpAndSettle();
    expect(find.text('Inside'), findsOneWidget);
    locked.value = false;
    await tester.pumpAndSettle();
    await tester.tapAt(const Offset(20, 60));
    await tester.pumpAndSettle();
    expect(find.text('Inside'), findsNothing);
  });

  testWidgets('check lines finish and say so once', (tester) async {
    var done = 0;
    await open(
      tester,
      home: _on(
        CheckList(
          rows: const [
            CheckRow('Sharp', ok: true),
            CheckRow('Too dark', ok: false),
          ],
          onDone: () => done++,
        ),
      ),
    );
    expect(find.byType(AppSpinner), findsNothing);
    expect(done, 1);
  });

  testWidgets('a notice goes away by itself', (tester) async {
    await open(
      tester,
      home: _on(
        Builder(
          builder: (context) => QuietLink(
            label: 'Tell',
            onTap: () => showAppToast(context, 'Reply sent'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Tell'));
    await tester.pumpAndSettle();
    expect(find.text('Reply sent'), findsOneWidget);
    await tester.pump(const Duration(seconds: 3));
    expect(find.text('Reply sent'), findsNothing);
  });

  testWidgets('the tick box and a busy button', (tester) async {
    bool? ticked;
    var sent = 0;
    await open(
      tester,
      reduceMotion: true,
      home: _on(
        Column(
          children: [
            AppCheckbox(
              label: 'I agree',
              value: false,
              onChanged: (v) => ticked = v,
            ),
            BigButton(label: 'Send', busy: true, onPressed: () => sent++),
          ],
        ),
      ),
    );
    await tester.tap(find.text('I agree'));
    await tester.tap(find.byType(BigButton));
    await tester.pumpAndSettle();
    expect(ticked, isTrue);
    expect(sent, 0);
  });

  for (final platform in [TargetPlatform.iOS, TargetPlatform.android]) {
    testWidgets(
      'camera and sent screens fit a small phone on ${platform.name}',
      (tester) async {
        var shots = 0;
        await open(
          tester,
          platform: platform,
          // The corners never rest while they move.
          reduceMotion: true,
          size: const Size(320, 568),
          home: CameraLayout(
            title: 'ID card',
            hint: 'Fit all four corners',
            chooseLabel: 'Choose a file',
            shutterLabel: 'Take photo',
            closeLabel: 'Close',
            onClose: () {},
            onChoose: () {},
            onShoot: () => shots++,
          ),
        );
        final handle = tester.ensureSemantics();
        await tester.pump();
        await tester.tap(find.bySemanticsLabel('Take photo'));
        handle.dispose();
        expect(shots, 1);
        await open(
          tester,
          platform: platform,
          size: const Size(320, 568),
          textScale: 2,
          home: Scaffold(
            body: SentView(
              title: 'Sent',
              line: 'HR will check it.',
              buttonLabel: 'Done',
              onDone: () {},
            ),
          ),
        );
        expect(tester.takeException(), isNull);
      },
    );
  }
}
