import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:people_mobile/auth/auth_controller.dart';
import 'package:people_mobile/auth/session_store.dart';
import 'package:people_mobile/config/app_config.dart';
import 'package:people_mobile/device/lock.dart';
import 'package:people_mobile/main.dart';
import 'package:phone_parts/phone_parts.dart';

import '../auth/fakes.dart';
import '../onboarding/fake_server.dart';
import 'fake_me_server.dart';

const _config = AppConfig(
  apiBaseUrl: 'https://api.test',
  cognitoRegion: 'r',
  cognitoUserPoolId: 'p',
  cognitoClientId: 'c',
);

const _stayHidden =
    'The number stays hidden until your face or fingerprint is checked.';
const _offline =
    "We can't connect right now. Check your connection and try again.";

void main() {
  late FakeMeServer server;
  late FakeLock lock;
  late AuthController auth;
  late FakeGateway gateway;
  late DateTime now;
  late List<String> prints;

  setUp(() {
    server = FakeMeServer();
    lock = FakeLock();
    now = DateTime(2027, 1, 1, 10);
    prints = [];
  });

  Future<void> openMe(WidgetTester tester) async {
    await tester.tap(find.text('Me').last);
    await tester.pumpAndSettle();
  }

  Future<void> start(
    WidgetTester tester, {
    bool paused = false,
    bool noLock = false,
    List<String> groups = const ['employee'],
    bool meTab = true,
    FakeServer? onboarding,
  }) async {
    tester.view.physicalSize = const Size(1170, 2532);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    tester.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
    final old = debugPrint;
    debugPrint = (message, {wrapWidth}) => prints.add(message ?? '');
    addTearDown(() => debugPrint = old);
    gateway = FakeGateway(
      fakeIdToken(
        groups: groups,
        firstName: 'Zodwa',
        lastName: 'Ngcobo',
        paused: paused,
        expires: DateTime(2027, 1, 1, 10).add(const Duration(days: 30)),
      ),
    );
    auth = AuthController(
      gateway: gateway,
      store: MemorySessionStore(),
      lock: noLock ? const NoLock() : lock,
      clock: () => now,
    );
    await tester.pumpWidget(
      NalekoPeopleApp(
        config: _config,
        auth: auth,
        onboardingApi:
            (onboarding ??
                    (FakeServer()
                      ..consented = true
                      ..idState = 'ACCEPTED'))
                .api,
        detailsApi: server.api,
        camera: FakePhotos(),
      ),
    );
    await tester.pumpAndSettle();
    await auth.signIn('zodwa@example.com', 'pw');
    await tester.pumpAndSettle();
    if (meTab) await openMe(tester);
  }

  Finder key(String k) => find.byKey(Key(k));

  Future<void> tap(WidgetTester tester, Finder f) async {
    await tester.ensureVisible(f);
    await tester.tap(f);
    await tester.pumpAndSettle();
  }

  Future<void> closePanel(WidgetTester tester) async {
    await tester.tapAt(const Offset(10, 10));
    await tester.pumpAndSettle();
  }

  Future<void> leave(WidgetTester tester) async {
    final b = tester.binding;
    b.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    b.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    b.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    await tester.pump(const Duration(seconds: 1));
  }

  Future<void> comeBack(WidgetTester tester) async {
    final b = tester.binding;
    b.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    b.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    b.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpAndSettle();
  }

  Future<void> toastGoes(WidgetTester tester) async {
    await tester.pump(const Duration(seconds: 4));
    await tester.pumpAndSettle();
  }

  String semantics(WidgetTester tester) => tester
      .binding
      .renderViews
      .first
      .owner!
      .semanticsOwner!
      .rootSemanticsNode!
      .toStringDeep();

  const marks = [bankNumber, idNumber, taxNumber];
  void noFullNumber(WidgetTester tester) {
    for (final m in marks) {
      expect(find.textContaining(m), findsNothing);
    }
  }

  group('AC-1 Me from the server\'s answer', () {
    testWidgets('name, job title and the five rows', (tester) async {
      await start(tester);
      expect(find.text('Zodwa Ngcobo'), findsOneWidget);
      expect(find.text('Dispatch Lead'), findsOneWidget);
      expect(find.text('•••• 2233'), findsOneWidget);
      expect(find.text('••••• 0084'), findsOneWidget);
      expect(find.text('082 555 0147'), findsOneWidget);
      expect(find.text('Sizwe, brother'), findsOneWidget);
      expect(find.text('Bank'), findsWidgets);
      expect(find.text('ID and tax'), findsOneWidget);
      expect(find.text('Documents'), findsOneWidget);
      expect(find.text('Phone and address'), findsOneWidget);
      expect(find.text('Emergency contact'), findsOneWidget);
      noFullNumber(tester);
    });

    testWidgets('preferred name wins; no job title leaves the line out', (
      tester,
    ) async {
      server.me = {...server.me, 'preferred_name': 'Zo', 'job_title': null};
      await start(tester);
      expect(find.text('Zo Ngcobo'), findsOneWidget);
      expect(find.text('Dispatch Lead'), findsNothing);
    });

    testWidgets('each missing value and no contact', (tester) async {
      server.me = {...server.me, 'phone': null};
      server.contacts = [];
      server.hidden = {
        'bank_account': {'held': false, 'last4': null},
        'id_number': {'held': false, 'last4': null},
        'tax_number': {'held': false, 'last4': null},
      };
      await start(tester);
      expect(find.text('Not on the record yet'), findsNWidgets(3));
      expect(find.text('No emergency contacts yet'), findsOneWidget);
    });

    testWidgets('a contact with no relationship, then none with no phone', (
      tester,
    ) async {
      server.contacts = [
        {
          'name': 'Sizwe Mokoena',
          'relationship': null,
          'phone': '083 555 0192',
        },
        {'name': 'Naledi Dube', 'relationship': 'Aunt', 'phone': null},
      ];
      await start(tester);
      expect(find.text('Sizwe'), findsOneWidget);
      await tap(tester, key('row-emergency'));
      expect(find.text('083 555 0192'), findsOneWidget);
      expect(find.text('Aunt'), findsOneWidget);
      expect(find.textContaining('·'), findsNothing);
      expect(find.text('Naledi Dube'), findsOneWidget);
    });

    testWidgets('a load that fails says so and tries again', (tester) async {
      server.fails['GET /v1/me/details'] = (500, '{"error":"x"}');
      await start(tester);
      expect(find.text('Your details could not be loaded.'), findsOneWidget);
      server.fails.clear();
      await tap(tester, find.text('Try again'));
      expect(find.text('Dispatch Lead'), findsOneWidget);
    });

    testWidgets('no record: the server\'s words', (tester) async {
      server.fails['GET /v1/me/details'] = (
        404,
        '{"error":"We can\'t find your record. Ask your HR team."}',
      );
      await start(tester);
      expect(
        find.text("We can't find your record. Ask your HR team."),
        findsOneWidget,
      );
    });
  });

  group('AC-2 to AC-4 showing a number', () {
    testWidgets('nothing is called until a number is tapped and checked', (
      tester,
    ) async {
      await start(tester);
      await tap(tester, key('row-bank'));
      expect(server.reveals, isEmpty);
      expect(lock.asked, 0);
      noFullNumber(tester);
      final handle = tester.ensureSemantics();
      for (final m in marks) {
        expect(semantics(tester), isNot(contains(m)));
      }
      handle.dispose();
    });

    testWidgets('AC-3 bank: one check, one call, the number as sent', (
      tester,
    ) async {
      await start(tester);
      await tap(tester, key('row-bank'));
      await tap(tester, key('secret-bank_account'));
      expect(lock.asked, 1);
      expect(lock.lastReason, 'Show your number');
      expect(lock.lastCarryOn, isFalse);
      expect(server.reveals, ['bank_account']);
      expect(find.text(bankNumber), findsOneWidget);
      expect(find.text('Nedbank'), findsOneWidget);
      expect(find.text('198765'), findsOneWidget);
      expect(find.text('Cheque'), findsOneWidget);
      expect(find.text('Showing this is recorded'), findsOneWidget);
    });

    testWidgets('AC-3 bank: blank parts are left out', (tester) async {
      server.revealAnswers['bank_account'] = {
        'field': 'bank_account',
        'bank': 'Nedbank',
        'branch': '  ',
        'type': null,
        'account_number': bankNumber,
      };
      await start(tester);
      await tap(tester, key('row-bank'));
      await tap(tester, key('secret-bank_account'));
      expect(find.text(bankNumber), findsOneWidget);
      expect(find.text('Nedbank'), findsOneWidget);
      expect(find.text('Cheque'), findsNothing);
    });

    testWidgets('AC-3 ID: one check shows one number, not the other', (
      tester,
    ) async {
      await start(tester);
      await tap(tester, key('row-id'));
      await tap(tester, key('secret-id_number'));
      expect(lock.asked, 1);
      expect(server.reveals, ['id_number']);
      expect(find.text(idNumber), findsOneWidget);
      expect(find.text(taxNumber), findsNothing);
      // AC-4: the other number asks again.
      await tap(tester, key('secret-tax_number'));
      expect(lock.asked, 2);
      expect(server.reveals, ['id_number', 'tax_number']);
      expect(find.text(taxNumber), findsOneWidget);
    });

    testWidgets('AC-4 asked again after hiding, and after closing', (
      tester,
    ) async {
      await start(tester);
      await tap(tester, key('row-id'));
      await tap(tester, key('secret-id_number'));
      // Tapping again hides it, with no check and no call.
      await tap(tester, key('secret-id_number'));
      expect(find.text(idNumber), findsNothing);
      expect(lock.asked, 1);
      await tap(tester, key('secret-id_number'));
      expect(lock.asked, 2);
      expect(find.text(idNumber), findsOneWidget);
      await closePanel(tester);
      await tap(tester, key('row-id'));
      expect(find.text(idNumber), findsNothing);
      await tap(tester, key('secret-id_number'));
      expect(lock.asked, 3);
      expect(server.reveals.length, 3);
    });
  });

  group('AC-5 no check, no number', () {
    testWidgets('a failed or cancelled check: no call, the words', (
      tester,
    ) async {
      lock.opens = false;
      await start(tester);
      await tap(tester, key('row-bank'));
      await tap(tester, key('secret-bank_account'));
      expect(server.reveals, isEmpty);
      expect(find.text(bankNumber), findsNothing);
      expect(find.text(_stayHidden), findsOneWidget);
      // A new tap works.
      lock.opens = true;
      await tap(tester, key('secret-bank_account'));
      expect(find.text(bankNumber), findsOneWidget);
      expect(find.text(_stayHidden), findsNothing);
    });

    testWidgets('a build with no lock never shows a number', (tester) async {
      await start(tester, noLock: true);
      await tap(tester, key('row-id'));
      await tap(tester, key('secret-id_number'));
      expect(server.reveals, isEmpty);
      expect(find.text(idNumber), findsNothing);
      expect(find.text(_stayHidden), findsOneWidget);
    });
  });

  group('AC-6 a shown number hides', () {
    Future<void> shown(WidgetTester tester) async {
      await start(tester);
      await tap(tester, key('row-id'));
      await tap(tester, key('secret-id_number'));
      expect(find.text(idNumber), findsOneWidget);
    }

    testWidgets('after 2 minutes', (tester) async {
      await shown(tester);
      await tester.pump(const Duration(seconds: 119));
      expect(find.text(idNumber), findsOneWidget);
      await tester.pump(const Duration(seconds: 2));
      expect(find.text(idNumber), findsNothing);
    });

    testWidgets('when the app is out of sight for a second', (tester) async {
      await shown(tester);
      await leave(tester);
      await comeBack(tester);
      expect(find.text(idNumber), findsNothing);
      // Coming back never shows it again.
      expect(server.reveals.length, 1);
    });

    testWidgets('the face prompt itself (inactive) does not hide it', (
      tester,
    ) async {
      await shown(tester);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      await tester.pump();
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();
      expect(find.text(idNumber), findsOneWidget);
    });

    testWidgets('on sign-out nothing of it stays', (tester) async {
      await shown(tester);
      await auth.signOut();
      await tester.pumpAndSettle();
      expect(find.text(idNumber), findsNothing);
      expect(find.text('ID and tax'), findsNothing);
    });
  });

  group('AC-7 late answers are dropped', () {
    testWidgets('an answer after the panel closed', (tester) async {
      await start(tester);
      await tap(tester, key('row-id'));
      server.gate = Completer();
      await tester.tap(key('secret-id_number'));
      await tester.pump();
      expect(server.reveals, ['id_number']);
      await closePanel(tester);
      server.gate!.complete();
      await tester.pumpAndSettle();
      await tap(tester, key('row-id'));
      expect(find.text(idNumber), findsNothing);
    });

    testWidgets('an answer after the app was out of sight', (tester) async {
      await start(tester);
      await tap(tester, key('row-id'));
      server.gate = Completer();
      await tester.tap(key('secret-id_number'));
      await tester.pump();
      await leave(tester);
      await comeBack(tester);
      server.gate!.complete();
      await tester.pumpAndSettle();
      expect(find.text(idNumber), findsNothing);
      // The next tap works.
      server.gate = null;
      await tap(tester, key('secret-id_number'));
      expect(find.text(idNumber), findsOneWidget);
    });

    testWidgets('an answer after sign-out, and another person signing in', (
      tester,
    ) async {
      await start(tester);
      await tap(tester, key('row-id'));
      server.gate = Completer();
      await tester.tap(key('secret-id_number'));
      await tester.pump();
      await auth.signOut();
      await tester.pumpAndSettle();
      gateway.idToken = fakeIdToken(
        email: 'other@example.com',
        firstName: 'Lerato',
        lastName: 'Dube',
        expires: DateTime(2027, 2, 1),
      );
      await auth.signIn('other@example.com', 'pw');
      server.gate!.complete();
      await tester.pumpAndSettle();
      expect(find.text(idNumber), findsNothing);
      expect(find.text('Zodwa Ngcobo'), findsNothing);
    });

    testWidgets('a check that passes after the person left: no call', (
      tester,
    ) async {
      await start(tester);
      await tap(tester, key('row-id'));
      final check = Completer<bool>();
      lock.answer = check.future;
      await tester.tap(key('secret-id_number'));
      await tester.pump();
      await leave(tester);
      await comeBack(tester);
      check.complete(true);
      await tester.pumpAndSettle();
      expect(server.reveals, isEmpty);
      expect(find.text(idNumber), findsNothing);
      lock.answer = null;
      await tap(tester, key('secret-id_number'));
      expect(find.text(idNumber), findsOneWidget);
    });

    testWidgets('the unlock screen up after 5 minutes away: no call', (
      tester,
    ) async {
      await start(tester);
      await tap(tester, key('row-id'));
      final check = Completer<bool>();
      lock.answer = check.future;
      await tester.tap(key('secret-id_number'));
      await tester.pump();
      await leave(tester);
      now = now.add(const Duration(minutes: 6));
      await comeBack(tester);
      expect(auth.relocked, isTrue);
      check.complete(true);
      await tester.pumpAndSettle();
      expect(server.reveals, isEmpty);
      expect(find.text(idNumber), findsNothing);
      // The app's own unlock still works.
      lock.answer = null;
      await auth.unlock();
      await tester.pumpAndSettle();
      expect(auth.relocked, isFalse);
    });
  });

  group('AC-8 failures keep it hidden', () {
    testWidgets('a double tap gives one check and one call', (tester) async {
      await start(tester);
      await tap(tester, key('row-id'));
      server.gate = Completer();
      await tester.tap(key('secret-id_number'));
      await tester.tap(key('secret-id_number'));
      await tester.pump();
      expect(lock.asked, 1);
      expect(server.reveals.length, 1);
      server.gate!.complete();
      await tester.pumpAndSettle();
      expect(find.text(idNumber), findsOneWidget);
    });

    Future<void> failsWith(
      WidgetTester tester,
      void Function() make,
      String words,
    ) async {
      await start(tester);
      await tap(tester, key('row-id'));
      make();
      await tap(tester, key('secret-id_number'));
      expect(find.text(idNumber), findsNothing);
      expect(find.text(words), findsOneWidget);
      server
        ..fails.clear()
        ..offline = false
        ..revealAnswers.clear();
      await tap(tester, key('secret-id_number'));
      expect(find.text(idNumber), findsOneWidget);
    }

    testWidgets('no connection', (tester) async {
      await failsWith(tester, () => server.offline = true, _offline);
    });
    testWidgets('a server fault', (tester) async {
      await failsWith(
        tester,
        () =>
            server.fails['POST /v1/me/details/reveal'] = (500, '{"error":"x"}'),
        _offline,
      );
    });
    testWidgets('not on the record', (tester) async {
      await failsWith(
        tester,
        () => server.fails['POST /v1/me/details/reveal'] = (
          404,
          '{"error":"Not on the record"}',
        ),
        'Not on the record yet',
      );
    });
    testWidgets('no record for this person: the server\'s words', (
      tester,
    ) async {
      await failsWith(
        tester,
        () => server.fails['POST /v1/me/details/reveal'] = (
          404,
          '{"error":"We can\'t find your record. Ask your HR team."}',
        ),
        "We can't find your record. Ask your HR team.",
      );
    });
    testWidgets('an answer of 200 with no number', (tester) async {
      await failsWith(
        tester,
        () => server.revealAnswers['id_number'] = {'field': 'id_number'},
        _offline,
      );
    });
    testWidgets('no answer in 30 seconds', (tester) async {
      await start(tester);
      await tap(tester, key('row-id'));
      server.gate = Completer();
      await tester.tap(key('secret-id_number'));
      await tester.pump(const Duration(seconds: 31));
      await tester.pumpAndSettle();
      expect(find.text(_offline), findsOneWidget);
      expect(find.text(idNumber), findsNothing);
      server.gate!.complete();
      await tester.pumpAndSettle();
      server.gate = null;
      await tap(tester, key('secret-id_number'));
      expect(find.text(idNumber), findsOneWidget);
    });
  });

  group('AC-9 nothing kept', () {
    testWidgets('no number in the prints, errors or words, cut-off JSON too', (
      tester,
    ) async {
      server.fails['POST /v1/me/details/reveal'] = (
        200,
        '{"field":"id_number","value":"$idNumber',
      );
      await start(tester);
      await tap(tester, key('row-id'));
      await tap(tester, key('secret-id_number'));
      expect(find.text(_offline), findsOneWidget);
      server.fails.clear();
      await tap(tester, key('secret-id_number'));
      expect(find.text(idNumber), findsOneWidget);
      // A load cut off in the middle of a marked number.
      server.fails['GET /v1/me/details'] = (200, '{"me":{"phone":"$taxNumber');
      await closePanel(tester);
      await auth.signOut();
      await tester.pumpAndSettle();
      await auth.signIn('zodwa@example.com', 'pw');
      await tester.pumpAndSettle();
      await openMe(tester);
      expect(find.text('Your details could not be loaded.'), findsOneWidget);
      expect(tester.takeException(), isNull);
      for (final line in prints) {
        for (final m in marks) {
          expect(line, isNot(contains(m)));
        }
      }
      expect(find.textContaining(taxNumber), findsNothing);
    });
  });

  group('AC-10 and AC-11 saving phone and address', () {
    Future<void> openPanel(WidgetTester tester) async {
      await start(tester);
      await tap(tester, key('row-phone'));
    }

    Future<void> type(WidgetTester tester, String k, String text) async {
      await tester.enterText(key(k), text);
      await tester.pump();
    }

    testWidgets('only the phone: version and phone', (tester) async {
      await openPanel(tester);
      await type(tester, 'field-phone', '082 000 1111');
      await tap(tester, key('save-details'));
      expect(server.patches, [
        {'version': 3, 'phone': '082 000 1111'},
      ]);
      expect(find.text('082 000 1111'), findsOneWidget);
      expect(find.text('Saved'), findsOneWidget);
      await toastGoes(tester);
      // A second save uses the new version.
      await tap(tester, key('row-phone'));
      await type(tester, 'field-address', '1 New Road');
      await tap(tester, key('save-details'));
      expect(server.patches.last, {'version': 4, 'address': '1 New Road'});
      await toastGoes(tester);
    });

    testWidgets('only the address; then both', (tester) async {
      await openPanel(tester);
      await type(tester, 'field-address', '1 New Road');
      await tap(tester, key('save-details'));
      expect(server.patches.single, {'version': 3, 'address': '1 New Road'});
      await toastGoes(tester);
      await tap(tester, key('row-phone'));
      await type(tester, 'field-phone', '071 111 2222');
      await type(tester, 'field-address', '2 Other Road');
      await tap(tester, key('save-details'));
      expect(server.patches.last, {
        'version': 4,
        'phone': '071 111 2222',
        'address': '2 Other Road',
      });
      await toastGoes(tester);
    });

    testWidgets('nothing changed, or only spaces: no call, panel closes', (
      tester,
    ) async {
      await openPanel(tester);
      await type(tester, 'field-phone', '  082 555 0147  ');
      await tap(tester, key('save-details'));
      expect(server.patches, isEmpty);
      expect(key('save-details'), findsNothing);
    });

    testWidgets('someone with no address can still save a phone', (
      tester,
    ) async {
      server.me = {...server.me, 'address': null};
      await openPanel(tester);
      await type(tester, 'field-phone', '082 000 1111');
      await tap(tester, key('save-details'));
      expect(server.patches.single, {'version': 3, 'phone': '082 000 1111'});
      await toastGoes(tester);
    });

    testWidgets('a refused field: the server\'s words, typed text stays', (
      tester,
    ) async {
      server.onPatch = (_) => server.json(400, {
        'problems': {
          'phone': 'Use numbers and spaces only, like 081 234 5678.',
        },
      });
      await openPanel(tester);
      await type(tester, 'field-phone', 'abc');
      await tap(tester, key('save-details'));
      expect(
        find.text('Use numbers and spaces only, like 081 234 5678.'),
        findsOneWidget,
      );
      expect(find.text('abc'), findsOneWidget);
    });

    testWidgets('CHANGED with a different value: latest filled in, said so', (
      tester,
    ) async {
      server.onPatch = (_) {
        server.me = {...server.me, 'phone': '099 999 9999', 'version': 7};
        return server.json(409, {
          'error': 'CHANGED',
          'latest': server.record(),
        });
      };
      await openPanel(tester);
      await type(tester, 'field-address', '1 New Road');
      await tap(tester, key('save-details'));
      expect(
        find.text('Someone else changed this. Here is the latest.'),
        findsOneWidget,
      );
      expect(find.text('099 999 9999'), findsWidgets);
      // The next save sends the newest version.
      server.onPatch = null;
      await type(tester, 'field-address', '1 New Road');
      await tap(tester, key('save-details'));
      expect(server.patches.last['version'], 7);
      await toastGoes(tester);
    });

    testWidgets('CHANGED but the record already holds what was typed', (
      tester,
    ) async {
      server.onPatch = (_) {
        server.me = {...server.me, 'phone': '082 000 1111', 'version': 4};
        return server.json(409, {
          'error': 'CHANGED',
          'latest': server.record(),
        });
      };
      await openPanel(tester);
      await type(tester, 'field-phone', '082 000 1111');
      await tap(tester, key('save-details'));
      expect(find.text('Saved'), findsOneWidget);
      await toastGoes(tester);
    });

    testWidgets('CHANGED with the record gone: not saved', (tester) async {
      server.onPatch = (_) =>
          server.json(409, {'error': 'CHANGED', 'latest': null});
      await openPanel(tester);
      await type(tester, 'field-phone', '082 000 1111');
      await tap(tester, key('save-details'));
      expect(
        find.text(
          'This could not be saved. Your changes are still here. Try again.',
        ),
        findsOneWidget,
      );
      expect(find.text('082 000 1111'), findsOneWidget);
    });

    testWidgets('a refresh behind the open panel is not sent as the version', (
      tester,
    ) async {
      await openPanel(tester);
      // HR changes the address and the app asks again behind the panel.
      server.me = {...server.me, 'address': 'HR wrote this', 'version': 4};
      await leave(tester);
      await comeBack(tester);
      await type(tester, 'field-phone', '082 000 1111');
      await tap(tester, key('save-details'));
      // The old version goes, so the person sees CHANGED, not an overwrite.
      expect(server.patches.single['version'], 3);
      expect(
        find.text('Someone else changed this. Here is the latest.'),
        findsOneWidget,
      );
      expect(find.text('HR wrote this'), findsOneWidget);
    });

    testWidgets('someone who has left: no Save, no Ask, no Change', (
      tester,
    ) async {
      server.me = {...server.me, 'status': 'LEFT'};
      await openPanel(tester);
      expect(key('save-details'), findsNothing);
      await closePanel(tester);
      await tap(tester, key('row-id'));
      expect(key('ask-for-change'), findsNothing);
      await closePanel(tester);
      await tap(tester, key('row-bank'));
      expect(key('change-account'), findsNothing);
    });

    testWidgets('RECORD_CLOSED found out on saving', (tester) async {
      server.onPatch = (_) => server.json(409, {'error': 'RECORD_CLOSED'});
      await openPanel(tester);
      await type(tester, 'field-phone', '082 000 1111');
      await tap(tester, key('save-details'));
      expect(key('save-details'), findsNothing);
    });

    testWidgets('a paused company: known at sign-in', (tester) async {
      await start(tester, paused: true);
      await tap(tester, key('row-phone'));
      expect(key('save-details'), findsNothing);
      expect(find.text('Changes are switched off for now.'), findsOneWidget);
      await closePanel(tester);
      await tap(tester, key('row-id'));
      expect(key('ask-for-change'), findsNothing);
    });

    testWidgets('a paused company found out on saving', (tester) async {
      server.onPatch = (_) => server.json(403, {'error': 'Company paused'});
      await openPanel(tester);
      await type(tester, 'field-phone', '082 000 1111');
      await tap(tester, key('save-details'));
      expect(find.text('Changes are switched off for now.'), findsOneWidget);
      expect(key('save-details'), findsNothing);
    });

    testWidgets('a server fault and no connection: not saved', (tester) async {
      server.onPatch = (_) => server.json(500, {'error': 'x'});
      await openPanel(tester);
      await type(tester, 'field-phone', '082 000 1111');
      await tap(tester, key('save-details'));
      expect(
        find.text(
          'This could not be saved. Your changes are still here. Try again.',
        ),
        findsOneWidget,
      );
      server
        ..onPatch = null
        ..offline = true;
      await tap(tester, key('save-details'));
      expect(
        find.text(
          'This could not be saved. Your changes are still here. Try again.',
        ),
        findsOneWidget,
      );
    });

    testWidgets('while saving: one call, and the panel cannot be closed', (
      tester,
    ) async {
      await openPanel(tester);
      await type(tester, 'field-phone', '082 000 1111');
      server.patchGate = Completer();
      await tester.tap(key('save-details'));
      await tester.pump();
      await tester.tap(key('save-details'), warnIfMissed: false);
      await tester.pump();
      expect(server.patches.length, 1);
      await tester.tapAt(const Offset(10, 10));
      await tester.pump();
      expect(key('save-details'), findsOneWidget);
      server.patchGate!.complete();
      await tester.pumpAndSettle();
      expect(key('save-details'), findsNothing);
      await toastGoes(tester);
    });
  });

  group('AC-12 the bank change waiting', () {
    Future<void> bank(WidgetTester tester) async {
      await start(tester);
      await tap(tester, key('row-bank'));
    }

    testWidgets('waiting: With HR, no Change account', (tester) async {
      server.requests = [
        {'request_type': 'bank_account', 'status': 'waiting'},
      ];
      await bank(tester);
      expect(find.text('With HR'), findsOneWidget);
      expect(
        find.text(
          'Your pay goes to this account until HR approves the new one.',
        ),
        findsOneWidget,
      );
      expect(key('change-account'), findsNothing);
    });

    for (final status in ['approved', 'declined', 'cancelled']) {
      testWidgets('$status does not', (tester) async {
        server.requests = [
          {'request_type': 'bank_account', 'status': status},
        ];
        await bank(tester);
        expect(find.text('With HR'), findsNothing);
        expect(key('change-account'), findsOneWidget);
      });
    }

    testWidgets('a waiting change of another kind does not', (tester) async {
      server.requests = [
        {'request_type': 'legal_name', 'status': 'waiting'},
      ];
      await bank(tester);
      expect(key('change-account'), findsOneWidget);
    });

    testWidgets('a list that cannot be read shows no With HR', (tester) async {
      server.fails['GET /v1/me/requests'] = (500, '{}');
      await bank(tester);
      expect(find.text('With HR'), findsNothing);
      expect(key('change-account'), findsOneWidget);
    });

    testWidgets('Change account says it is coming soon', (tester) async {
      await bank(tester);
      await tap(tester, key('change-account'));
      expect(find.text('This is coming soon.'), findsOneWidget);
    });
  });

  group('AC-13 the Documents line', () {
    Future<String?> line(FakeMeServer s) async =>
        (await s.api.load()).documents;

    test('ID sent back', () async {
      server.documents = [
        {'type': 'NATIONAL_ID', 'required': true, 'state': 'SENT_BACK'},
        {'type': 'BANK_CONFIRMATION', 'required': true, 'state': 'WITH_HR'},
      ];
      expect(await line(server), 'ID needs a new photo');
    });
    test('one of two in', () async {
      server.documents = [
        {'type': 'NATIONAL_ID', 'required': true, 'state': 'ACCEPTED'},
        {
          'type': 'BANK_CONFIRMATION',
          'required': true,
          'state': 'NOT_UPLOADED',
        },
        {
          'type': 'MATRIC_CERTIFICATE',
          'required': false,
          'state': 'NOT_UPLOADED',
        },
      ];
      expect(await line(server), '1 of 2 required');
    });
    test('two of two', () async {
      expect(await line(server), '2 of 2 required');
    });
    test('refused by the server: the rest of Me still loads', () async {
      server.fails['GET /v1/me/documents'] = (500, '{}');
      final page = await server.api.load();
      expect(page.documents, isNull);
      expect(page.details.displayName, 'Zodwa Ngcobo');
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

    testWidgets('the row opens the Documents panel, not "coming soon"', (
      tester,
    ) async {
      await start(tester);
      // The row carries its own second line (as the prototype's Me does).
      expect(find.text('2 of 2 required'), findsOneWidget);
      await tap(tester, key('row-documents'));
      expect(key('doc-NATIONAL_ID'), findsOneWidget);
      expect(key('doc-BANK_CONFIRMATION'), findsOneWidget);
      expect(find.text('This is coming soon.'), findsNothing);
    });

    testWidgets('an ID still owed goes to the camera from Me', (tester) async {
      final owed = FakeServer()..consented = true;
      await start(tester, onboarding: owed);
      await tap(tester, key('row-documents'));
      await tap(tester, key('doc-NATIONAL_ID'));
      expect(find.text('Fit all four corners'), findsOneWidget);
    });

    testWidgets('the panel opened from Me follows a refresh', (tester) async {
      final owed = FakeServer()..consented = true;
      await start(tester, onboarding: owed);
      await tap(tester, key('row-documents'));
      owed.catchUp('WITH_HR');
      back(tester);
      await tester.pumpAndSettle();
      expect(
        find.descendant(
          of: key('doc-NATIONAL_ID'),
          matching: find.text('With HR'),
        ),
        findsOneWidget,
      );
      await tester.tap(key('doc-NATIONAL_ID'), warnIfMissed: false);
      await tester.pumpAndSettle();
      expect(find.text('Fit all four corners'), findsNothing);
    });

    testWidgets('a paused company sends nothing from Me', (tester) async {
      final owed = FakeServer()..consented = true;
      await start(tester, onboarding: owed, paused: true);
      await tap(tester, key('row-documents'));
      await tester.tap(key('doc-NATIONAL_ID'), warnIfMissed: false);
      await tester.pumpAndSettle();
      expect(find.text('Fit all four corners'), findsNothing);
      expect(find.text('This is coming soon.'), findsNothing);
    });

    testWidgets('with no answer it says so and offers Try again', (
      tester,
    ) async {
      final down = FakeServer()..offline = true;
      await start(tester, onboarding: down);
      await tap(tester, key('row-documents'));
      expect(find.text(_offline), findsWidgets);
      expect(find.text('Try again'), findsWidgets);
      expect(key('doc-NATIONAL_ID'), findsNothing);
    });
  });

  group('AC-14 Home\'s Bank tile and HR\'s Me', () {
    testWidgets('the Bank change row opens the same Bank panel', (
      tester,
    ) async {
      final waiting = FakeServer()
        ..consented = true
        ..idState = 'ACCEPTED'
        ..bankChangeWaiting = true;
      await start(tester, meTab: false, onboarding: waiting);
      expect(find.text('Bank change'), findsOneWidget);
      await tester.tap(find.text('Bank change'));
      await tester.pumpAndSettle();
      expect(find.text('•••• 2233'), findsOneWidget);
      expect(find.text('This is coming soon.'), findsNothing);
    });

    testWidgets('the tile opens the same panel before Me was ever opened', (
      tester,
    ) async {
      await start(tester, meTab: false);
      await tester.tap(find.text('Bank'));
      await tester.pumpAndSettle();
      expect(find.text('•••• 2233'), findsOneWidget);
      await tap(tester, key('secret-bank_account'));
      expect(find.text(bankNumber), findsOneWidget);
      expect(lock.asked, 1);
    });

    testWidgets('while loading it shows a spinner and no number row', (
      tester,
    ) async {
      server.detailsGate = Completer();
      await start(tester, meTab: false);
      await tester.tap(find.text('Bank'));
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.byType(AppSpinner), findsOneWidget);
      expect(key('secret-bank_account'), findsNothing);
      expect(key('change-account'), findsNothing);
      server.detailsGate!.complete();
      await tester.pumpAndSettle();
      expect(key('secret-bank_account'), findsOneWidget);
    });

    testWidgets('after a failed load: words and Try again; no record: words', (
      tester,
    ) async {
      server.fails['GET /v1/me/details'] = (500, '{}');
      await start(tester, meTab: false);
      await tester.tap(find.text('Bank'));
      await tester.pumpAndSettle();
      expect(find.text('Your details could not be loaded.'), findsOneWidget);
      expect(key('change-account'), findsNothing);
      server.fails['GET /v1/me/details'] = (
        404,
        '{"error":"We can\'t find your record. Ask your HR team."}',
      );
      await tap(tester, find.text('Try again'));
      expect(
        find.text("We can't find your record. Ask your HR team."),
        findsOneWidget,
      );
    });

    testWidgets('HR\'s Me calls none of the five routes', (tester) async {
      await start(tester, groups: const ['hr_staff']);
      expect(server.calls, isEmpty);
      expect(key('row-bank'), findsNothing);
    });
  });

  group('AC-15 nothing of the first person stays', () {
    testWidgets('sign out, another signs in, tap Bank on Home', (tester) async {
      await start(tester);
      await auth.signOut();
      await tester.pumpAndSettle();
      server
        ..me = {...server.me, 'first_name': 'Lerato', 'last_name': 'Dube'}
        ..hidden = {
          ...server.hidden,
          'bank_account': {'held': true, 'last4': '5566'},
        }
        ..detailsGate = Completer();
      gateway.idToken = fakeIdToken(
        email: 'other@example.com',
        firstName: 'Lerato',
        lastName: 'Dube',
        expires: DateTime(2027, 2, 1),
      );
      await auth.signIn('other@example.com', 'pw');
      await tester.pumpAndSettle();
      await tester.tap(find.text('Bank'));
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.text('•••• 2233'), findsNothing);
      expect(find.byType(AppSpinner), findsOneWidget);
      server.detailsGate!.complete();
      await tester.pumpAndSettle();
      expect(find.text('•••• 5566'), findsOneWidget);
    });
  });

  group('AC-16 fits and is read out', () {
    testWidgets('each eye is a button named for the number', (tester) async {
      final handle = tester.ensureSemantics();
      await start(tester);
      await tap(tester, key('row-id'));
      expect(find.bySemanticsLabel('Show ID number'), findsOneWidget);
      expect(find.bySemanticsLabel('Show Tax number'), findsOneWidget);
      expect(semantics(tester), contains('hidden, last four digits 0 0 8 4'));
      expect(semantics(tester), isNot(contains('•')));
      await tap(tester, key('secret-id_number'));
      expect(find.bySemanticsLabel('Hide ID number'), findsOneWidget);
      handle.dispose();
    });

    for (final android in [false, true]) {
      testWidgets(
        'smallest phone, largest text, keyboard open (${android ? 'Android' : 'iPhone'})',
        (tester) async {
          await start(tester);
          debugDefaultTargetPlatformOverride = android
              ? TargetPlatform.android
              : TargetPlatform.iOS;
          addTearDown(() => debugDefaultTargetPlatformOverride = null);
          tester.view.physicalSize = const Size(320, 568);
          tester.view.devicePixelRatio = 1;
          tester.view.viewInsets = const FakeViewPadding(bottom: 260);
          tester.platformDispatcher.textScaleFactorTestValue = 2;
          addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
          // The floating tab bar covers the foot of such a small screen, so
          // the rows are opened the way a tap does.
          tester.widget<AppListItem>(key('row-phone')).onTap!();
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
          await closePanel(tester);
          tester.widget<AppListItem>(key('row-bank')).onTap!();
          await tester.pumpAndSettle();
          await tap(tester, key('secret-bank_account'));
          expect(find.text(bankNumber), findsOneWidget);
          expect(tester.takeException(), isNull);
        },
      );
    }
  });

  group('review round 1', () {
    for (final changed in [false, true]) {
      testWidgets('F-6 sign out while saving, late answer (changed $changed)', (
        tester,
      ) async {
        await start(tester);
        await tap(tester, key('row-phone'));
        await tester.enterText(key('field-phone'), '082 000 1111');
        server.patchGate = Completer();
        if (changed) {
          server.onPatch = (_) => server.json(409, {
            'error': 'CHANGED',
            'latest': {
              ...server.record(),
              'me': {...server.me, 'version': 9},
            },
          });
        }
        await tester.tap(key('save-details'));
        await tester.pump();
        await auth.signOut();
        await tester.pumpAndSettle();
        server.patchGate!.complete();
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      });
    }

    testWidgets('F-3 Home\'s Bank tile asks again when an old answer is held', (
      tester,
    ) async {
      await start(tester);
      await tester.tap(find.text('Home').last);
      await tester.pumpAndSettle();
      server.hidden = {
        ...server.hidden,
        'bank_account': {'held': true, 'last4': '9999'},
      };
      server.requests = [
        {'request_type': 'bank_account', 'status': 'waiting'},
      ];
      await tester.tap(find.text('Bank'));
      await tester.pumpAndSettle();
      expect(find.text('•••• 9999'), findsOneWidget);
      expect(find.text('With HR'), findsOneWidget);
    });

    testWidgets('F-4 paused found on saving stays known after closing', (
      tester,
    ) async {
      await start(tester);
      await tap(tester, key('row-phone'));
      server.onPatch = (_) => server.json(403, {'error': 'Company paused'});
      await tester.enterText(key('field-phone'), '082 000 1111');
      await tap(tester, key('save-details'));
      await closePanel(tester);
      await tap(tester, key('row-phone'));
      expect(key('save-details'), findsNothing);
      await closePanel(tester);
      await tap(tester, key('row-id'));
      expect(key('ask-for-change'), findsNothing);
      await closePanel(tester);
      await tap(tester, key('row-bank'));
      expect(key('change-account'), findsNothing);
    });

    testWidgets('F-4 left found on saving stays known after closing', (
      tester,
    ) async {
      await start(tester);
      await tap(tester, key('row-phone'));
      server.onPatch = (_) {
        server.me = {...server.me, 'status': 'LEFT'};
        return server.json(409, {'error': 'RECORD_CLOSED'});
      };
      await tester.enterText(key('field-phone'), '082 000 1111');
      await tap(tester, key('save-details'));
      await closePanel(tester);
      await tap(tester, key('row-id'));
      expect(key('ask-for-change'), findsNothing);
    });

    testWidgets('F-7 bank, branch and type are read out', (tester) async {
      final handle = tester.ensureSemantics();
      await start(tester);
      await tap(tester, key('row-bank'));
      await tap(tester, key('secret-bank_account'));
      final s = semantics(tester);
      handle.dispose();
      expect(s, contains('Nedbank'));
      expect(s, contains('198765'));
      expect(s, contains('Cheque'));
    });

    testWidgets('F-1 a check that lands while the panel slides shut', (
      tester,
    ) async {
      tester.platformDispatcher.clearAccessibilityFeaturesTestValue();
      await start(tester);
      tester.platformDispatcher.clearAccessibilityFeaturesTestValue();
      await tap(tester, key('row-id'));
      final check = Completer<bool>();
      lock.answer = check.future;
      await tester.tap(key('secret-id_number'));
      await tester.pump();
      await tester.tapAt(const Offset(10, 10));
      await tester.pump(const Duration(milliseconds: 50));
      check.complete(true);
      await tester.pump(const Duration(milliseconds: 20));
      await tester.pump(const Duration(milliseconds: 20));
      final seen = find.text(idNumber).evaluate().length;
      await tester.pumpAndSettle();
      expect([server.reveals.length, seen], [0, 0]);
    });

    testWidgets('AC-9 the phone\'s store holds no number either', (
      tester,
    ) async {
      await start(tester);
      await tap(tester, key('row-id'));
      await tap(tester, key('secret-id_number'));
      final saved = (auth.store as MemorySessionStore).saved!;
      for (final m in marks) {
        expect('${saved.username} ${saved.refreshToken}', isNot(contains(m)));
      }
    });
  });
}
