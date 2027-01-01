import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:phone_parts/phone_parts.dart';

import 'ui_test.dart' show contrast;

const _white = Color(0xFFFFFFFF);

/// Every channel 0, 17, 34 ... 255: 4,096 colours over the whole range.
List<Color> _grid() => [
  for (var r = 0; r <= 255; r += 17)
    for (var g = 0; g <= 255; g += 17)
      for (var b = 0; b <= 255; b += 17) Color.fromARGB(255, r, g, b),
];

Color _hex(String h) => Color(0xFF000000 | int.parse(h, radix: 16));

void main() {
  test('AC-3: on 4,096 colours every rule holds, in light and dark', () {
    final colours = _grid();
    expect(colours, hasLength(4096));
    for (final dark in [false, true]) {
      for (final c in colours) {
        final k = dark ? AppColors.dark(c) : AppColors.light(c);
        final why = '${dark ? 'dark' : 'light'} $c';
        // accent: a fill you can see against both surfaces.
        expect(
          contrast(k.accent, k.background),
          greaterThanOrEqualTo(1.5 - 1e-6),
          reason: why,
        );
        expect(
          contrast(k.accent, k.card),
          greaterThanOrEqualTo(1.5 - 1e-6),
          reason: why,
        );
        // words on it.
        expect(
          contrast(k.accent, k.onAccent),
          greaterThanOrEqualTo(4.5),
          reason: why,
        );
        // the chip's words on its mixed fill.
        expect(
          contrast(k.chipFill, k.onAccent),
          greaterThanOrEqualTo(4.5),
          reason: why,
        );
        // icons, rings, lines.
        for (final s in [k.background, k.card, k.fill]) {
          expect(
            contrast(k.accentInk, s),
            greaterThanOrEqualTo(3 - 1e-6),
            reason: why,
          );
          expect(
            contrast(k.accentWords, s),
            greaterThanOrEqualTo(4.5 - 1e-6),
            reason: why,
          );
        }
        // the Home card's button: seen against the card, readable inside.
        final b = k.homeButton;
        expect(
          contrast(k.accent, b.fill),
          greaterThanOrEqualTo(1.5 - 1e-6),
          reason: why,
        );
        expect(
          contrast(b.fill, b.words),
          greaterThanOrEqualTo(4.5),
          reason: why,
        );
      }
    }
  });

  test('AC-3: the Home button is white for ours, 00668D and F2B705', () {
    for (final h in ['5B4BD6', '00668D', 'F2B705']) {
      for (final k in [AppColors.light(_hex(h)), AppColors.dark(_hex(h))]) {
        expect(k.homeButton.fill, _white, reason: h);
      }
    }
  });

  test('AC-4: a colour that passes is not touched', () {
    for (final h in [
      '5B4BD6',
      '00668D',
      'F2B705',
      '0A62D0',
      '0B6B45',
      'B3261E',
    ]) {
      expect(AppColors.light(_hex(h)).accent, _hex(h), reason: 'light $h');
      expect(AppColors.dark(_hex(h)).accent, _hex(h), reason: 'dark $h');
    }
    expect(AppColors.light(_hex('16132B')).accent, _hex('16132B'));
  });

  test('worked examples from the spec', () {
    String hx(Color c) =>
        c.toARGB32().toRadixString(16).substring(2).toUpperCase();
    // Fill, words on it, and icon colour, in light.
    expect(hx(AppColors.light(_hex('F2B705')).accentInk), 'A17903');
    expect(hx(AppColors.light(_hex('F2B705')).onAccent), '16132B');
    expect(hx(AppColors.dark(_hex('5B4BD6')).accentInk), '7265DC');
    expect(AppColors.light(_hex('5A872D')).onAccent, const Color(0xFF000000));
    expect(hx(AppColors.light(_hex('FFFFFF')).accent), 'C5C5C5');
    expect(hx(AppColors.dark(_hex('000000')).accent), '444444');
  });

  testWidgets('AC-13: ring, dashes and iPhone tab use the readable names', (
    tester,
  ) async {
    for (final h in ['000000', 'FFFFFF']) {
      for (final brightness in [Brightness.light, Brightness.dark]) {
        final k = brightness == Brightness.dark
            ? AppColors.dark(_hex(h))
            : AppColors.light(_hex(h));
        await tester.pumpWidget(
          MaterialApp(
            theme: buildAppTheme(
              brightness: brightness,
              accent: _hex(h),
              platform: TargetPlatform.iOS,
            ),
            home: Scaffold(
              body: Column(
                children: [
                  const ProgressDashes(step: 3, of: 3, label: 'Step 3 of 3'),
                  const ProgressDashes(
                    step: 3,
                    of: 3,
                    label: 'Camera',
                    onCamera: true,
                  ),
                  const SendingView(label: 'Sending'),
                ],
              ),
            ),
          ),
        );
        final dashes = tester
            .widgetList<Container>(find.byType(Container))
            .map((c) => c.decoration)
            .whereType<BoxDecoration>()
            .map((d) => d.color)
            .toList();
        expect(dashes, contains(k.accentInk), reason: '$h $brightness');
        expect(dashes, contains(AppColors.dark(_hex(h)).accentInk));
        await tester.pump(const Duration(milliseconds: 10));
        tester.takeException();
        await tester.pumpWidget(const SizedBox());
      }
    }
  });

  testWidgets('the chosen iPhone tab uses accentWords', (tester) async {
    final k = AppColors.light(_hex('F2B705'));
    await tester.pumpWidget(
      MaterialApp(
        theme: buildAppTheme(
          brightness: Brightness.light,
          accent: _hex('F2B705'),
          platform: TargetPlatform.iOS,
        ),
        home: AppShell(
          tabs: [
            for (final n in ['Home', 'Me', 'Help'])
              ShellTab(
                id: n,
                tab: AppTab(label: n, icon: AppIcons.house),
                builder: (_, _) => const SizedBox(),
              ),
          ],
        ),
      ),
    );
    await tester.pumpAndSettle();
    final text = tester.widget<Text>(find.text('Home'));
    expect(
      text.style?.color ??
          DefaultTextStyle.of(tester.element(find.text('Home'))).style.color,
      k.accentWords,
    );
  });
}
