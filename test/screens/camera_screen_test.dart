import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:people_mobile/device/camera.dart';
import 'package:people_mobile/device/files.dart';
import 'package:people_mobile/device/viewfinder.dart';
import 'package:people_mobile/screens/camera_screen.dart';
import 'package:phone_parts/phone_parts.dart';

// A 1 by 1 picture.
final picture = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mP8z8BQDwAEhQGAhWpMIQAAAABJRU5ErkJggg==',
);

class FakeViewfinder implements Viewfinder {
  FakeViewfinder({this.refuse = false, this.broken = 0, this.badShot = false});

  final bool refuse;

  /// How many starts fail first.
  int broken;
  final bool badShot;
  int starts = 0;
  int stops = 0;
  int shots = 0;

  @override
  Future<void> start({bool highest = false}) async {
    starts++;
    if (refuse) throw CameraRefused();
    if (broken > 0) {
      broken--;
      throw StateError('no camera');
    }
  }

  @override
  Widget preview() => const ColoredBox(key: Key('live'), color: Colors.green);

  @override
  Future<Uint8List> shoot() async {
    shots++;
    if (badShot) throw StateError('no shot');
    return picture;
  }

  @override
  Future<void> stop() async => stops++;
}

class FakePhotos implements Camera {
  @override
  Future<Uint8List?> choosePhoto() async => picture;

  @override
  Future<Uint8List?> takePhoto() async => null;

  @override
  Future<void> sweep() async {}
}

class FakeFiles implements FileChooser {
  FakeFiles([this.file]);

  final ChosenFile? file;

  @override
  Future<ChosenFile?> chooseFile() async => file;
}

final pdf = ChosenFile(
  name: 'bank.pdf',
  bytes: Uint8List.fromList('%PDF-1.7'.codeUnits),
);

class Opened {
  ChosenFile? got;
  bool closed = false;
}

Future<Opened> open(
  WidgetTester tester,
  FakeViewfinder viewfinder, {
  FakeFiles? files,
  double textScale = 1,
  Size size = const Size(390, 844),
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final opened = Opened();
  await tester.pumpWidget(
    MaterialApp(
      theme: buildAppTheme(brightness: Brightness.light),
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(
          disableAnimations: true,
          textScaler: TextScaler.linear(textScale),
        ),
        child: child!,
      ),
      home: Builder(
        builder: (context) => TextButton(
          onPressed: () async {
            opened.got = await openCamera(
              context,
              title: 'ID card',
              viewfinder: viewfinder,
              photos: FakePhotos(),
              files: files ?? FakeFiles(),
            );
            opened.closed = true;
          },
          child: const Text('open'),
        ),
      ),
    ),
  );
  await tester.tap(find.text('open'));
  await tester.pumpAndSettle();
  return opened;
}

Finder get shutter => find.bySemanticsLabel('Take photo');

/// 'shutter', 'camera-close', 'camera-file' (top right) and 'camera-choose'
/// (the words) are the screen's own controls; the rest are keys.
Future<void> tap(WidgetTester tester, String what) async {
  await tester.tap(switch (what) {
    'shutter' => shutter,
    'camera-close' => find.bySemanticsLabel('Close'),
    'camera-file' => find.bySemanticsLabel('Choose a file').first,
    'camera-choose' => find.text('Choose a file'),
    _ => find.byKey(Key(what)),
  });
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('shows the live picture and takes a photo', (tester) async {
    final viewfinder = FakeViewfinder();
    final opened = await open(tester, viewfinder);
    expect(find.text('ID card'), findsOneWidget);
    expect(find.text('Fit all four corners'), findsOneWidget);
    expect(find.byKey(const Key('live')), findsOneWidget);
    await tap(tester, 'shutter');
    expect(opened.got!.bytes, picture);
    expect(viewfinder.shots, 1);
    expect(viewfinder.stops, greaterThan(0));
  });

  testWidgets('closing gives nothing and lets the camera go', (tester) async {
    final viewfinder = FakeViewfinder();
    final opened = await open(tester, viewfinder);
    await tap(tester, 'camera-close');
    expect(opened.closed, isTrue);
    expect(opened.got, isNull);
    expect(viewfinder.stops, greaterThan(0));
  });

  testWidgets('a refused camera still lets the person choose a PDF', (
    tester,
  ) async {
    final opened = await open(
      tester,
      FakeViewfinder(refuse: true),
      files: FakeFiles(pdf),
    );
    expect(find.textContaining('The camera is off.'), findsOneWidget);
    await tap(tester, 'shutter');
    expect(opened.closed, isFalse);
    await tap(tester, 'camera-choose');
    await tap(tester, 'from-files');
    expect(opened.got!.isPdf, isTrue);
    expect(opened.got!.name, 'bank.pdf');
  });

  testWidgets('a photo can be chosen from the library', (tester) async {
    final opened = await open(tester, FakeViewfinder());
    await tap(tester, 'camera-file');
    await tap(tester, 'from-photos');
    expect(opened.got!.bytes, picture);
    expect(opened.got!.isPdf, isFalse);
  });

  testWidgets('backing out of Files stays on the camera', (tester) async {
    final opened = await open(tester, FakeViewfinder());
    await tap(tester, 'camera-choose');
    await tap(tester, 'from-files');
    expect(opened.closed, isFalse);
    expect(shutter, findsOneWidget);
  });

  testWidgets('a camera that will not open can be tried again', (tester) async {
    final viewfinder = FakeViewfinder(broken: 1);
    await open(tester, viewfinder);
    expect(find.textContaining('could not be opened'), findsOneWidget);
    await tap(tester, 'camera-again');
    expect(find.byKey(const Key('live')), findsOneWidget);
    expect(viewfinder.starts, 2);
  });

  testWidgets('a failed shot says so and the shutter still works', (
    tester,
  ) async {
    final viewfinder = FakeViewfinder(badShot: true);
    final opened = await open(tester, viewfinder);
    await tap(tester, 'shutter');
    expect(find.textContaining('could not be opened'), findsOneWidget);
    await tap(tester, 'shutter');
    expect(viewfinder.shots, 2);
    expect(opened.closed, isFalse);
  });

  testWidgets('leaving the app lets the camera go and coming back reopens', (
    tester,
  ) async {
    final viewfinder = FakeViewfinder();
    await open(tester, viewfinder);
    final binding = tester.binding;
    binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    await tester.pumpAndSettle();
    expect(viewfinder.stops, 0);
    binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpAndSettle();
    expect(viewfinder.stops, 1);
    expect(viewfinder.starts, 2);
    expect(find.byKey(const Key('live')), findsOneWidget);
  });

  testWidgets('fits a small phone with very large text', (tester) async {
    await open(
      tester,
      FakeViewfinder(),
      textScale: 2.5,
      size: const Size(320, 568),
    );
    expect(tester.takeException(), isNull);
  });

  test('a PDF is known by what is inside', () {
    expect(pdf.isPdf, isTrue);
    expect(ChosenFile(name: 'x.pdf', bytes: picture).isPdf, isFalse);
  });
}
