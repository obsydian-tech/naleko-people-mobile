import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:people_mobile/auth/auth_controller.dart';
import 'package:people_mobile/auth/session_store.dart';
import 'package:people_mobile/config/app_config.dart';
import 'package:people_mobile/device/lock.dart';
import 'package:people_mobile/main.dart';
import 'package:people_mobile/ui/parts.dart' show AppSpinner;

import '../auth/fakes.dart';
import 'fake_server.dart';

void main() {
  late FakeServer server;
  late FakePhotos camera;
  late AuthController auth;

  setUp(() {
    server = FakeServer();
    camera = FakePhotos();
  });

  Future<void> start(WidgetTester tester) async {
    tester.view.physicalSize = const Size(1170, 2532);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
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

  /// The photo check runs on another thread, so give it real time.
  Future<void> take(WidgetTester tester, [String button = 'take-id']) async {
    await tester.ensureVisible(find.byKey(Key(button)));
    await tester.runAsync(() async {
      await tester.tap(find.byKey(Key(button)));
      for (var i = 0; i < 200; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 50));
        await tester.pump();
        if (find.byType(AppSpinner).evaluate().isEmpty) break;
      }
    });
    await tester.pumpAndSettle();
  }

  Future<void> openCamera(WidgetTester tester) async {
    server.consented = true;
    await start(tester);
    await tap(tester, find.text('Upload ID'));
  }

  testWidgets('leftover copies are tidied when Home opens', (tester) async {
    await start(tester);
    expect(camera.swept, 1);
  });

  testWidgets('the notice comes first, and nothing about documents before it', (
    tester,
  ) async {
    await start(tester);
    expect(find.text('Declaration and consent'), findsOneWidget);
    expect(server.calls, isNot(contains('GET /v1/me/documents')));

    await tap(tester, find.text('Read the privacy notice'));
    expect(
      find.text('Everything you upload is real and belongs to you.'),
      findsOneWidget,
    );
    await tap(tester, find.byKey(const Key('full-notice')));
    expect(find.text('Version 2026-11-1'), findsOneWidget);

    await tap(tester, find.byKey(const Key('accept')));
    expect(
      find.text('Tick the box to agree before you continue.'),
      findsOneWidget,
    );
    expect(server.consented, isFalse);

    await tap(tester, find.byKey(const Key('agree')));
    await tap(tester, find.byKey(const Key('accept')));
    expect(server.consented, isTrue);
    expect(find.text('Upload your ID.'), findsOneWidget);
  });

  testWidgets('a changed notice is shown again, unticked', (tester) async {
    await start(tester);
    await tap(tester, find.text('Read the privacy notice'));
    server.version = '2027-01-1';
    await tap(tester, find.byKey(const Key('agree')));
    await tap(tester, find.byKey(const Key('accept')));
    expect(
      find.text('The privacy notice has changed. Read it and agree again.'),
      findsOneWidget,
    );
    expect(
      tester.widget<CheckboxListTile>(find.byKey(const Key('agree'))).value,
      isFalse,
    );
    expect(server.consented, isFalse);
  });

  testWidgets('a clear photo is shown, sent, and Home says it is with HR', (
    tester,
  ) async {
    camera.next = testPhoto();
    await openCamera(tester);
    await take(tester);
    expect(find.byKey(const Key('id-photo')), findsOneWidget);
    expect(server.calls, isNot(contains('PUT storage')));

    await tap(tester, find.byKey(const Key('send-id')));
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
    expect(find.byKey(const Key('id-photo')), findsNothing);

    await tap(tester, find.byKey(const Key('close')));
    expect(find.text('With HR'), findsOneWidget);
    expect(find.byKey(const Key('upload-id')), findsNothing);
  });

  for (final from in ['NOT_UPLOADED', 'SENT_BACK']) {
    testWidgets(
      'from $from, a sent ID stays With HR while the server catches up',
      (tester) async {
        camera.next = testPhoto();
        server
          ..consented = true
          ..idState = from;
        if (from == 'SENT_BACK') server.idFiles.add({'state': from});
        await start(tester);
        await tap(
          tester,
          find.text(from == 'SENT_BACK' ? 'Upload a new ID' : 'Upload ID'),
        );
        await take(tester);
        await tap(tester, find.byKey(const Key('send-id')));
        await tap(tester, find.byKey(const Key('close')));
        expect(find.text('With HR'), findsOneWidget);
        expect(find.byKey(const Key('upload-id')), findsNothing);

        // Still so after looking at another tab.
        await tap(tester, find.text('Me').last);
        await tap(tester, find.text('Home').last);
        expect(find.byKey(const Key('upload-id')), findsNothing);

        // Once the server lists it, its answer counts again.
        server.catchUp('SENT_BACK');
        await tap(tester, find.text('Me').last);
        await tap(tester, find.text('Home').last);
        expect(find.text('Upload a new ID'), findsOneWidget);
      },
    );
  }

  testWidgets('a dark or blurred photo is never sent', (tester) async {
    camera.next = testPhoto(light: 0.2);
    await openCamera(tester);
    await take(tester);
    expect(
      find.text('The photo is too dark. Take the photo again in good light.'),
      findsOneWidget,
    );
    camera.next = testPhoto(blur: 10);
    await take(tester);
    expect(
      find.text('The photo is blurry. Take the photo again in good light.'),
      findsOneWidget,
    );
    expect(find.byKey(const Key('send-id')), findsNothing);
    expect(server.calls, isNot(contains('POST /v1/me/documents/upload-url')));
  });

  testWidgets('with the camera refused a photo can still be chosen', (
    tester,
  ) async {
    camera
      ..refused = true
      ..next = testPhoto();
    await openCamera(tester);
    await take(tester);
    expect(
      find.text('The camera is off. Turn it on in Settings, Naleko People.'),
      findsOneWidget,
    );
    await take(tester, 'choose-id');
    expect(find.byKey(const Key('send-id')), findsOneWidget);
  });

  testWidgets('with no connection the photo is kept for another try', (
    tester,
  ) async {
    camera.next = testPhoto();
    await openCamera(tester);
    await take(tester);
    server.offline = true;
    await tap(tester, find.byKey(const Key('send-id')));
    expect(
      find.text(
        "We can't connect right now. Check your connection and try again.",
      ),
      findsOneWidget,
    );
    expect(find.byKey(const Key('id-photo')), findsOneWidget);
    server.offline = false;
    await tap(tester, find.text('Try again'));
    expect(server.stored, isNotNull);
  });

  testWidgets("the server's refusal is shown in its words", (tester) async {
    camera.next = testPhoto();
    await openCamera(tester);
    await take(tester);
    server.fails['/v1/me/documents/upload-url'] = (
      403,
      'Accept the privacy notice first.',
    );
    await tap(tester, find.byKey(const Key('send-id')));
    expect(find.text('Accept the privacy notice first.'), findsOneWidget);
    expect(find.byKey(const Key('send-id')), findsNothing);
    expect(find.byKey(const Key('retake')), findsOneWidget);
  });

  testWidgets('a sent-back ID asks for a new one', (tester) async {
    server
      ..consented = true
      ..idState = 'SENT_BACK';
    await start(tester);
    expect(find.text('Needs a new copy'), findsOneWidget);
    expect(find.text('Upload a new ID'), findsOneWidget);
  });

  testWidgets('Home with no connection offers another try', (tester) async {
    server.offline = true;
    await start(tester);
    expect(
      find.text(
        "We can't connect right now. Check your connection and try again.",
      ),
      findsOneWidget,
    );
    server.offline = false;
    await tap(tester, find.text('Try again'));
    expect(find.text('Declaration and consent'), findsOneWidget);
  });

  testWidgets('a paused company has nothing to tap', (tester) async {
    server.fails['/v1/me/consent'] = (403, 'Company paused');
    await start(tester);
    await tap(tester, find.text('Read the privacy notice'));
    await tap(tester, find.byKey(const Key('agree')));
    await tap(tester, find.byKey(const Key('accept')));
    expect(find.text('Changes are switched off for now.'), findsOneWidget);
    expect(find.text('Read the privacy notice'), findsNothing);
  });

  testWidgets('a panel closes when the session ends', (tester) async {
    await openCamera(tester);
    await auth.signOut();
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('take-id')), findsNothing);
    expect(find.byKey(const Key('sign-in')), findsOneWidget);
  });
}
