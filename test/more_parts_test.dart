import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:people_mobile/dev/parts_gallery.dart';
import 'package:phone_parts/phone_parts.dart';

Widget _app(
  Widget home, {
  TargetPlatform platform = TargetPlatform.iOS,
  double text = 1,
  bool still = false,
}) => MaterialApp(
  theme: buildAppTheme(brightness: Brightness.light, platform: platform),
  builder: (context, child) => MediaQuery(
    data: MediaQuery.of(
      context,
    ).copyWith(textScaler: TextScaler.linear(text), disableAnimations: still),
    child: child!,
  ),
  home: home,
);

void main() {
  for (final platform in [TargetPlatform.iOS, TargetPlatform.android]) {
    for (final page in ['parts', 'inputs', 'hr', 'chat', 'batsi', 'check']) {
      testWidgets('${platform.name}: $page fits a small phone at large text', (
        tester,
      ) async {
        tester.view
          ..physicalSize = const Size(320, 568)
          ..devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        await tester.pumpWidget(
          _app(PartsPage(page), platform: platform, text: 2),
        );
        await tester.pump(const Duration(seconds: 2));
        expect(tester.takeException(), isNull);
      });
    }
  }

  testWidgets('a done row slides away, then says it is gone', (tester) async {
    var gone = 0;
    Widget row({required bool leaving}) => _app(
      Scaffold(
        body: ActionRow(
          key: const Key('row'),
          icon: AppIcons.inbox,
          title: 'Sipho',
          detail: 'A letter',
          buttonLabel: 'Reply',
          onPressed: () {},
          leaving: leaving,
          onGone: () => gone++,
        ),
      ),
    );
    await tester.pumpWidget(row(leaving: false));
    await tester.pumpWidget(row(leaving: true));
    await tester.pump(const Duration(milliseconds: 300));
    expect(gone, 0);
    await tester.pumpAndSettle();
    expect(gone, 1);
    expect(tester.getSize(find.byType(ActionRow)).height, 0);
  });

  testWidgets('the next row stays in view, and a row can come back', (
    tester,
  ) async {
    await tester.pumpWidget(_app(const PartsPage('hr')));
    double seen(String label) => tester
        .widget<FadeTransition>(
          find
              .ancestor(
                of: find.text(label),
                matching: find.byType(FadeTransition),
              )
              .first,
        )
        .opacity
        .value;
    await tester.tap(find.text('Reply'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 700));
    await tester.pump(const Duration(milliseconds: 700));
    expect(find.text('Reply'), findsNothing);
    expect(seen('Record answer'), 1);
    expect(tester.getSize(find.byKey(const Key('offer'))).height, isPositive);

    // The words of the note at the bottom carry no underline.
    final note = tester.widget<RichText>(
      find.descendant(
        of: find.text('Reply sent'),
        matching: find.byType(RichText),
      ),
    );
    expect(note.text.style?.decoration, isNot(TextDecoration.underline));

    await tester.tap(find.text('Record answer'));
    await tester.pump(const Duration(seconds: 3));
    await tester.pump(const Duration(seconds: 1));
    expect(seen('Reply'), 1);
  });

  testWidgets('a row told to stay after all is back in place', (tester) async {
    Widget row({required bool leaving}) => _app(
      Scaffold(
        body: ActionRow(
          key: const Key('row'),
          icon: AppIcons.inbox,
          title: 'Sipho',
          detail: 'A letter',
          buttonLabel: 'Reply',
          onPressed: () {},
          leaving: leaving,
        ),
      ),
    );
    await tester.pumpWidget(row(leaving: false));
    final height = tester.getSize(find.byType(ActionRow)).height;
    await tester.pumpWidget(row(leaving: true));
    await tester.pumpAndSettle();
    await tester.pumpWidget(row(leaving: false));
    await tester.pumpAndSettle();
    expect(tester.getSize(find.byType(ActionRow)).height, height);
  });

  testWidgets('an empty message is not sent', (tester) async {
    final typed = TextEditingController(text: '  ');
    addTearDown(typed.dispose);
    final sent = <String>[];
    await tester.pumpWidget(
      _app(
        Scaffold(
          body: MessageBox(
            label: 'Message',
            sendLabel: 'Send',
            controller: typed,
            onSend: sent.add,
          ),
        ),
      ),
    );
    await tester.tap(find.byIcon(AppIcons.arrowUp));
    expect(sent, isEmpty);
    typed.text = ' Hello ';
    await tester.tap(find.byIcon(AppIcons.arrowUp));
    expect(sent, ['Hello']);
  });

  testWidgets('moving parts stand still with reduced motion', (tester) async {
    await tester.pumpWidget(
      _app(
        const Scaffold(
          body: Column(
            children: [
              ThinkingLine('Checking'),
              TypingBubble(label: 'HR is writing'),
            ],
          ),
        ),
        still: true,
      ),
    );
    // Would time out if anything still moved.
    await tester.pumpAndSettle();
    expect(find.text('Checking'), findsOneWidget);
  });

  testWidgets('iPhone: a swipe from the left edge goes back', (tester) async {
    await tester.pumpWidget(_app(const PartsGallery()));
    // The page keeps moving (hopping dots), so it never settles.
    await tester.tap(find.text('Messages'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(find.byType(MessageBox), findsOneWidget);
    await tester.flingFrom(const Offset(5, 300), const Offset(500, 0), 1500);
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    await tester.pump(const Duration(seconds: 1));
    expect(find.byType(MessageBox), findsNothing);
  });

  testWidgets('past chats close with a swipe left', (tester) async {
    await tester.pumpWidget(_app(const PartsPage('batsi')));
    await tester.pump(const Duration(seconds: 1));
    await tester.tap(find.byIcon(AppIcons.history));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('New chat'), findsOneWidget);
    await tester.fling(find.text('Yesterday'), const Offset(-300, 0), 1500);
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('New chat'), findsNothing);
  });
}
