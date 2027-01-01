import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:material_ui/material_ui.dart';
import 'package:people_mobile/auth/auth_controller.dart';
import 'package:people_mobile/auth/session_store.dart';
import 'package:people_mobile/config/app_config.dart';
import 'package:people_mobile/device/files.dart';
import 'package:people_mobile/device/lock.dart';
import 'package:people_mobile/main.dart';
import 'package:people_mobile/onboarding/photo_check.dart';

import '../auth/fakes.dart';
import 'fake_server.dart';

/// NH-541 part 1: which card Home shows for what is owed, and any one document
/// going through the same journey as the ID.
void main() {
  late FakeServer server;
  late FakePhotos camera;
  late FakeShots shots;
  late FakeChooser files;

  setUp(() {
    server = FakeServer()..consented = true;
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

  Map<String, dynamic> doc(
    String type,
    String state, {
    bool required = true,
    List<Map<String, dynamic>> files = const [],
  }) => {'type': type, 'required': required, 'state': state, 'files': files};

  Future<void> send(WidgetTester tester) async {
    await tester.ensureVisible(key('send-id'));
    await tester.runAsync(() async {
      await tester.tap(key('send-id'));
      for (var i = 0; i < 200; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 50));
        await tester.pump(const Duration(milliseconds: 500));
        if (key('done').evaluate().isNotEmpty) break;
      }
    });
    await tester.pumpAndSettle();
  }

  group('which card Home shows', () {
    testWidgets('two owed, ID not sent back: Upload your documents', (
      tester,
    ) async {
      await start(tester);
      expect(find.text('Upload your documents'), findsOneWidget);
      expect(find.text('Take photo'), findsOneWidget);
      expect(find.text('New ID photo needed'), findsNothing);
    });

    testWidgets('a sent-back ID goes first, whatever else is owed', (
      tester,
    ) async {
      server
        ..idState = 'SENT_BACK'
        ..idFiles.add({'state': 'SENT_BACK', 'reason': 'Too dark.'});
      await start(tester);
      expect(find.text('New ID photo needed'), findsOneWidget);
      expect(find.text('Too dark.'), findsOneWidget);
    });

    testWidgets('only the ID owed: as today', (tester) async {
      server.bankOwed = false;
      await start(tester);
      expect(find.text('New ID photo needed'), findsOneWidget);
    });

    testWidgets('only the bank letter owed', (tester) async {
      server
        ..idState = 'ACCEPTED'
        ..documentsDue = '2099-01-01';
      await start(tester);
      expect(find.text('Upload bank letter'), findsOneWidget);
      expect(find.textContaining('Due in'), findsOneWidget);
      expect(find.text('Take photo'), findsOneWidget);
    });

    testWidgets('a sent-back bank letter shows HR\'s reason', (tester) async {
      server
        ..idState = 'ACCEPTED'
        ..bankState = 'SENT_BACK'
        ..bankFiles.add({'state': 'SENT_BACK', 'reason': 'Page is cut off.'});
      await start(tester);
      expect(find.text('Upload a new letter'), findsOneWidget);
      expect(find.text('Page is cut off.'), findsOneWidget);
    });

    for (final (type, state, words) in [
      ('MATRIC_CERTIFICATE', 'NOT_UPLOADED', 'Upload matric'),
      ('MATRIC_CERTIFICATE', 'SENT_BACK', 'Upload a new certificate'),
      ('TERTIARY_QUALIFICATION', 'NOT_UPLOADED', 'Upload qualification'),
    ]) {
      testWidgets('only $type $state owed: $words', (tester) async {
        server
          ..idState = 'ACCEPTED'
          ..bankOwed = false;
        server.otherDocs.add(doc(type, state));
        await start(tester);
        expect(find.text(words), findsOneWidget);
      });
    }

    testWidgets('nothing owed, only the ID with HR: HR is checking your ID', (
      tester,
    ) async {
      server
        ..idState = 'WITH_HR'
        ..bankOwed = false;
      server.idFiles.add({'state': 'WITH_HR'});
      await start(tester);
      expect(find.text("You're all set for today"), findsOneWidget);
      expect(find.text('HR is checking your ID.'), findsOneWidget);
      expect(find.text('HR is checking your documents.'), findsNothing);
    });

    testWidgets('nothing owed, all accepted: no line about HR', (tester) async {
      server
        ..idState = 'ACCEPTED'
        ..bankOwed = false;
      await start(tester);
      expect(find.text("You're all set for today"), findsOneWidget);
      expect(find.textContaining('HR is checking'), findsNothing);
    });

    testWidgets(
      'another required document with HR: HR is checking your documents',
      (tester) async {
        server
          ..idState = 'ACCEPTED'
          ..bankState = 'WITH_HR'
          ..bankFiles.add({'state': 'WITH_HR'});
        await start(tester);
        expect(find.text("You're all set for today"), findsOneWidget);
        expect(find.text('HR is checking your documents.'), findsOneWidget);
      },
    );

    testWidgets('paused: no card with a button while something is owed', (
      tester,
    ) async {
      server.fails['/v1/me/consent'] = (403, 'Company paused');
      server.consented = false;
      await start(tester);
      await tap(tester, find.text('Take photo'));
      await tap(tester, key('agree'));
      await tap(tester, key('accept'));
      expect(find.text('Changes are switched off for now.'), findsOneWidget);
      expect(find.text('Take photo'), findsNothing);
      expect(find.text('Upload your documents'), findsNothing);
    });

    testWidgets('paused with nothing owed: all set', (tester) async {
      server
        ..idState = 'ACCEPTED'
        ..bankOwed = false
        ..fails['/v1/me/consent'] = (403, 'Company paused');
      await start(tester);
      expect(find.text("You're all set for today"), findsOneWidget);
    });

    testWidgets('paused, sent-back ID not required: all set, no button', (
      tester,
    ) async {
      server
        ..idState = 'SENT_BACK'
        ..idRequired = false
        ..bankOwed = false
        ..consented = false
        ..fails['/v1/me/consent'] = (403, 'Company paused');
      await start(tester);
      await tap(tester, find.text('Take photo'));
      await tap(tester, key('agree'));
      await tap(tester, key('accept'));
      expect(find.text('Changes are switched off for now.'), findsOneWidget);
      expect(find.text("You're all set for today"), findsOneWidget);
      expect(find.text('Take photo'), findsNothing);
      expect(find.text('Upload your documents'), findsNothing);
    });

    testWidgets('a paused read with nothing loaded shows the paused line', (
      tester,
    ) async {
      server.fails['/v1/me'] = (403, 'Company paused');
      await start(tester);
      expect(find.text('Changes are switched off for now.'), findsOneWidget);
      expect(find.byKey(const Key('tile-documents')), findsOneWidget);
    });
  });

  group('the tap reads again first', () {
    testWidgets('what the web sent since is not asked for again', (
      tester,
    ) async {
      server.idState = 'ACCEPTED';
      await start(tester);
      expect(find.text('Upload bank letter'), findsOneWidget);
      server.bankOwed = false;
      await tap(tester, find.text('Take photo'));
      // Nothing opened: Home shows what is left, which is nothing.
      expect(find.text('Bank letter'), findsNothing);
      expect(find.text("You're all set for today"), findsOneWidget);
    });

    testWidgets('a read that fails opens nothing and says so', (tester) async {
      server.idState = 'ACCEPTED';
      await start(tester);
      server.offline = true;
      await tap(tester, find.text('Take photo'));
      expect(
        find.text(
          "We can't connect right now. Check your connection and try again.",
        ),
        findsOneWidget,
      );
      expect(find.text('Bank letter'), findsNothing);
      await tester.pump(const Duration(seconds: 10));
    });
  });

  group('one document, start to end', () {
    testWidgets(
      'the bank letter: upright frame, highest camera, its own type',
      (tester) async {
        server.idState = 'ACCEPTED';
        shots.next = testPhoto();
        await start(tester);
        await tap(tester, find.text('Take photo'));
        expect(find.text('Bank letter'), findsWidgets);
        expect(shots.highest, isTrue);
        await tap(tester, find.bySemanticsLabel('Take photo'));
        await send(tester);
        expect(server.linkAsked!['documentType'], 'BANK_CONFIRMATION');
        expect(server.linkAsked!['fileName'], 'bank-letter.jpg');
        expect(server.calls, contains('PUT storage'));
        expect(find.text('With HR.'), findsOneWidget);
        await tap(tester, key('done'));
        // With HR from the moment it is sent, so Home does not ask again.
        expect(find.text('Upload bank letter'), findsNothing);
        expect(find.text('Take photo'), findsNothing);
      },
    );

    testWidgets('the ID is photographed at the usual setting', (tester) async {
      server.bankOwed = false;
      shots.next = testPhoto();
      await start(tester);
      await tap(tester, find.text('Take photo'));
      expect(shots.highest, isFalse);
    });

    testWidgets('a sent-back letter shows HR\'s reason on the camera', (
      tester,
    ) async {
      server
        ..idState = 'ACCEPTED'
        ..bankState = 'SENT_BACK'
        ..bankFiles.add({'state': 'SENT_BACK', 'reason': 'Page is cut off.'});
      await start(tester);
      await tap(tester, find.text('Take photo'));
      expect(find.byKey(const Key('camera-reason')), findsOneWidget);
      expect(find.text('Page is cut off.'), findsWidgets);
    });

    testWidgets('a PDF letter goes out under its own file name', (
      tester,
    ) async {
      server.idState = 'ACCEPTED';
      files.next = ChosenFile(
        name: 'letter.pdf',
        bytes: Uint8List.fromList('%PDF-1.7 made up'.codeUnits),
      );
      await start(tester);
      await tap(tester, find.text('Take photo'));
      await tap(tester, find.text('Choose a file'));
      await tap(tester, key('from-files'));
      await send(tester);
      expect(server.linkAsked!['fileName'], 'bank-letter.pdf');
      expect(server.linkAsked!['contentType'], 'application/pdf');
    });
  });

  group('a page is kept sharper than a card', () {
    Uint8List letter(int width, int height, {bool noise = false}) {
      final p = img.Image(width: width, height: height);
      img.fill(p, color: img.ColorRgb8(238, 238, 232));
      for (var y = height ~/ 12; y < height * 11 ~/ 12; y += 40) {
        for (var x = width ~/ 10; x < width * 9 ~/ 10; x += 16) {
          final v = noise ? (x * 31 + y * 17) % 200 : 30;
          img.fillRect(
            p,
            x1: x,
            y1: y,
            x2: x + 6,
            y2: y + 18,
            color: img.ColorRgb8(v, v, v + 20),
          );
        }
      }
      return img.encodeJpg(p, quality: 95);
    }

    test('an upright page keeps up to 4032 pixels, the ID 2000', () {
      final bytes = letter(3024, 4032);
      final page = preparePhotoNow(bytes, page: true);
      expect(page.problem, isNull);
      expect(img.decodeJpg(page.jpeg!)!.height, 4032);
      final card = preparePhotoNow(bytes);
      expect(img.decodeJpg(card.jpeg!)!.height, maxSide);
    });

    test('a page over 5 MB loses quality first, and size only if it must', () {
      final bytes = letter(3024, 4032, noise: true);
      final page = preparePhotoNow(bytes, page: true);
      expect(page.jpeg!.length, lessThanOrEqualTo(pageMaxBytes));
    });

    test('made-up small print passes the sharpness check', () {
      final page = preparePhotoNow(letter(3024, 4032), page: true);
      expect(page.problem, isNull);
    });
  });
}
