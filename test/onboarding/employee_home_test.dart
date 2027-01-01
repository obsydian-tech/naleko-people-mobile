import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:people_mobile/auth/auth_controller.dart';
import 'package:people_mobile/auth/session_store.dart';
import 'package:people_mobile/config/app_config.dart';
import 'package:people_mobile/device/lock.dart';
import 'package:people_mobile/main.dart';
import 'package:people_mobile/device/files.dart';

import '../auth/fakes.dart';
import 'fake_server.dart';

void main() {
  late FakeServer server;
  late FakePhotos camera;
  late FakeShots shots;
  late FakeChooser files;
  late AuthController auth;

  setUp(() {
    // Only the ID is owed: its journey alone. Two or more owed is the run
    // (NH-541 part 2, run_test.dart).
    server = FakeServer()..bankOwed = false;
    camera = FakePhotos();
    shots = FakeShots();
    files = FakeChooser();
  });

  Future<void> start(WidgetTester tester) async {
    tester.view.physicalSize = const Size(1170, 2532);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    tester.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
    final expires = DateTime.now().add(const Duration(hours: 1));
    auth = AuthController(
      gateway: FakeGateway(fakeIdToken(expires: expires)),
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
        camera: camera,
        viewfinder: shots,
        files: files,
      ),
    );
    await tester.pumpAndSettle();
    await auth.signIn('test@example.com', 'pw');
    await tester.pumpAndSettle();
  }

  Future<void> tap(WidgetTester tester, Finder f) async {
    await tester.ensureVisible(f);
    await tester.tap(f);
    await tester.pumpAndSettle();
  }

  Finder key(String k) => find.byKey(Key(k));

  /// "Yes, send it". The photo is made ready on another thread, so give it
  /// real time until the screen has an end: Done or Retake.
  Future<void> send(WidgetTester tester, [String button = 'send-id']) async {
    await tester.ensureVisible(key(button));
    await tester.runAsync(() async {
      await tester.tap(key(button));
      for (var i = 0; i < 200; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 50));
        await tester.pump(const Duration(milliseconds: 500));
        final ended =
            key('done').evaluate().isNotEmpty ||
            (key('send-id').evaluate().isEmpty &&
                key('retake').evaluate().isNotEmpty);
        if (ended) break;
      }
    });
    await tester.pumpAndSettle();
  }

  Future<void> shoot(WidgetTester tester) async {
    await tester.tap(find.bySemanticsLabel('Take photo'));
    await tester.pumpAndSettle();
  }

  /// Home, "Take photo", the shutter: "Can you read it?".
  Future<void> preview(WidgetTester tester) async {
    server.consented = true;
    await start(tester);
    await tap(tester, find.text('Take photo'));
    await shoot(tester);
  }

  const offline =
      "We can't connect right now. Check your connection and try again.";

  testWidgets('leftover copies are tidied when Home opens', (tester) async {
    await start(tester);
    expect(camera.swept, 1);
  });

  testWidgets('Home says what is needed and by when', (tester) async {
    final due = DateTime.now().toUtc().add(const Duration(days: 22, hours: 2));
    server.documentsDue = due.toIso8601String().substring(0, 10);
    server.bankOwed = false;
    await start(tester);
    expect(find.text('New ID photo needed'), findsOneWidget);
    expect(find.text('Due in 22 days'), findsOneWidget);
    expect(find.text('Take photo'), findsOneWidget);
  });

  testWidgets('a sent-back ID shows HR\'s reason', (tester) async {
    server
      ..consented = true
      ..idState = 'SENT_BACK';
    server.idFiles.addAll([
      {'state': 'SENT_BACK', 'reason': 'The last one was too dark.'},
      {'state': 'SENT_BACK', 'reason': 'An older reason'},
    ]);
    await start(tester);
    expect(find.text('New ID photo needed'), findsOneWidget);
    expect(find.text('The last one was too dark.'), findsOneWidget);
    expect(find.text('An older reason'), findsNothing);
  });

  testWidgets('the notice comes before the camera, once', (tester) async {
    await start(tester);
    await tap(tester, find.text('Take photo'));
    expect(find.text('Before you upload'), findsOneWidget);
    expect(
      find.text('Everything you upload is real and belongs to you.'),
      findsOneWidget,
    );
    await tap(tester, key('full-notice'));
    expect(find.text('Version 2026-11-1'), findsOneWidget);
    await tap(tester, key('notice-back'));
    expect(find.text('Version 2026-11-1'), findsNothing);

    // Nothing happens until the box is ticked.
    await tap(tester, key('accept'));
    expect(server.consented, isFalse);
    await tap(tester, key('agree'));
    await tap(tester, key('accept'));
    expect(server.consented, isTrue);
    expect(find.text('Fit all four corners'), findsOneWidget);
  });

  testWidgets('leaving the notice accepts nothing', (tester) async {
    server.bankOwed = false;
    await start(tester);
    await tap(tester, find.text('Take photo'));
    await tap(tester, key('back'));
    expect(server.consented, isFalse);
    expect(find.text('New ID photo needed'), findsOneWidget);
  });

  testWidgets('a changed notice is shown again, unticked', (tester) async {
    await start(tester);
    await tap(tester, find.text('Take photo'));
    server.version = '2027-01-1';
    await tap(tester, key('agree'));
    await tap(tester, key('accept'));
    expect(
      find.text('The privacy notice has changed. Read it and agree again.'),
      findsOneWidget,
    );
    expect(server.consented, isFalse);
    // Unticked again: the button does nothing.
    await tap(tester, key('accept'));
    expect(server.calls.where((c) => c == 'POST /v1/me/consent'), hasLength(1));
  });

  testWidgets('a clear photo is seen, checked, sent and with HR', (
    tester,
  ) async {
    shots.next = testPhoto();
    server.bankOwed = false;
    await preview(tester);
    expect(find.text('Can you read it?'), findsOneWidget);
    expect(server.calls, isNot(contains('PUT storage')));

    await send(tester);
    expect(find.text('Checking your photo'), findsOneWidget);
    expect(find.text('Light enough'), findsOneWidget);
    expect(find.text('Sharp'), findsOneWidget);
    expect(find.text('With HR.'), findsOneWidget);
    expect(server.linkAsked, {
      'documentType': 'NATIONAL_ID',
      'fileName': 'national-id.jpg',
      'contentType': 'image/jpeg',
      'fileSize': server.stored!.length,
    });
    expect(server.storedHeaders!['content-type'], 'image/jpeg');
    expect(
      server.storedHeaders!.keys.map((k) => k.toLowerCase()),
      isNot(contains('authorization')),
    );

    await tap(tester, key('done'));
    expect(find.text("You're all set for today"), findsOneWidget);
    expect(find.text('HR is checking your ID.'), findsOneWidget);
    expect(key('upload-id'), findsNothing);
  });

  testWidgets('while another document is owed, Home does not say all set', (
    tester,
  ) async {
    // A sent-back ID goes first and alone, with the bank letter still owed.
    server
      ..bankOwed = true
      ..idState = 'SENT_BACK'
      ..idFiles.add({'state': 'SENT_BACK', 'reason': 'Too dark.'});
    shots.next = testPhoto();
    await preview(tester);
    await send(tester);
    await tap(tester, key('done'));
    // The row for the ID with HR is gone: the card for the bank letter, the
    // ring and the panel say the rest.
    expect(find.text('With HR'), findsNothing);
    expect(find.text('Upload bank letter'), findsOneWidget);
    expect(find.text("You're all set for today"), findsNothing);
  });

  testWidgets('a PDF from Files is sent as it is', (tester) async {
    final bytes = Uint8List.fromList('%PDF-1.7 made up'.codeUnits);
    files.next = ChosenFile(name: 'my-id.pdf', bytes: bytes);
    server.consented = true;
    await start(tester);
    await tap(tester, find.text('Take photo'));
    await tap(tester, find.text('Choose a file'));
    await tap(tester, key('from-files'));
    expect(find.text('my-id.pdf'), findsOneWidget);
    expect(find.text('Can you read it?'), findsNothing);

    await send(tester);
    // No tick for a check that did not run.
    expect(find.text('Light enough'), findsNothing);
    expect(find.text('With HR.'), findsOneWidget);
    expect(server.linkAsked!['contentType'], 'application/pdf');
    expect(server.linkAsked!['fileName'], 'national-id.pdf');
    expect(server.stored, bytes);
  });

  testWidgets('a file over 10 MB is not sent', (tester) async {
    final bytes = Uint8List(10 * 1024 * 1024 + 1)..setAll(0, '%PDF'.codeUnits);
    files.next = ChosenFile(name: 'big.pdf', bytes: bytes);
    server.consented = true;
    await start(tester);
    await tap(tester, find.text('Take photo'));
    await tap(tester, find.text('Choose a file'));
    await tap(tester, key('from-files'));
    await send(tester);
    expect(find.textContaining("This file can't be used."), findsOneWidget);
    expect(server.linkAsked, isNull);
  });

  for (final from in ['NOT_UPLOADED', 'SENT_BACK']) {
    testWidgets(
      'from $from, a sent ID stays With HR while the server catches up',
      (tester) async {
        shots.next = testPhoto();
        server.bankOwed = false;
        server.idState = from;
        if (from == 'SENT_BACK') server.idFiles.add({'state': from});
        await preview(tester);
        await send(tester);
        await tap(tester, key('done'));
        expect(key('upload-id'), findsNothing);

        // Still so after looking at another tab.
        await tap(tester, find.text('Me').last);
        await tap(tester, find.text('Home').last);
        expect(key('upload-id'), findsNothing);

        // Once the server lists it, its answer counts again.
        server.catchUp('SENT_BACK');
        await tap(tester, find.text('Me').last);
        await tap(tester, find.text('Home').last);
        expect(key('upload-id'), findsOneWidget);
      },
    );
  }

  for (final (name, photo, ticks) in [
    ('dark', testPhoto(light: 0.2), ['Too dark']),
    ('blurred', testPhoto(blur: 10), ['Light enough', 'Sharp']),
  ]) {
    testWidgets('a $name photo is never sent', (tester) async {
      shots.next = photo;
      await preview(tester);
      await send(tester);
      for (final tick in ticks) {
        expect(find.text(tick), findsOneWidget);
      }
      if (name == 'dark') expect(find.text('Sharp'), findsNothing);
      expect(find.text('Move to better light and try again.'), findsOneWidget);
      expect(server.calls, isNot(contains('POST /v1/me/documents/upload-url')));

      // Retake opens the camera again.
      shots.next = testPhoto();
      await tap(tester, key('retake'));
      await shoot(tester);
      await send(tester);
      expect(find.text('With HR.'), findsOneWidget);
    });
  }

  testWidgets('closing the camera after a failed check goes Home', (
    tester,
  ) async {
    shots.next = testPhoto(light: 0.2);
    await preview(tester);
    await send(tester);
    await tap(tester, key('retake'));
    await tap(tester, find.bySemanticsLabel('Close'));
    expect(key('retake'), findsNothing);
    expect(key('upload-id'), findsOneWidget);
  });

  testWidgets('the session ending with the camera open shows sign-in', (
    tester,
  ) async {
    shots.next = testPhoto();
    await preview(tester);
    await tap(tester, key('retake'));
    await auth.signOut();
    await tester.pumpAndSettle();
    expect(key('sign-in'), findsOneWidget);
  });

  testWidgets('the ID is covered as soon as the app is not in use', (
    tester,
  ) async {
    shots.next = testPhoto();
    server.consented = true;
    await start(tester);
    await tap(tester, find.text('Take photo'));
    for (final screen in ['camera', 'preview']) {
      expect(key('privacy-cover'), findsNothing, reason: screen);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      await tester.pump();
      expect(key('privacy-cover'), findsOneWidget, reason: screen);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();
      expect(key('privacy-cover'), findsNothing, reason: screen);
      if (screen == 'camera') await shoot(tester);
    }
  });

  testWidgets('with the camera refused a photo can still be chosen', (
    tester,
  ) async {
    shots.refused = true;
    camera.next = testPhoto();
    server.consented = true;
    await start(tester);
    await tap(tester, find.text('Take photo'));
    expect(find.textContaining('The camera is off.'), findsOneWidget);
    await tap(tester, find.text('Choose a file'));
    await tap(tester, key('from-photos'));
    expect(key('send-id'), findsOneWidget);
  });

  testWidgets('with no connection the photo is kept for another try', (
    tester,
  ) async {
    shots.next = testPhoto();
    await preview(tester);
    server.offline = true;
    await send(tester);
    expect(find.text(offline), findsOneWidget);
    expect(key('id-photo'), findsOneWidget);
    server.offline = false;
    await tap(tester, key('again'));
    expect(server.stored, isNotNull);
    expect(find.text('With HR.'), findsOneWidget);
  });

  testWidgets("the server's refusal is shown in its words", (tester) async {
    shots.next = testPhoto();
    await preview(tester);
    server.fails['/v1/me/documents/upload-url'] = (
      403,
      'Accept the privacy notice first.',
    );
    await send(tester);
    expect(find.text('Accept the privacy notice first.'), findsOneWidget);
    expect(key('again'), findsNothing);
    expect(key('retake'), findsOneWidget);
  });

  testWidgets('Home with no connection offers another try', (tester) async {
    server.offline = true;
    await start(tester);
    expect(find.text(offline), findsOneWidget);
    server.offline = false;
    server.bankOwed = false;
    await tap(tester, find.text('Try again'));
    expect(find.text('New ID photo needed'), findsOneWidget);
  });

  testWidgets('a paused company has nothing to tap', (tester) async {
    server.fails['/v1/me/consent'] = (403, 'Company paused');
    await start(tester);
    await tap(tester, find.text('Take photo'));
    await tap(tester, key('agree'));
    await tap(tester, key('accept'));
    expect(find.text('Changes are switched off for now.'), findsOneWidget);
    expect(find.text('Take photo'), findsNothing);
  });

  testWidgets('the check screen closes when the session ends', (tester) async {
    shots.next = testPhoto();
    await preview(tester);
    await auth.signOut();
    await tester.pumpAndSettle();
    expect(key('send-id'), findsNothing);
    expect(key('sign-in'), findsOneWidget);
  });
}
