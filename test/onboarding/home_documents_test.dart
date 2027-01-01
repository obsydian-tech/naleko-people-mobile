import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:people_mobile/auth/auth_controller.dart';
import 'package:people_mobile/auth/session_store.dart';
import 'package:people_mobile/config/app_config.dart';
import 'package:people_mobile/device/lock.dart';
import 'package:people_mobile/main.dart';

import '../auth/fakes.dart';
import 'fake_server.dart';

/// NH-525: the new starter's Home (ring, tiles, bank change row) and the
/// Documents panel, as the approved prototype draws them.
void main() {
  late FakeServer server;

  setUp(() => server = FakeServer());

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
        camera: FakePhotos(),
        viewfinder: FakeShots(),
        files: FakeChooser(),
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

  Future<void> openPanel(WidgetTester tester) =>
      tap(tester, find.byKey(const Key('tile-documents')));

  Map<String, dynamic> doc(
    String type,
    String state, {
    bool required = false,
    List<Map<String, dynamic>> files = const [],
  }) => {'type': type, 'required': required, 'state': state, 'files': files};

  testWidgets('Home shows the ring, the four tiles and no bank change row', (
    tester,
  ) async {
    await start(tester);
    expect(find.text('0 of 2 required'), findsOneWidget);
    expect(find.text('Before your first day'), findsOneWidget);
    for (final tile in ['Documents', 'Bank', 'Ask HR', 'My info']) {
      expect(find.text(tile), findsOneWidget);
    }
    expect(find.text('Bank change'), findsNothing);
  });

  testWidgets('the ring counts sent and accepted required documents', (
    tester,
  ) async {
    server.catchUp('WITH_HR');
    server.bankOwed = false;
    await start(tester);
    expect(find.text('2 of 2 required'), findsOneWidget);
  });

  testWidgets('a bank change with HR shows its row', (tester) async {
    server.bankChangeWaiting = true;
    await start(tester);
    expect(find.text('Bank change'), findsOneWidget);
    expect(find.text('With HR'), findsOneWidget);
  });

  testWidgets('a person with no requests route still gets Home', (
    tester,
  ) async {
    server.fails['/v1/me/requests'] = (404, 'Not found');
    await start(tester);
    expect(find.text('0 of 2 required'), findsOneWidget);
    expect(find.text('Bank change'), findsNothing);
  });

  testWidgets('the panel gives each of the four documents its real state', (
    tester,
  ) async {
    server.catchUp('WITH_HR');
    server.bankOwed = false;
    server.otherDocs
      ..add(doc('MATRIC_CERTIFICATE', 'ACCEPTED'))
      ..add(doc('TERTIARY_QUALIFICATION', 'NOT_UPLOADED'));
    await start(tester);
    await openPanel(tester);
    expect(find.text('ID'), findsOneWidget);
    expect(find.text('Bank letter'), findsOneWidget);
    expect(find.text('Matric certificate'), findsOneWidget);
    expect(find.text('Other qualifications'), findsOneWidget);
    Finder chip(String type, String words) => find.descendant(
      of: find.byKey(Key('doc-$type')),
      matching: find.text(words),
    );
    expect(chip('NATIONAL_ID', 'With HR'), findsOneWidget);
    expect(chip('BANK_CONFIRMATION', 'Accepted'), findsOneWidget);
    expect(chip('MATRIC_CERTIFICATE', 'Accepted'), findsOneWidget);
    expect(chip('TERTIARY_QUALIFICATION', 'Add'), findsOneWidget);
  });

  testWidgets('the ring opens the same panel', (tester) async {
    await start(tester);
    await tap(tester, find.byKey(const Key('required-ring')));
    expect(find.byKey(const Key('doc-NATIONAL_ID')), findsOneWidget);
  });

  testWidgets('a sent-back document shows HR\'s reason and name', (
    tester,
  ) async {
    server.otherDocs.add(
      doc(
        'MATRIC_CERTIFICATE',
        'SENT_BACK',
        files: [
          {
            'state': 'SENT_BACK',
            'reason': 'The page is cut off.',
            'returnedBy': 'Pieter van Wyk',
          },
        ],
      ),
    );
    await start(tester);
    await openPanel(tester);
    expect(find.textContaining('The page is cut off.'), findsOneWidget);
    expect(find.textContaining('From Pieter van Wyk'), findsOneWidget);
    expect(find.text('Sent back'), findsOneWidget);
  });

  testWidgets('an email address is never shown as the name', (tester) async {
    server.otherDocs.add(
      doc(
        'MATRIC_CERTIFICATE',
        'SENT_BACK',
        files: [
          {
            'state': 'SENT_BACK',
            'reason': 'Too dark.',
            'returnedBy': 'pieter@sunbird.example',
          },
        ],
      ),
    );
    await start(tester);
    await openPanel(tester);
    expect(find.textContaining('Too dark.'), findsOneWidget);
    expect(find.textContaining('@'), findsNothing);
    expect(find.textContaining('From'), findsNothing);
  });

  testWidgets('Batsi and the ID checks are never shown', (tester) async {
    server.otherDocs.add({
      ...doc('MATRIC_CERTIFICATE', 'WITH_HR'),
      'check': {
        'name': 'Batsi',
        'ticks': ['Surname matches the record'],
      },
      'batsi': 'Batsi read this',
    });
    await start(tester);
    await openPanel(tester);
    expect(find.textContaining('Batsi'), findsNothing);
    expect(find.textContaining('matches the record'), findsNothing);
  });

  testWidgets('a document with no sending on the phone says so', (
    tester,
  ) async {
    await start(tester);
    await openPanel(tester);
    await tap(tester, find.byKey(const Key('doc-BANK_CONFIRMATION')));
    expect(find.text('This is coming soon.'), findsOneWidget);
  });

  testWidgets('the ID row, when it is owed, goes to the privacy notice', (
    tester,
  ) async {
    await start(tester);
    await openPanel(tester);
    await tap(tester, find.byKey(const Key('doc-NATIONAL_ID')));
    expect(find.byKey(const Key('accept')), findsOneWidget);
  });

  testWidgets('pulling down shows what HR decided since', (tester) async {
    await start(tester);
    expect(find.text('0 of 2 required'), findsOneWidget);
    server.catchUp('WITH_HR');
    server.bankOwed = false;
    await tester.fling(
      find.byType(Scrollable).first,
      const Offset(0, 400),
      1000,
    );
    await tester.pumpAndSettle();
    expect(find.text('2 of 2 required'), findsOneWidget);
  });

  testWidgets('coming back to the app shows what HR decided since', (
    tester,
  ) async {
    await start(tester);
    server.catchUp('WITH_HR');
    server.bankOwed = false;
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpAndSettle();
    expect(find.text('2 of 2 required'), findsOneWidget);
  });
}
