import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:people_mobile/api/api_client.dart';
import 'package:people_mobile/onboarding/onboarding_api.dart';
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

  testWidgets('every row of the panel opens its own document', (tester) async {
    server.consented = true;
    server.otherDocs.addAll([
      {
        'type': 'MATRIC_CERTIFICATE',
        'required': false,
        'state': 'NOT_UPLOADED',
        'files': <Object>[],
      },
      {
        'type': 'TERTIARY_QUALIFICATION',
        'required': false,
        'state': 'NOT_UPLOADED',
        'files': <Object>[],
      },
    ]);
    await start(tester);
    for (final (type, title) in [
      ('BANK_CONFIRMATION', 'Bank letter'),
      ('MATRIC_CERTIFICATE', 'Matric certificate'),
      ('TERTIARY_QUALIFICATION', 'Other qualifications'),
      ('NATIONAL_ID', 'ID card'),
    ]) {
      await openPanel(tester);
      await tap(tester, find.byKey(Key('doc-$type')));
      expect(find.text(title), findsOneWidget, reason: type);
      expect(find.text('This is coming soon.'), findsNothing);
      await tap(tester, find.bySemanticsLabel('Close'));
    }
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

  void back(WidgetTester tester) {
    for (final state in [
      AppLifecycleState.inactive,
      AppLifecycleState.hidden,
      AppLifecycleState.paused,
      AppLifecycleState.hidden,
      AppLifecycleState.inactive,
      AppLifecycleState.resumed,
    ]) {
      tester.binding.handleAppLifecycleStateChanged(state);
    }
  }

  testWidgets('back in the app with no signal keeps Home as it was', (
    tester,
  ) async {
    await start(tester);
    server.offline = true;
    back(tester);
    await tester.pumpAndSettle();
    expect(find.text('0 of 2 required'), findsOneWidget);
    expect(find.text('Documents'), findsOneWidget);
    expect(
      find.text(
        "We can't connect right now. Check your connection and try again.",
      ),
      findsNothing,
    );
  });

  testWidgets('a first load with no signal keeps the four tiles', (
    tester,
  ) async {
    server.offline = true;
    await start(tester);
    expect(find.text('Try again'), findsOneWidget);
    for (final tile in ['Documents', 'Bank', 'Ask HR', 'My info']) {
      expect(find.text(tile), findsOneWidget);
    }
    await openPanel(tester);
    expect(find.byKey(const Key('doc-NATIONAL_ID')), findsNothing);
    expect(find.text('Try again'), findsWidgets);
  });

  testWidgets('a paused company keeps the tiles and sends nothing', (
    tester,
  ) async {
    server.fails['/v1/me/consent'] = (403, 'Company paused');
    await start(tester);
    await tap(tester, find.text('Take photo'));
    await tap(tester, find.byKey(const Key('agree')));
    await tap(tester, find.byKey(const Key('accept')));
    expect(find.text('Changes are switched off for now.'), findsOneWidget);
    expect(find.byKey(const Key('tile-documents')), findsOneWidget);
    await openPanel(tester);
    await tester.tap(
      find.byKey(const Key('doc-NATIONAL_ID')),
      warnIfMissed: false,
    );
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('accept')), findsNothing);
    expect(find.text('This is coming soon.'), findsNothing);
  });

  testWidgets('a hanging bank change answer does not hold Home back', (
    tester,
  ) async {
    final hang = Completer<http.Response>();
    final real = server.api.client;
    final api = OnboardingApi(
      client: ApiClient(
        config: const AppConfig(
          apiBaseUrl: 'https://api.test',
          cognitoRegion: 'r',
          cognitoUserPoolId: 'p',
          cognitoClientId: 'c',
        ),
        tokenProvider: () async => 't',
        httpClient: MockClient((r) async {
          if (r.url.path == '/v1/me/requests') return hang.future;
          final answer = await real.getJson(r.url.path);
          return http.Response.bytes(utf8.encode(jsonEncode(answer)), 200);
        }),
      ),
      storage: MockClient((r) async => http.Response('', 200)),
    );
    tester.view.physicalSize = const Size(1170, 2532);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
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
        onboardingApi: api,
        camera: FakePhotos(),
        viewfinder: FakeShots(),
        files: FakeChooser(),
      ),
    );
    await tester.pump(const Duration(seconds: 2));
    await auth.signIn('a@b.c', 'pw');
    for (var i = 0; i < 50; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    // Five seconds in, with the bank change still unanswered: Home is there.
    expect(find.text('0 of 2 required'), findsOneWidget);
    expect(find.text('Bank change'), findsNothing);
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(minutes: 3));
  });

  testWidgets('an open panel follows a refresh', (tester) async {
    await start(tester);
    await openPanel(tester);
    server.catchUp('WITH_HR');
    back(tester);
    await tester.pumpAndSettle();
    expect(
      find.descendant(
        of: find.byKey(const Key('doc-NATIONAL_ID')),
        matching: find.text('With HR'),
      ),
      findsOneWidget,
    );
    // Already with HR: a tap sends nothing.
    await tester.tap(
      find.byKey(const Key('doc-NATIONAL_ID')),
      warnIfMissed: false,
    );
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('accept')), findsNothing);
  });

  testWidgets('a reason that mentions an address is shown whole', (
    tester,
  ) async {
    server.otherDocs.add(
      doc(
        'MATRIC_CERTIFICATE',
        'SENT_BACK',
        files: [
          {
            'state': 'SENT_BACK',
            'reason': 'Too dark. Questions: hr@sunbird.example',
            'returnedBy': 'Pieter',
          },
        ],
      ),
    );
    await start(tester);
    await openPanel(tester);
    expect(
      find.textContaining('Too dark. Questions: hr@sunbird.example'),
      findsOneWidget,
    );
    expect(find.textContaining('From Pieter'), findsOneWidget);
  });

  testWidgets('Accepted is green, in the design rules\' ok colour', (
    tester,
  ) async {
    server.otherDocs.add(doc('MATRIC_CERTIFICATE', 'ACCEPTED'));
    await start(tester);
    await openPanel(tester);
    final words = tester.widget<Text>(
      find.descendant(
        of: find.byKey(const Key('doc-MATRIC_CERTIFICATE')),
        matching: find.text('Accepted'),
      ),
    );
    expect(words.style?.color, const Color(0xFF0F7B3F));
  });
}
