import 'dart:async';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:people_mobile/auth/auth_controller.dart';
import 'package:people_mobile/auth/session_store.dart';
import 'package:people_mobile/config/app_config.dart';
import 'package:people_mobile/device/lock.dart';
import 'package:people_mobile/main.dart';
import 'package:phone_parts/phone_parts.dart';

import '../auth/fakes.dart';
import 'fake_server.dart';

/// Review of PR 27: the upright page leaves room for the words (F-1), the
/// camera's words can be read over a white page (F-2), and the Home button
/// shows it is busy while the read at the tap runs (F-3).
void main() {
  late FakeServer server;
  late FakeShots shots;

  setUp(() {
    server = FakeServer()
      ..consented = true
      ..idState = 'ACCEPTED';
    shots = FakeShots();
  });

  Future<void> start(
    WidgetTester tester, {
    required Size phone,
    double top = 0,
    double bottom = 0,
  }) async {
    tester.view.physicalSize = Size(phone.width * 3, phone.height * 3);
    tester.view.devicePixelRatio = 3;
    tester.view.padding = FakeViewPadding(top: top * 3, bottom: bottom * 3);
    tester.view.viewPadding = FakeViewPadding(top: top * 3, bottom: bottom * 3);
    addTearDown(tester.view.reset);
    tester.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
    final auth = AuthController(
      gateway: FakeGateway(
        fakeIdToken(expires: DateTime.now().add(const Duration(hours: 1))),
      ),
      store: MemorySessionStore(),
      lock: const NoLock(),
    );
    await tester.pumpWidget(
      NalekoPeopleApp(
        config: const AppConfig(
          apiBaseUrl: 'https://api.test',
          cognitoRegion: 'r',
          cognitoUserPoolId: 'p',
          cognitoClientId: 'c',
        ),
        auth: auth,
        onboardingApi: server.api,
        camera: FakePhotos(),
        viewfinder: shots,
        files: FakeChooser(),
      ),
    );
    await tester.pumpAndSettle();
    await auth.signIn('test@example.com', 'pw');
    await tester.pumpAndSettle();
  }

  Finder key(String k) => find.byKey(Key(k));

  Future<void> tap(WidgetTester tester, Finder f) async {
    await tester.ensureVisible(f);
    await tester.tap(f);
    await tester.pumpAndSettle();
  }

  /// "Yes, send it", then real time until the screen has an end.
  Future<void> send(WidgetTester tester) async {
    await tester.runAsync(() async {
      await tester.tap(key('send-id'));
      for (var i = 0; i < 200; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 50));
        await tester.pump(const Duration(milliseconds: 500));
        if (key('done').evaluate().isNotEmpty ||
            key('retake').evaluate().isNotEmpty) {
          break;
        }
      }
    });
    await tester.pumpAndSettle();
  }

  /// Every word is above the first button at the bottom, and on the screen.
  void wordsAbove(WidgetTester tester, List<String> words, Size phone) {
    final buttons = [
      for (final k in ['send-id', 'done', 'again', 'retake'])
        if (key(k).evaluate().isNotEmpty) tester.getRect(key(k)).top,
    ];
    final footer = buttons.reduce((a, b) => a < b ? a : b);
    for (final w in words) {
      final at = find.textContaining(w);
      expect(at, findsWidgets, reason: w);
      final r = tester.getRect(at.first);
      expect(r.bottom, lessThanOrEqualTo(footer + 0.5), reason: '$w is hidden');
      expect(r.top, greaterThanOrEqualTo(0), reason: w);
      expect(r.bottom, lessThanOrEqualTo(phone.height), reason: w);
    }
  }

  const phones = [(Size(390, 844), 47.0, 34.0), (Size(375, 667), 20.0, 0.0)];

  for (final (phone, top, bottom) in phones) {
    group(
      'an upright page on ${phone.width.toInt()} by ${phone.height.toInt()}',
      () {
        Future<void> toPreview(WidgetTester tester) async {
          shots.next = testPhoto();
          await start(tester, phone: phone, top: top, bottom: bottom);
          await tap(tester, find.text('Take photo'));
          await tap(tester, find.bySemanticsLabel('Take photo'));
        }

        testWidgets('the question stays above "Yes, send it"', (tester) async {
          await toPreview(tester);
          wordsAbove(tester, ['Can you read it?'], phone);
          // Still a page you can judge: at least this tall, and upright.
          final r = tester.getRect(key('id-photo'));
          expect(r.height, greaterThan(phone.height > 800 ? 300 : 100));
          expect(r.height, greaterThan(r.width));
        });

        testWidgets('"With HR." and the ticks stay above Done', (tester) async {
          await toPreview(tester);
          await send(tester);
          wordsAbove(tester, ['Light enough', 'Sharp', 'With HR.'], phone);
        });

        testWidgets('a dark photo shows its reason above Retake', (
          tester,
        ) async {
          shots.next = testPhoto(light: 0.2);
          await start(tester, phone: phone, top: top, bottom: bottom);
          await tap(tester, find.text('Take photo'));
          await tap(tester, find.bySemanticsLabel('Take photo'));
          await send(tester);
          wordsAbove(tester, [
            'Too dark',
            'Move to better light and try again.',
          ], phone);
        });

        testWidgets('no connection shows its line above Try again', (
          tester,
        ) async {
          server.storageFails = true;
          await toPreview(tester);
          await send(tester);
          wordsAbove(tester, ['Sharp', "We can't connect right now"], phone);
        });
      },
    );
  }

  testWidgets('the ID card picture is the size it always was', (tester) async {
    server
      ..idState = 'NOT_UPLOADED'
      ..bankOwed = false;
    shots.next = testPhoto();
    await start(tester, phone: const Size(390, 844), top: 47, bottom: 34);
    await tap(tester, find.text('Take photo'));
    await tap(tester, find.bySemanticsLabel('Take photo'));
    final r = tester.getRect(key('id-photo'));
    expect(r.width / r.height, closeTo(idCardShape, 0.01));
    expect(r.width, closeTo(390 - 36, 1));
  });

  testWidgets('the camera words sit on a dark layer, the frame stays clear', (
    tester,
  ) async {
    final boundary = GlobalKey();
    tester.view.physicalSize = const Size(1170, 2532);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: buildAppTheme(brightness: Brightness.light),
        home: RepaintBoundary(
          key: boundary,
          child: CameraLayout(
            title: 'Bank letter',
            hint: 'Fit all four corners',
            chooseLabel: 'Choose a file',
            shutterLabel: 'Take photo',
            closeLabel: 'Close',
            onClose: () {},
            onChoose: () {},
            onShoot: () {},
            shape: letterShape,
            // A white page behind everything.
            preview: const ColoredBox(color: Color(0xFFFFFFFF)),
          ),
        ),
      ),
    );
    await tester.pump();
    final image = await tester.runAsync(() async {
      final render =
          boundary.currentContext!.findRenderObject()! as RenderRepaintBoundary;
      return render.toImage();
    });
    final data = (await tester.runAsync(
      () => image!.toByteData(format: ui.ImageByteFormat.rawRgba),
    ))!;
    int red(double x, double y) {
      final i = (y.toInt() * image!.width + x.toInt()) * 4;
      return data.getUint8(i);
    }

    // Top strip (title, Close), left margin beside the frame, and the words
    // at the bottom: dark over a white page.
    expect(red(110, 14), lessThan(140));
    expect(red(8, 400), lessThan(140));
    expect(red(8, 830), lessThan(140));
    // Inside the frame the page shows as it is.
    final frame = tester.getRect(find.byType(CameraLayout));
    expect(red(frame.center.dx, frame.center.dy - 40), greaterThan(240));
  });

  testWidgets('the Home button shows it is busy while the read runs', (
    tester,
  ) async {
    await start(tester, phone: const Size(390, 844), top: 47, bottom: 34);
    expect(find.text('Take photo'), findsOneWidget);
    final hold = Completer<void>();
    server.holdNext.add(hold);
    await tester.tap(find.text('Take photo'));
    await tester.pump(const Duration(milliseconds: 100));
    // A turning ring takes the words' place, and a second tap does nothing.
    expect(find.text('Take photo'), findsNothing);
    hold.complete();
    await tester.pumpAndSettle();
    expect(find.text('Bank letter'), findsWidgets);
  });
}
