import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:people_mobile/ui/shell.dart';
import 'package:people_mobile/ui/theme.dart';

Future<void> open(
  WidgetTester tester, {
  TargetPlatform platform = TargetPlatform.iOS,
  double textScale = 1,
  bool reduceMotion = false,
  bool disableAnimations = false,
  Brightness brightness = Brightness.light,
}) async {
  tester.view.physicalSize = const Size(390, 844);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  tester.platformDispatcher.platformBrightnessTestValue = brightness;
  addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
  tester.platformDispatcher.textScaleFactorTestValue = textScale;
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
  tester.platformDispatcher.accessibilityFeaturesTestValue =
      FakeAccessibilityFeatures(
        reduceMotion: reduceMotion,
        disableAnimations: disableAnimations,
      );
  addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
  await tester.pumpWidget(
    MaterialApp(
      theme: buildAppTheme(brightness: Brightness.light, platform: platform),
      darkTheme: buildAppTheme(brightness: Brightness.dark, platform: platform),
      home: const AppShell(),
    ),
  );
  await tester.pumpAndSettle();
}

double contrast(Color a, Color b) {
  final la = a.computeLuminance(), lb = b.computeLuminance();
  return (la > lb ? la + 0.05 : lb + 0.05) / (la > lb ? lb + 0.05 : la + 0.05);
}

void main() {
  for (final platform in [TargetPlatform.iOS, TargetPlatform.android]) {
    group('on ${platform.name}', () {
      testWidgets('opens on an empty home with three tabs', (tester) async {
        await open(tester, platform: platform);
        expect(find.text('Nothing to do now'), findsOneWidget);
        for (final t in ['Home', 'Me', 'Help']) {
          expect(find.text(t), findsWidgets);
        }
        expect(tester.takeException(), isNull);
      });

      testWidgets('tabs switch', (tester) async {
        await open(tester, platform: platform);
        await tester.tap(find.text('Me').last);
        await tester.pumpAndSettle();
        expect(find.text('Your details will be here.'), findsOneWidget);
        await tester.tap(find.text('Help').last);
        await tester.pumpAndSettle();
        expect(find.text('Ask HR a question here.'), findsOneWidget);
      });

      testWidgets('dark look works', (tester) async {
        await open(tester, platform: platform, brightness: Brightness.dark);
        final ctx = tester.element(find.text('Nothing to do now'));
        expect(ctx.colors.background, const Color(0xFF000000));
        expect(tester.takeException(), isNull);
      });

      testWidgets('largest text does not break the screen', (tester) async {
        await open(tester, platform: platform, textScale: 2.5);
        expect(tester.takeException(), isNull);
        await tester.tap(find.text('Ask HR'));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      });

      testWidgets('bottom panel opens and closes', (tester) async {
        await open(tester, platform: platform);
        await tester.tap(find.text('Ask HR'));
        await tester.pumpAndSettle();
        expect(find.text('This is coming soon.'), findsOneWidget);
        await tester.tap(find.text('Close'));
        await tester.pumpAndSettle();
        expect(find.text('This is coming soon.'), findsNothing);
      });
    });
  }

  // iPhone sets "Reduce Motion"; Android sets "remove animations".
  for (final (name, reduce, disable) in [
    ('iPhone Reduce Motion', true, false),
    ('Android remove animations', false, true),
  ]) {
    testWidgets('no movement with $name', (tester) async {
      await open(tester, reduceMotion: reduce, disableAnimations: disable);
      await tester.tap(find.text('Me').last);
      // One frame is enough: nothing animates.
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 1));
      expect(find.text('Your details will be here.'), findsOneWidget);
      expect(find.text('Nothing to do now'), findsNothing);
    });
  }

  testWidgets('movement still happens when neither is set', (tester) async {
    await open(tester);
    await tester.tap(find.text('Me').last);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 1));
    expect(find.text('Nothing to do now'), findsOneWidget);
  });

  testWidgets('company colour changes the accent', (tester) async {
    final theme = buildAppTheme(
      brightness: Brightness.light,
      accent: const Color(0xFF2BB3A3),
    );
    expect(theme.extension<AppColors>()!.accent, const Color(0xFF2BB3A3));
  });

  test('text on any company colour reads, in light and dark', () {
    for (final accent in const [
      Color(0xFF5B4BD6),
      Color(0xFF2BB3A3),
      Color(0xFFE49831),
      Color(0xFF1A0A54),
      Color(0xFFFFE9D1),
      Color(0xFF8C8DAF),
    ]) {
      for (final look in [AppColors.light(accent), AppColors.dark(accent)]) {
        expect(
          contrast(look.accent, look.onAccent),
          greaterThanOrEqualTo(4.5),
          reason: 'text on $accent',
        );
        expect(
          contrast(look.accentInk, look.card),
          greaterThanOrEqualTo(2.9),
          reason: 'icon $accent',
        );
      }
    }
  });

  testWidgets(
    'Me, Help and the panel hold at 2.5 times text, dark, short screen',
    (tester) async {
      await open(
        tester,
        platform: TargetPlatform.android,
        textScale: 2.5,
        brightness: Brightness.dark,
      );
      tester.view.physicalSize = const Size(390, 360);
      await tester.pumpAndSettle();
      for (final t in ['Me', 'Help']) {
        await tester.tap(find.text(t).last);
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      }
      await tester.tap(find.text('Home').last);
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Ask HR'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Ask HR'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    },
  );
}
