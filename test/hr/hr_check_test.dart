import 'dart:async';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:phone_parts/phone_parts.dart';
import 'package:material_ui/material_ui.dart';
import 'package:people_mobile/auth/auth_controller.dart';
import 'package:people_mobile/auth/session_store.dart';
import 'package:people_mobile/config/app_config.dart';
import 'package:people_mobile/device/lock.dart';
import 'package:people_mobile/hr/hr_documents_api.dart';
import 'package:people_mobile/main.dart';
import 'package:people_mobile/onboarding/onboarding_api.dart';

import '../auth/fakes.dart';
import '../onboarding/fake_server.dart';
import 'fake_hr_server.dart';

/// The app lock is off, but the phone cannot confirm it is HR.
class _OffLock implements DeviceLock {
  int confirmed = 0;

  @override
  bool get isOn => false;

  @override
  bool get readsFaces => false;

  @override
  Future<FaceSet> faceSet() async => const FaceSet.unreadable();

  @override
  Future<bool> unlock({String? reason, bool carryOnAway = true}) async => true;

  @override
  Future<bool> confirm() async {
    confirmed++;
    return false;
  }
}

void main() {
  late FakeHrServer server;
  late FakeServer mine;
  late AuthController auth;
  late FakeLock lock;

  setUp(() {
    imageCache.clear();
    server = FakeHrServer();
    mine = FakeServer();
    lock = FakeLock();
  });

  Future<void> start(
    WidgetTester tester, {
    List<String> groups = const ['hr_staff'],
    HrDocumentsApi? hrApi,
    bool noAddress = false,
    DeviceLock? appLock,
  }) async {
    tester.view.physicalSize = const Size(1170, 2532);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    tester.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
    auth = AuthController(
      gateway: FakeGateway(
        fakeIdToken(
          groups: groups,
          expires: DateTime.now().add(const Duration(hours: 1)),
        ),
      ),
      store: MemorySessionStore(),
      lock: appLock ?? lock,
    );
    await tester.pumpWidget(
      NalekoPeopleApp(
        config: AppConfig(
          apiBaseUrl: 'https://api.test',
          cognitoRegion: 'r',
          cognitoUserPoolId: 'p',
          cognitoClientId: 'c',
          documentApiBaseUrl: noAddress ? '' : 'https://documents.test',
        ),
        auth: auth,
        onboardingApi: mine.api,
        hrApi: noAddress ? null : (hrApi ?? server.api),
      ),
    );
    await tester.pumpAndSettle();
    await auth.signIn('hr@example.com', 'pw');
    await tester.pumpAndSettle();
  }

  Finder key(String k) => find.byKey(Key(k));

  Future<void> tap(WidgetTester tester, Finder f) async {
    await tester.ensureVisible(f);
    await tester.tap(f);
    await tester.pumpAndSettle();
  }

  /// A message stays a few seconds; let it go before the test ends.
  Future<void> toastGoes(WidgetTester tester) async {
    await tester.pump(const Duration(seconds: 4));
    await tester.pumpAndSettle();
  }

  /// The picture is made ready on another thread: give it real time.
  Future<void> drawn(WidgetTester tester) async {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 300)),
    );
    await tester.pumpAndSettle();
  }

  /// A PDF's pages are made ready one after the other, each decoded for real.
  /// The spinner never settles, so pump by hand and settle at the end.
  Future<void> pagesDrawn(WidgetTester tester) async {
    for (var i = 0; i < 6; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 200)),
      );
      await tester.pump(const Duration(milliseconds: 100));
    }
    await tester.pumpAndSettle();
  }

  Future<void> openPdf(WidgetTester tester) async {
    await start(tester);
    await tester.tap(find.text('Check').first);
    await tester.pump(const Duration(milliseconds: 100));
    await pagesDrawn(tester);
  }

  Future<void> openFirst(WidgetTester tester) async {
    await start(tester);
    await tap(tester, find.text('Check').first);
    await drawn(tester);
  }

  testWidgets('HR Home says how many things need HR, first as a big card', (
    tester,
  ) async {
    await start(tester);
    expect(find.text('2 things need you'), findsOneWidget);
    expect(find.text('Zodwa Ngcobo'), findsOneWidget);
    expect(find.text('ID to check.'), findsOneWidget);
    expect(find.text('Sipho Dlamini'), findsOneWidget);
    expect(find.textContaining('Bank confirmation to check.'), findsOneWidget);
    expect(find.text('Check'), findsNWidgets(2));
    // Listing a document opens nothing.
    expect(server.calls, ['GET /v1/verifications']);
    expect(server.calls.where((c) => c.contains('/url')), isEmpty);
  });

  testWidgets('one waiting says "thing", none says "Nothing needs you"', (
    tester,
  ) async {
    server.waiting.removeLast();
    await start(tester);
    expect(find.text('1 thing needs you'), findsOneWidget);
    server.waiting.clear();
    await tester.pumpWidget(const SizedBox());
    await start(tester);
    expect(find.text('Nothing needs you'), findsOneWidget);
    expect(find.text('Check'), findsNothing);
  });

  testWidgets(
    'Check opens the ID at once and asks for no face or fingerprint',
    (tester) async {
      // NH-566 (Iggie, 1 Jan): the phone asks when the app opens and after
      // 5 minutes away; a Check on a document asks nothing more.
      lock.confirmOpens = false;
      await openFirst(tester);
      expect(lock.confirmed, 0);
      expect(key('hr-id-photo'), findsOneWidget);
      expect(server.calls.where((c) => c.contains('/url')), hasLength(1));
      expect(
        find.text(
          'The ID stays closed until your face or fingerprint is checked.',
        ),
        findsNothing,
      );
    },
  );

  testWidgets('a document that cannot be loaded says so, with no tick', (
    tester,
  ) async {
    server.fails['/v1/documents/doc-1/url'] = (500, 'x');
    await start(tester);
    await tap(tester, find.text('Check').first);
    expect(key('hr-id-photo'), findsNothing);
    expect(server.calls.where((c) => c.contains('/url')), isNotEmpty);
    // The message was not a success, so no tick beside it.
    expect(find.byIcon(AppIcons.check), findsNothing);
    await toastGoes(tester);
  });

  testWidgets('an ID opens the same with the app lock off', (tester) async {
    final off = _OffLock();
    await start(tester, appLock: off);
    await tap(tester, find.text('Check').first);
    await drawn(tester);
    expect(off.confirmed, 0);
    expect(key('hr-id-photo'), findsOneWidget);
  });

  testWidgets('every Check opens without asking', (tester) async {
    await openFirst(tester);
    expect(lock.confirmed, 0);
    expect(key('hr-id-photo'), findsOneWidget);
    await tester.tapAt(const Offset(10, 10));
    await tester.pumpAndSettle();
    await tap(tester, find.text('Check').first);
    await drawn(tester);
    expect(lock.confirmed, 0);
    expect(key('hr-id-photo'), findsOneWidget);
  });

  testWidgets('the panel shows the person, the picture and the ticks', (
    tester,
  ) async {
    await openFirst(tester);
    expect(find.text('Zodwa Ngcobo'), findsWidgets);
    expect(find.text('National ID'), findsOneWidget);
    expect(key('hr-id-photo'), findsOneWidget);
    expect(find.text('Surname matches the record'), findsOneWidget);
    expect(
      find.text('ID number ends in different digits from the record'),
      findsOneWidget,
    );
    expect(find.text('Ask for a new one'), findsOneWidget);
    expect(find.text('Accept document'), findsOneWidget);
    // The file came from storage on the signed link, with no token.
    expect(server.storageHeaders.single.containsKey('Authorization'), false);
  });

  testWidgets('accepting asks first, then the card leaves with a message', (
    tester,
  ) async {
    await openFirst(tester);
    await tap(tester, key('hr-accept'));
    expect(find.text('Accept this document?'), findsOneWidget);
    expect(find.text('This cannot be undone.'), findsOneWidget);
    expect(server.calls.where((c) => c.startsWith('PATCH')), isEmpty);
    await tap(tester, key('hr-accept-sure'));
    final patch = 'PATCH /v1/verifications/doc-1/review';
    expect(server.bodies[patch], {
      'decision': 'PASSED',
      'notes': '',
      'employee_id': 'emp-1',
    });
    expect(server.headers[patch]!['Idempotency-Key'], isNotEmpty);
    expect(server.headers[patch]!['Authorization'], 'Bearer token');
    expect(find.text('Document accepted'), findsOneWidget);
    expect(find.text('Zodwa Ngcobo'), findsNothing);
    expect(find.text('1 thing needs you'), findsOneWidget);
    // The next one steps up as the big card.
    expect(find.text('Sipho Dlamini'), findsOneWidget);
    await toastGoes(tester);
  });

  testWidgets('Cancel on the question goes back to the document', (
    tester,
  ) async {
    await openFirst(tester);
    await tap(tester, key('hr-accept'));
    await tap(tester, key('hr-cancel'));
    expect(key('hr-id-photo'), findsOneWidget);
    expect(server.calls.where((c) => c.startsWith('PATCH')), isEmpty);
  });

  testWidgets('a new one is never asked for without a reason', (tester) async {
    await openFirst(tester);
    await tap(tester, key('hr-ask-new'));
    expect(find.text('Zodwa reads the reason.'), findsOneWidget);
    for (final r in ['Too dark', 'Cut off', 'Wrong document']) {
      expect(find.text(r), findsOneWidget);
    }
    // No reason picked: the button does nothing.
    await tester.tap(key('hr-send-new'), warnIfMissed: false);
    await tester.pumpAndSettle();
    expect(server.calls.where((c) => c.startsWith('PATCH')), isEmpty);
    await tap(tester, find.text('Cut off'));
    await tap(tester, key('hr-send-new'));
    expect(server.bodies['PATCH /v1/verifications/doc-1/review'], {
      'decision': 'FAILED',
      'notes': 'Cut off',
      'employee_id': 'emp-1',
    });
    expect(find.text('New copy asked for'), findsOneWidget);
    expect(find.text('Zodwa Ngcobo'), findsNothing);
    await toastGoes(tester);
  });

  testWidgets('already decided or still being read shows the server\'s words', (
    tester,
  ) async {
    const words = 'This document was already decided or is still being read';
    server.fails['/v1/verifications/doc-1/review'] = (409, words);
    await openFirst(tester);
    await tap(tester, key('hr-accept'));
    await tap(tester, key('hr-accept-sure'));
    expect(find.text(words), findsOneWidget);
    // The card stays until the server says it is decided.
    expect(find.text('Document accepted'), findsNothing);
  });

  group('a PDF inside the app (NH-566)', () {
    testWidgets('its pages are drawn in memory and HR can decide', (
      tester,
    ) async {
      final pdf = server.pdf = FakePdfPreview(pages: 2);
      server.contentType = 'application/pdf';
      server.storageBody = Uint8List.fromList([0x25, 0x50, 0x44, 0x46, 1, 2]);
      await openPdf(tester);
      expect(pdf.openedWith, hasLength(1));
      expect(pdf.pagesAsked, [0, 1]);
      expect(key('hr-pdf-page-0'), findsOneWidget);
      expect(key('hr-pdf-page-1'), findsOneWidget);
      expect(
        find.text('This file is a PDF. Open it on the web to see it.'),
        findsNothing,
      );
      expect(key('hr-accept'), findsOneWidget);
      expect(key('hr-ask-new'), findsOneWidget);
      // Only a picture: nothing to save, share or open elsewhere.
      expect(find.byType(SelectableText), findsNothing);
      expect(find.textContaining('Download'), findsNothing);
      expect(find.textContaining('Share'), findsNothing);
      expect(find.textContaining('Save'), findsNothing);
      // The file came once, from storage, with no sign-in token.
      expect(server.calls.where((c) => c == 'GET storage'), hasLength(1));
      expect(lock.confirmed, 0);
    });

    testWidgets('the document is let go when the panel closes', (tester) async {
      final pdf = server.pdf = FakePdfPreview();
      server.contentType = 'application/pdf';
      await openPdf(tester);
      expect(pdf.closed, 0);
      await tester.tapAt(const Offset(10, 10));
      await tester.pumpAndSettle();
      expect(key('hr-pdf-pages'), findsNothing);
      expect(pdf.closed, 1);
    });

    testWidgets('a PDF that will not open says so and cannot be decided', (
      tester,
    ) async {
      final pdf = server.pdf = FakePdfPreview(opens: false);
      server.contentType = 'application/pdf';
      await openPdf(tester);
      expect(find.text('This PDF could not be shown.'), findsOneWidget);
      expect(key('hr-accept'), findsNothing);
      expect(key('hr-ask-new'), findsNothing);
      expect(pdf.openedWith, hasLength(1));
    });

    testWidgets('one page that will not draw: no decision on the others', (
      tester,
    ) async {
      server.pdf = FakePdfPreview(pages: 3, failPage: 1);
      server.contentType = 'application/pdf';
      await openPdf(tester);
      expect(find.text('This PDF could not be shown.'), findsOneWidget);
      expect(key('hr-accept'), findsNothing);
      expect(server.calls.where((c) => c.startsWith('PATCH')), isEmpty);
    });

    testWidgets('the decision buttons wait until the last page is drawn', (
      tester,
    ) async {
      final gate = Completer<void>();
      server.pdf = FakePdfPreview(pages: 2, gate: gate);
      server.contentType = 'application/pdf';
      await start(tester);
      await tester.tap(find.text('Check').first);
      await tester.pump(const Duration(milliseconds: 100));
      for (var i = 0; i < 4; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 200)),
        );
        await tester.pump(const Duration(milliseconds: 100));
      }
      // The pages are still being drawn.
      expect(key('hr-accept'), findsNothing);
      expect(key('hr-pdf-pages'), findsOneWidget);
      gate.complete();
      await pagesDrawn(tester);
      expect(key('hr-accept'), findsOneWidget);
    });

    testWidgets('page bytes that are not a picture: broken, no decision', (
      tester,
    ) async {
      server.pdf = FakePdfPreview(pages: 1, garbage: true);
      server.contentType = 'application/pdf';
      await openPdf(tester);
      expect(find.text('This PDF could not be shown.'), findsOneWidget);
      expect(key('hr-accept'), findsNothing);
      expect(key('hr-ask-new'), findsNothing);
    });
  });

  testWidgets('a PDF is not drawn, says so, and cannot be decided here', (
    tester,
  ) async {
    server.contentType = 'application/pdf';
    await openFirst(tester);
    expect(key('hr-pdf'), findsOneWidget);
    expect(key('hr-id-photo'), findsNothing);
    expect(key('hr-accept'), findsNothing);
    expect(key('hr-ask-new'), findsNothing);
  });

  testWidgets('a picture that will not draw says so and cannot be decided', (
    tester,
  ) async {
    server.storageBody = Uint8List.fromList([1, 2, 3, 4]);
    await openFirst(tester);
    expect(find.text('This picture could not be shown.'), findsOneWidget);
    expect(
      find.text('This file is a PDF. Open it on the web to see it.'),
      findsNothing,
    );
    expect(key('hr-accept'), findsNothing);
    expect(key('hr-ask-new'), findsNothing);
    expect(server.calls.where((c) => c.startsWith('PATCH')), isEmpty);
  });

  testWidgets('no decision buttons before the picture is drawn', (
    tester,
  ) async {
    await start(tester);
    await tester.tap(find.text('Check').first);
    // The file is in, the picture is not drawn yet.
    await tester.pump();
    await tester.pump();
    expect(key('hr-accept'), findsNothing);
    await drawn(tester);
    expect(key('hr-accept'), findsOneWidget);
  });

  testWidgets('the picture leaves memory when the panel closes', (
    tester,
  ) async {
    await openFirst(tester);
    expect(imageCache.currentSizeBytes, greaterThan(0));
    await tester.tapAt(const Offset(10, 10));
    await tester.pumpAndSettle();
    expect(key('hr-id-photo'), findsNothing);
    expect(imageCache.currentSizeBytes, 0);
  });

  testWidgets('the picture leaves memory on sign-out', (tester) async {
    await openFirst(tester);
    expect(imageCache.currentSizeBytes, greaterThan(0));
    await auth.signOut();
    await tester.pumpAndSettle();
    expect(imageCache.currentSizeBytes, 0);
  });

  testWidgets('could not compare is neutral, a real difference is a cross', (
    tester,
  ) async {
    server.comparisons = [
      {'field': 'SURNAME', 'result': 'AGREES'},
      {'field': 'ID_NUMBER', 'result': 'NOT_ON_RECORD'},
      {'field': 'ACCOUNT_HOLDER', 'result': 'NOT_READ'},
    ];
    await openFirst(tester);
    await tester.pumpAndSettle(const Duration(seconds: 3));
    expect(find.byIcon(AppIcons.check), findsOneWidget);
    expect(find.byIcon(AppIcons.info), findsNWidgets(2));
    expect(find.byIcon(AppIcons.close), findsNothing);
  });

  testWidgets('coming back to the app shows what arrived meanwhile', (
    tester,
  ) async {
    await start(tester);
    expect(find.text('2 things need you'), findsOneWidget);
    server.waiting.add({
      'document_id': 'doc-3',
      'employee_id': 'emp-3',
      'employee_name': 'Lerato Nkosi',
      'document_type': 'NATIONAL_ID',
      'check': 'MATCHES',
    });
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpAndSettle();
    expect(find.text('3 things need you'), findsOneWidget);
  });

  testWidgets('a decision pressed again keeps its request number', (
    tester,
  ) async {
    await openFirst(tester);
    await tap(tester, key('hr-accept'));
    server.fails['/v1/verifications/doc-1/review'] = (500, 'x');
    await tap(tester, key('hr-accept-sure'));
    server.fails.clear();
    await tap(tester, key('hr-accept-sure'));
    expect(server.keys.length, 2);
    expect(server.keys[0], server.keys[1]);
    await toastGoes(tester);
  });

  testWidgets('the panel is covered while the app is not in use', (
    tester,
  ) async {
    await openFirst(tester);
    expect(key('privacy-cover'), findsNothing);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    await tester.pump();
    expect(key('privacy-cover'), findsWidgets);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpAndSettle();
    expect(key('privacy-cover'), findsNothing);
  });

  testWidgets('HR Home is covered while the app is not in use', (tester) async {
    await start(tester);
    expect(find.text('Check'), findsWidgets);
    expect(key('privacy-cover'), findsNothing);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    await tester.pump();
    expect(key('privacy-cover'), findsWidgets);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpAndSettle();
    expect(key('privacy-cover'), findsNothing);
  });

  testWidgets('signing out with the panel open closes it', (tester) async {
    await openFirst(tester);
    await auth.signOut();
    await tester.pumpAndSettle();
    expect(key('hr-id-photo'), findsNothing);
    expect(key('sign-in'), findsOneWidget);
  });

  testWidgets('an employee gets no HR screens and no HR calls', (tester) async {
    await start(tester, groups: const ['employee']);
    expect(find.textContaining('need you'), findsNothing);
    expect(find.text('Check'), findsNothing);
    expect(server.calls, isEmpty);
  });

  testWidgets('a build without the second address says so', (tester) async {
    await start(tester, noAddress: true);
    expect(find.text('This build cannot open documents yet.'), findsOneWidget);
  });

  testWidgets('no answer: a message and Try again', (tester) async {
    server.fails['/v1/verifications'] = (500, 'x');
    await start(tester);
    expect(
      find.text(
        "We can't connect right now. Check your connection and try again.",
      ),
      findsOneWidget,
    );
    server.fails.clear();
    await tap(tester, key('hr-try-again'));
    expect(find.text('2 things need you'), findsOneWidget);
  });

  group('HrDocumentsApi', () {
    test('asking for a new one without a reason never leaves the phone', () {
      final doc = WaitingDocument.fromJson(server.waiting.first);
      expect(
        () => server.api.decide(doc, accept: false, reason: '  '),
        throwsArgumentError,
      );
      expect(server.calls, isEmpty);
    });

    test('a refused 403 is not shown as the server wrote it', () async {
      server.fails['/v1/verifications'] = (403, 'Forbidden');
      await expectLater(
        server.api.waiting(),
        throwsA(
          isA<Refused>().having(
            (e) => e.words,
            'words',
            "You can't open this.",
          ),
        ),
      );
    });

    test('a paused company is said so', () async {
      server.fails['/v1/verifications/doc-1/review'] = (403, 'Company paused');
      final doc = WaitingDocument.fromJson(server.waiting.first);
      await expectLater(
        server.api.decide(doc, accept: true),
        throwsA(isA<Paused>()),
      );
    });
  });

  test('the document address is its own', () {
    const config = AppConfig(
      apiBaseUrl: 'https://api.test',
      cognitoRegion: 'r',
      cognitoUserPoolId: 'p',
      cognitoClientId: 'c',
      documentApiBaseUrl: 'https://documents.test',
    );
    expect(config.forDocuments.apiBaseUrl, 'https://documents.test');
    expect(config.missing, isEmpty);
  });
}
