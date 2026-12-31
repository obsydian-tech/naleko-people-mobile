import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:people_mobile/device/camera.dart';
import 'package:people_mobile/device/push.dart';
import 'package:people_mobile/screens/phone_test.dart';
import 'package:people_mobile/ui/theme.dart';

class FakePush implements Push {
  FakePush({this.supported = true, this.refuse = false});

  @override
  final bool supported;
  final bool refuse;

  @override
  Future<String> register() async {
    if (refuse) throw AlertsRefused();
    return 'abc123';
  }
}

class FakeCamera implements Camera {
  FakeCamera({this.refuse = false});

  final bool refuse;

  @override
  Future<Uint8List?> choosePhoto() async => null;

  @override
  Future<void> sweep() async {}

  @override
  Future<Uint8List?> takePhoto() async {
    if (refuse) throw CameraRefused();
    // A 1 by 1 picture.
    return base64Decode(
      'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mP8z8BQDwAEhQGAhWpMIQAAAABJRU5ErkJggg==',
    );
  }
}

Future<void> open(WidgetTester tester, Push push, Camera camera) =>
    tester.pumpWidget(
      MaterialApp(
        theme: buildAppTheme(brightness: Brightness.light),
        home: Scaffold(
          body: SingleChildScrollView(
            child: PhoneTest(push: push, camera: camera),
          ),
        ),
      ),
    );

void main() {
  testWidgets('turns alerts on and copies the code', (tester) async {
    String? copied;
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        if (call.method == 'Clipboard.setData') {
          copied = (call.arguments as Map)['text'] as String;
        }
        return null;
      },
    );
    await open(tester, FakePush(), FakeCamera());
    expect(find.text('Copy alert code'), findsNothing);
    await tester.tap(find.text('Turn on alerts'));
    await tester.pumpAndSettle();
    expect(find.text('Alerts are on.'), findsOneWidget);
    await tester.tap(find.text('Copy alert code'));
    await tester.pumpAndSettle();
    expect(copied, 'abc123');
  });

  testWidgets('says where to turn alerts on after a no', (tester) async {
    await open(tester, FakePush(refuse: true), FakeCamera());
    await tester.tap(find.text('Turn on alerts'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Alerts are off.'), findsOneWidget);
    expect(find.text('Copy alert code'), findsNothing);
  });

  testWidgets('a phone without alerts shows only the camera', (tester) async {
    await open(tester, FakePush(supported: false), FakeCamera());
    expect(find.text('Turn on alerts'), findsNothing);
    expect(find.text('Take a photo'), findsOneWidget);
  });

  testWidgets('shows the photo taken', (tester) async {
    await open(tester, FakePush(), FakeCamera());
    await tester.tap(find.text('Take a photo'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('photo')), findsOneWidget);
  });

  testWidgets('says where to turn the camera on after a no', (tester) async {
    await open(tester, FakePush(), FakeCamera(refuse: true));
    await tester.tap(find.text('Take a photo'));
    await tester.pumpAndSettle();
    expect(find.textContaining('The camera is off.'), findsOneWidget);
  });

  test('a refusal from the iPhone side is named', () async {
    TestWidgetsFlutterBinding.ensureInitialized().defaultBinaryMessenger
        .setMockMethodCallHandler(
          ApplePush.channel,
          (call) async => throw PlatformException(code: 'refused'),
        );
    expect(ApplePush().register(), throwsA(isA<AlertsRefused>()));
  });
}
