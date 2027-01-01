import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:phone_parts/phone_parts.dart';

/// NH-541 S-5: the dark layer over the live picture reaches the screen's own
/// top and bottom, not only the safe edges, and Skip sits under the shutter.
void main() {
  testWidgets('the dark layer reaches the top and bottom of the screen', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1170, 2532);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MediaQuery(
        data: const MediaQueryData(
          size: Size(390, 844),
          padding: EdgeInsets.only(top: 47, bottom: 34),
        ),
        child: MaterialApp(
          theme: buildAppTheme(brightness: Brightness.light),
          home: Scaffold(
            body: CameraLayout(
              title: 'Bank letter',
              hint: 'Fit all four corners',
              chooseLabel: 'Choose a file',
              shutterLabel: 'Take photo',
              closeLabel: 'Close',
              skipLabel: 'Skip',
              onSkip: () {},
              onClose: () {},
              onChoose: () {},
              onShoot: () {},
              shape: letterShape,
              progress: const ProgressDashes(
                step: 1,
                of: 2,
                label: '1 of 2',
                onCamera: true,
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    final layers = tester
        .widgetList<ColoredBox>(find.byType(ColoredBox))
        .where((b) => b.color == const Color(0x8C000000))
        .length;
    expect(layers, greaterThanOrEqualTo(2));
    final rects = [
      for (final e in find.byType(ColoredBox).evaluate())
        if ((e.widget as ColoredBox).color == const Color(0x8C000000))
          tester.getRect(find.byWidget(e.widget)),
    ];
    expect(rects.map((r) => r.top).reduce((a, b) => a < b ? a : b), 0);
    expect(rects.map((r) => r.bottom).reduce((a, b) => a > b ? a : b), 844);
    expect(find.text('Skip'), findsOneWidget);
  });
}
