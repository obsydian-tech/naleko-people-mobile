import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/services.dart' show FontLoader;

import 'dart:ui' show CheckedState;

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:phone_parts/phone_parts.dart';

import 'harness.dart';

/// NH-565: "Is this private, or about someone in HR?" before a question goes
/// to HR. Every test here uses the made-up server.
void main() {
  late Harness h;
  setUp(() => h = Harness());

  const ask = 'Is this private, or about someone in HR?';
  const no = 'No, send it to HR';
  const second = 'We show you who to speak to instead';

  Future<void> openAsk(WidgetTester t) async {
    await h.start(t);
    await h.openHelp(t);
    await tapText(t, 'Ask HR a question');
  }

  Future<void> tapSend(WidgetTester t) async {
    await tapText(t, 'Send to HR');
  }

  Future<void> tapTextNoSettle(WidgetTester t, String text) async {
    final f = find.text(text).last;
    await t.ensureVisible(f);
    await t.tap(f);
    await t.pump();
    await t.pump();
  }

  int sends() => h.help.count('POST /v1/help-desk/questions');

  group('AC-1 nothing goes before an answer', () {
    testWidgets('Help tab: Send twice, no call, line under the question', (
      t,
    ) async {
      await openAsk(t);
      await typeIn(t, 'Words about my manager');
      final before = h.help.calls.length;
      await tapSend(t);
      await tapSend(t);
      expect(sends(), 0);
      expect(h.help.calls.length, before, reason: 'not even a read');
      expect(find.text('This is required'), findsOneWidget);
      expect(find.text('Words about my manager'), findsOneWidget);
      await t.tap(find.text(no));
      await t.pumpAndSettle();
      expect(find.text('This is required'), findsNothing);
    });

    testWidgets('Home tile door', (t) async {
      await h.start(t);
      await t.tap(find.text('Ask HR').first);
      await t.pumpAndSettle();
      await typeIn(t, 'From home');
      await tapSend(t);
      expect(sends(), 0);
      expect(find.text('This is required'), findsOneWidget);
    });

    testWidgets('the "all set" button on Home', (t) async {
      h.help.today = 200;
      await h.start(t);
      await t.tap(
        find.widgetWithText(BigButton, 'Ask HR').first,
        warnIfMissed: false,
      );
      await t.pumpAndSettle();
      await typeIn(t, 'From the button');
      await tapSend(t);
      expect(sends(), 0);
      expect(find.text('This is required'), findsOneWidget);
    });

    testWidgets('from an answer: Ask HR a question', (t) async {
      await h.start(t);
      await h.openHelp(t);
      await tapText(t, 'How do I book leave?');
      await t.tap(find.text('Ask HR a question').last);
      await t.pumpAndSettle();
      await typeIn(t, 'After an answer');
      await tapSend(t);
      expect(sends(), 0);
      expect(find.text('This is required'), findsOneWidget);
    });
  });

  group('AC-2 No sends, once', () {
    testWidgets('one question, the same body as before', (t) async {
      await openAsk(t);
      await typeIn(t, 'A plain question');
      await sendToHr(t);
      expect(sends(), 1);
      expect(h.help.posted.single.keys.toSet(), {
        'request_id',
        'words',
        'topic_id',
        'seen',
      });
    });
  });

  group('AC-3 Yes sends nothing', () {
    testWidgets('no call, screen shrinks, then only the contacts', (t) async {
      await openAsk(t);
      await typeIn(t, 'Words about someone in HR');
      await t.tap(find.text('Yes'));
      await t.pump(const Duration(seconds: 5));
      await t.pumpAndSettle();
      expect(sends(), 0);
      expect(h.help.count('GET /v1/help-desk/search'), 0);
      expect(find.byType(TextField), findsNothing);
      expect(find.text('Send to HR'), findsNothing);
      expect(find.text('Type your question'), findsNothing);
      expect(find.textContaining('will read this question'), findsNothing);
      expect(find.textContaining('Everyone on the HR team'), findsNothing);
      expect(find.text('Something private'), findsOneWidget);
      final before = h.help.calls.length;
      await tapText(t, 'Something private');
      expect(h.help.calls.skip(before).toList(), [
        'GET /v1/help-desk/private-contacts',
      ]);
    });
  });

  group('AC-4 Yes forgets', () {
    testWidgets('Yes then No: empty box', (t) async {
      await openAsk(t);
      await typeIn(t, 'Gone words');
      await t.tap(find.text('Yes'));
      await t.pumpAndSettle();
      await t.tap(find.text(no));
      await t.pumpAndSettle();
      expect(find.text('Gone words'), findsNothing);
      expect(t.widget<TextField>(find.byType(TextField)).controller!.text, '');
    });

    testWidgets('Yes, back, open again: empty and unanswered', (t) async {
      await openAsk(t);
      await typeIn(t, 'Gone words');
      await t.tap(find.text('Yes'));
      await t.pumpAndSettle();
      await goBack(t);
      await tapText(t, 'Ask HR a question');
      expect(find.text('Gone words'), findsNothing);
      await typeIn(t, 'New');
      await tapSend(t);
      expect(sends(), 0);
      expect(find.text('This is required'), findsOneWidget);
    });

    testWidgets('from an answer: Yes, No, new words: no after_item', (t) async {
      await h.start(t);
      await h.openHelp(t);
      await tapText(t, 'How do I book leave?');
      await t.tap(find.text('Ask HR a question').last);
      await t.pumpAndSettle();
      await typeIn(t, 'First words');
      await t.tap(find.text('Yes'));
      await t.pumpAndSettle();
      await t.tap(find.text(no));
      await t.pumpAndSettle();
      await typeIn(t, 'Second words');
      await tapSend(t);
      expect(h.help.posted.single['words'], 'Second words');
      expect(h.help.posted.single.containsKey('after_item'), false);
    });
  });

  group('AC-5 asked every time', () {
    testWidgets('kept words, nothing chosen', (t) async {
      await openAsk(t);
      await typeIn(t, 'Kept words');
      await t.tap(find.text(no));
      await t.pumpAndSettle();
      await goBack(t);
      await tapText(t, 'Ask HR a question');
      expect(find.text('Kept words'), findsOneWidget);
      await tapSend(t);
      expect(sends(), 0);
      expect(find.text('This is required'), findsOneWidget);
    });
  });

  group('AC-6 error lines are true', () {
    testWidgets('a failed send, then Yes: the line is gone', (t) async {
      await openAsk(t);
      await typeIn(t, 'Words');
      h.help.fails['POST /v1/help-desk/questions'] = (500, 'X');
      await sendToHr(t);
      expect(find.byKey(const Key('error')), findsOneWidget);
      await t.tap(find.text('Yes'));
      await t.pumpAndSettle();
      expect(find.byKey(const Key('error')), findsNothing);
      await t.tap(find.text(no));
      await t.pumpAndSettle();
      expect(find.byKey(const Key('error')), findsNothing);
    });

    // The read of who reads it is held, Yes is chosen, then it ends.
    Future<Completer<void>> holdForm(WidgetTester t) async {
      await h.start(t);
      await h.openHelp(t);
      final gate = h.help.holds['GET /v1/help-desk/ask-form'] =
          Completer<void>();
      await tapTextNoSettle(t, 'Ask HR a question');
      await typeIn(t, 'Words');
      await t.tap(find.text('Yes'));
      await t.pump();
      return gate;
    }

    testWidgets('T-1 a read that fails with 500 after Yes: no line', (t) async {
      final gate = await holdForm(t);
      h.help.fails['GET /v1/help-desk/ask-form'] = (500, 'X');
      gate.complete();
      await t.pumpAndSettle();
      expect(find.byKey(const Key('error')), findsNothing);
      await t.tap(find.text(no));
      await t.pumpAndSettle();
      expect(find.byKey(const Key('error')), findsNothing);
    });

    testWidgets('T-1 a 403 after Yes with Help open: no line, also on No', (
      t,
    ) async {
      final gate = await holdForm(t);
      h.help.fails['GET /v1/help-desk/ask-form'] = (403, 'NOT_OPEN');
      gate.complete();
      await t.pumpAndSettle();
      expect(find.byKey(const Key('error')), findsNothing);
      await t.tap(find.text(no));
      await t.pumpAndSettle();
      expect(find.byKey(const Key('error')), findsNothing);
      expect(find.text('Send to HR'), findsOneWidget);
    });

    testWidgets('T-1 a 403 after Yes with Help closed: Home (F-1)', (t) async {
      final gate = await holdForm(t);
      h.help.fails['GET /v1/help-desk/ask-form'] = (403, 'NOT_OPEN');
      h.help.today = 403;
      gate.complete();
      await t.pumpAndSettle();
      expect(find.text('Something private'), findsNothing);
      expect(find.text("You're all set for today"), findsOneWidget);
    });

    testWidgets('403 while Help is open: no line under Yes or on No', (
      t,
    ) async {
      await openAsk(t);
      await typeIn(t, 'Words');
      h.help.fails['POST /v1/help-desk/questions'] = (403, 'NOT_OPEN');
      final gate = h.help.holds['GET /v1/help-desk/today'] = Completer<void>();
      await sendToHr(t);
      await t.tap(find.text('Yes'));
      await t.pumpAndSettle();
      gate.complete();
      await t.pumpAndSettle();
      expect(find.byKey(const Key('error')), findsNothing);
      await t.tap(find.text(no));
      await t.pumpAndSettle();
      expect(find.byKey(const Key('error')), findsNothing);
    });

    testWidgets('403 with Help closed: Home', (t) async {
      await openAsk(t);
      await typeIn(t, 'Words');
      h.help.fails['POST /v1/help-desk/questions'] = (403, 'NOT_OPEN');
      h.help.today = 403;
      await sendToHr(t);
      expect(find.text('Send to HR'), findsNothing);
      expect(find.text("You're all set for today"), findsOneWidget);
    });

    testWidgets('empty box and no answer: both lines, each under its part', (
      t,
    ) async {
      await openAsk(t);
      await tapSend(t);
      expect(find.text('This is required'), findsNWidgets(2));
      final box = t.getBottomLeft(find.byKey(const Key('box-error'))).dy;
      final choices = t.getTopLeft(find.text(ask)).dy;
      final qLine = t.getTopLeft(find.byKey(const Key('choices-error'))).dy;
      expect(box, lessThan(choices));
      expect(qLine, greaterThan(t.getBottomLeft(find.text(second)).dy));
    });

    testWidgets('empty box with No: one line, under the box', (t) async {
      await openAsk(t);
      await t.tap(find.text(no));
      await t.pumpAndSettle();
      await tapSend(t);
      expect(find.text('This is required'), findsOneWidget);
      expect(find.byKey(const Key('box-error')), findsOneWidget);
      expect(find.byKey(const Key('choices-error')), findsNothing);
      expect(find.byKey(const Key('error')), findsNothing);
      expect(sends(), 0);
    });

    testWidgets('L-1: a check under way at Yes cannot set a line later', (
      t,
    ) async {
      await openAsk(t);
      await typeIn(t, 'Words');
      h.help.fails['POST /v1/help-desk/questions'] = (403, 'NOT_OPEN');
      final gate = h.help.holds['GET /v1/help-desk/today'] = Completer<void>();
      await sendToHr(t);
      await t.tap(find.text('Yes'));
      await t.pumpAndSettle();
      await t.tap(find.text(no));
      await t.pumpAndSettle();
      gate.complete();
      await t.pumpAndSettle();
      expect(find.byKey(const Key('error')), findsNothing);
      expect(
        find.text(
          'This could not be sent. Your changes are still here. Try again.',
        ),
        findsNothing,
      );
    });
  });

  group('F-2 the question line is read again', () {
    testWidgets('each refused tap makes a new line node', (t) async {
      final handle = t.ensureSemantics();
      await openAsk(t);
      await typeIn(t, 'Words');
      await tapSend(t);
      final first = t.getSemantics(find.byKey(const Key('choices-error'))).id;
      await tapSend(t);
      final second = t.getSemantics(find.byKey(const Key('choices-error'))).id;
      expect(second, isNot(first));
      expect(
        t.getSemantics(find.text(ask)).label,
        isNot(contains('This is required')),
      );
      handle.dispose();
    });
  });

  group('AC-7 while sending', () {
    testWidgets('Yes during a send does nothing', (t) async {
      await openAsk(t);
      await typeIn(t, 'Sent words');
      final g = h.help.holds['POST /v1/help-desk/questions'] =
          Completer<void>();
      await answerNo(t);
      await t.tap(find.text('Send to HR'));
      await t.pump();
      await t.tap(find.text('Yes'));
      await t.pump();
      g.complete();
      await t.pumpAndSettle();
      expect(sends(), 1);
      expect(h.help.count('GET /v1/help-desk/private-contacts'), 0);
      expect(find.text('HR replies within two working days.'), findsOneWidget);
    });
  });

  group('AC-8 exact words', () {
    testWidgets('the question, two choices, second line', (t) async {
      await openAsk(t);
      expect(find.text(ask), findsOneWidget);
      expect(find.text(no), findsOneWidget);
      expect(find.text('Yes'), findsOneWidget);
      expect(find.text(second), findsOneWidget);
      expect(find.text('Private'), findsNothing);
      await t.tap(find.text('Yes'));
      await t.pumpAndSettle();
      expect(find.text('Private'), findsNothing);
      expect(find.text('Something private'), findsOneWidget);
    });
  });

  group('AC-9 reach', () {
    for (final dark in [false, true]) {
      testWidgets('320 wide, largest text, ${dark ? 'dark' : 'light'}', (
        t,
      ) async {
        t.platformDispatcher.textScaleFactorTestValue = 2.0;
        addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
        t.platformDispatcher.platformBrightnessTestValue = dark
            ? Brightness.dark
            : Brightness.light;
        addTearDown(t.platformDispatcher.clearPlatformBrightnessTestValue);
        await h.start(t, size: const Size(640, 1136), ratio: 2);
        await h.openHelp(t);
        await tapText(t, 'Ask HR a question');
        expect(t.takeException(), isNull, reason: 'no answer');
        await tapSend(t);
        expect(t.takeException(), isNull, reason: 'with the error');
        expect(find.text(no), findsOneWidget);
        await t.ensureVisible(find.text('Yes'));
        await t.tap(find.text(no));
        await t.pumpAndSettle();
        expect(t.takeException(), isNull, reason: 'No');
        await t.ensureVisible(find.text('Yes'));
        await t.tap(find.text('Yes'));
        await t.pumpAndSettle();
        expect(t.takeException(), isNull, reason: 'Yes');
        expect(find.text('Something private'), findsOneWidget);
      });
    }

    // Real letters, not the test's square ones: sizes are judged on these.
    setUpAll(() async {
      TestWidgetsFlutterBinding.ensureInitialized();
      final root = Platform.environment['FLUTTER_ROOT'];
      if (root == null) return;
      final r = FontLoader('Roboto');
      for (final w in ['Regular', 'Medium', 'Bold']) {
        final f = File(
          '$root/bin/cache/artifacts/material_fonts/Roboto-$w.ttf',
        );
        if (f.existsSync()) {
          r.addFont(Future.value(ByteData.sublistView(f.readAsBytesSync())));
        }
      }
      await r.load();
    });

    for (final scale in [1.0, 2.0, 3.12]) {
      testWidgets('keyboard open, no answer, Send: keyboard closes, reachable '
          '(text x$scale)', (t) async {
        t.platformDispatcher.textScaleFactorTestValue = scale;
        addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
        await h.start(t, size: const Size(640, 1136), ratio: 2);
        await h.openHelp(t);
        await tapText(t, 'Ask HR a question');
        await t.tap(find.byType(TextField));
        await t.pump();
        t.view.viewInsets = const FakeViewPadding(bottom: 506); // 253 high
        addTearDown(t.view.resetViewInsets);
        await t.enterText(find.byType(TextField), 'Some words');
        await t.pump();
        expect(t.takeException(), isNull, reason: "keyboard open");
        await t.tap(find.text('Send to HR'));
        await t.pump();
        expect(
          t
              .state<EditableTextState>(find.byType(EditableText))
              .widget
              .focusNode
              .hasFocus,
          isFalse,
          reason: 'focus left the box',
        );
        t.view.resetViewInsets();
        await t.pumpAndSettle();
        expect(t.takeException(), isNull);
        expect(sends(), 0);
        final view = t.view.physicalSize / t.view.devicePixelRatio;
        // The question is where the screen stopped; the rest can be scrolled to.
        final top = t.getRect(find.text(ask));
        expect(top.top, greaterThanOrEqualTo(0));
        expect(top.top, lessThan(view.height));
        for (final w in [find.text(no), find.text('Yes')]) {
          await t.ensureVisible(w);
          await t.pump();
          final r = t.getRect(w);
          expect(r.top, greaterThanOrEqualTo(0));
          expect(r.bottom, lessThanOrEqualTo(view.height));
        }
        await t.ensureVisible(find.byKey(const Key('choices-error')));
        expect(find.byKey(const Key('choices-error')), findsOneWidget);
      });
    }

    testWidgets('the part reads as one of a set, not as buttons', (t) async {
      final handle = t.ensureSemantics();
      bool? chosen;
      await t.pumpWidget(
        MaterialApp(
          theme: buildAppTheme(brightness: Brightness.light),
          home: Scaffold(
            body: StatefulBuilder(
              builder: (context, set) => AppChoices<bool>(
                label: ask,
                chosen: chosen,
                onChanged: (v) => set(() => chosen = v),
                error: chosen == null ? 'This is required' : null,
                choices: const [
                  AppChoice(value: false, title: no),
                  AppChoice(value: true, title: 'Yes', subtitle: second),
                ],
              ),
            ),
          ),
        ),
      );
      final yes = t.getSemantics(find.bySemanticsLabel('Yes'));
      final data = yes.getSemanticsData();
      expect(data.flagsCollection.isInMutuallyExclusiveGroup, isTrue);
      expect(data.flagsCollection.isButton, isFalse);
      expect(data.hint, second);
      expect(
        t
            .getSemantics(find.bySemanticsLabel(no))
            .getSemanticsData()
            .flagsCollection
            .isChecked,
        CheckedState.isFalse,
      );
      await t.tap(find.text('Yes'));
      await t.pump();
      expect(
        t
            .getSemantics(find.bySemanticsLabel('Yes'))
            .getSemanticsData()
            .flagsCollection
            .isChecked,
        CheckedState.isTrue,
      );
      expect(find.byKey(const Key('choices-error')), findsNothing);
      expect(t.getRect(find.text('Yes')).height, greaterThan(0));
      handle.dispose();
    });
  });

  group('AC-10 nothing left behind', () {
    testWidgets('after sign-out: empty and unanswered', (t) async {
      await openAsk(t);
      await typeIn(t, 'Secret words');
      await t.tap(find.text('Yes'));
      await t.pumpAndSettle();
      await h.auth.signOut();
      await t.pumpAndSettle();
      await h.auth.signIn('test@example.com', 'pw');
      await t.pumpAndSettle();
      await h.openHelp(t);
      await tapText(t, 'Ask HR a question');
      expect(find.text('Secret words'), findsNothing);
      await typeIn(t, 'New');
      await tapSend(t);
      expect(sends(), 0);
    });

    testWidgets('covered in the list of open apps with Yes chosen', (t) async {
      await openAsk(t);
      await t.tap(find.text('Yes'));
      await t.pumpAndSettle();
      t.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      await t.pump();
      expect(find.byKey(const Key('privacy-cover')), findsWidgets);
      t.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await t.pump();
    });
  });
}
