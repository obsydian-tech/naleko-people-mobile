import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:people_mobile/main.dart';
import 'package:people_mobile/ui/theme.dart';

Future<void> open(
  WidgetTester tester, {
  TargetPlatform platform = TargetPlatform.iOS,
  double textScale = 1,
  bool reduceMotion = false,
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
      FakeAccessibilityFeatures(disableAnimations: reduceMotion);
  addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
  await tester.pumpWidget(NalekoPeopleApp(platform: platform));
  await tester.pumpAndSettle();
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

  testWidgets('no movement when the phone asks for reduced motion', (
    tester,
  ) async {
    await open(tester, reduceMotion: true);
    await tester.tap(find.text('Me').last);
    // One frame is enough: nothing animates.
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 1));
    expect(find.text('Your details will be here.'), findsOneWidget);
    expect(find.text('Nothing to do now'), findsNothing);
  });

  testWidgets('company colour changes the accent', (tester) async {
    final theme = buildAppTheme(
      brightness: Brightness.light,
      accent: const Color(0xFF2BB3A3),
    );
    expect(theme.extension<AppColors>()!.accent, const Color(0xFF2BB3A3));
  });
}
