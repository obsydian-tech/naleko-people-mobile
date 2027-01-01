import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:people_mobile/alerts/alert_phone.dart';
import 'package:people_mobile/auth/session_store.dart';
import 'package:people_mobile/hr/id_check_panel.dart';
import 'package:people_mobile/main.dart';
import 'package:people_mobile/onboarding/consent_screen.dart';
import 'package:people_mobile/screens/camera_screen.dart';

import '../auth/fakes.dart';
import '../hr/fake_hr_server.dart';
import '../onboarding/fake_server.dart';
import 'fakes.dart';

/// A face check that waits for the test to answer it.
class _HeldLock extends FakeLock {
  _HeldLock() : super();

  Completer<bool>? hold;

  @override
  Future<bool> confirm() {
    confirmed++;
    return hold?.future ?? Future.value(confirmOpens);
  }
}

/// NH-529 section 5: a tap on an alert opens the right screen.
void main() {
  late FakeServer mine;
  late FakeHrServer hr;
  late DateTime now;
  late Rig rig;
  late FakeShots shots;

  Future<void> start(
    WidgetTester tester, {
    List<String> groups = const ['employee'],
    bool signIn = true,
    FakeLock? lock,
    bool keptSession = false,
    AlertPermission permission = AlertPermission.on,
  }) async {
    tester.view.physicalSize = const Size(1170, 2532);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    tester.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
    rig = Rig(
      groups: groups,
      appLock: lock,
      clock: () => now,
      permission: permission,
    );
    addTearDown(rig.alerts.dispose);
    await tester.pumpWidget(
      NalekoPeopleApp(
        config: testConfig.copyWithDocuments('https://documents.test'),
        auth: rig.auth,
        alerts: rig.alerts,
        onboardingApi: mine.api,
        hrApi: hr.api,
        camera: FakePhotos(),
        viewfinder: shots,
        files: FakeChooser(),
      ),
    );
    await tester.pumpAndSettle();
    if (signIn) {
      await rig.auth.signIn('test@example.com', 'pw');
      await tester.pumpAndSettle();
    }
  }

  Future<void> tapAlert(
    WidgetTester tester,
    AlertResponse r, {
    bool early = false,
  }) async {
    rig.phone.tap(r);
    await tester.pumpAndSettle();
  }

  Future<void> drawn(WidgetTester tester) async {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 300)),
    );
    await tester.pumpAndSettle();
  }

  setUp(() {
    now = DateTime.utc(2027, 1, 1, 12);
    mine = FakeServer()..consented = true;
    hr = FakeHrServer();
    shots = FakeShots();
  });

  Finder key(String k) => find.byKey(Key(k));
  final panel = find.byType(IdCheckPanel);
  final camera = find.byType(CameraScreen);

  void sentBack({String reason = 'The last one was too dark.'}) {
    mine.idState = 'SENT_BACK';
    mine.idFiles
      ..clear()
      ..add({'state': 'SENT_BACK', 'reason': reason});
  }

  group('AC-10 HR\'s alert', () {
    Map<String, dynamic> id(String idv, {String type = 'NATIONAL_ID'}) => {
      'document_id': idv,
      'employee_id': 'emp-$idv',
      'employee_name': 'Person $idv',
      'document_type': type,
      'check': 'MATCHES',
    };

    testWidgets('the right ID of three opens, after one face check', (
      tester,
    ) async {
      hr.waiting.add(id('doc-3'));
      await start(tester, groups: ['hr_staff']);
      await tapAlert(tester, tapOf('id_waiting', id: 'doc-3'));
      await drawn(tester);
      expect(panel, findsOneWidget);
      expect(find.text('Person doc-3'), findsWidgets);
      expect(hr.calls.any((c) => c.contains('doc-3/url')), isTrue);
      expect(hr.calls.any((c) => c.contains('doc-1/url')), isFalse);
      // One check for one tap: the open app's check also opens the ID.
      expect(rig.lock.confirmed, 1);
    });

    testWidgets('gone, decided, a bank letter, two with that id, a failed '
        'read: HR Home, no panel', (tester) async {
      hr.waiting.add(id('dup'));
      hr.waiting.add(id('dup'));
      await start(tester, groups: ['hr_staff']);
      for (final (alert, id) in [
        ('a1', 'missing'),
        ('a2', 'doc-2'), // a bank letter
        ('a3', 'dup'), // two with that id
      ]) {
        await tapAlert(tester, tapOf('id_waiting', id: id, alertId: alert));
        await drawn(tester);
        expect(panel, findsNothing, reason: id);
      }
      // Decided meanwhile: it is not on the list any more.
      hr.waiting.removeWhere((w) => w['document_id'] == 'doc-1');
      await tapAlert(tester, tapOf('id_waiting', id: 'doc-1', alertId: 'a4'));
      expect(panel, findsNothing);
      // A failed read.
      hr.waiting.add(id('doc-1'));
      hr.fails['/v1/verifications'] = (500, 'broken');
      await tapAlert(tester, tapOf('id_waiting', id: 'doc-1', alertId: 'a5'));
      expect(panel, findsNothing);
    });

    testWidgets('the old list has it but the fresh read fails: no panel', (
      tester,
    ) async {
      await start(tester, groups: ['hr_staff']);
      expect(find.text('Zodwa Ngcobo'), findsOneWidget);
      hr.fails['/v1/verifications'] = (500, 'broken');
      await tapAlert(tester, tapOf('id_waiting', id: 'doc-1'));
      expect(panel, findsNothing);
      expect(hr.calls.any((c) => c.contains('doc-1/url')), isFalse);
    });

    testWidgets('an employee alert while HR is signed in: Home, nothing said', (
      tester,
    ) async {
      await start(tester, groups: ['hr_staff']);
      await tapAlert(tester, tapOf('id_sent_back'));
      expect(camera, findsNothing);
      expect(panel, findsNothing);
      expect(rig.lock.confirmed, 0);
      expect(find.text('2 things need you'), findsOneWidget);
    });
  });

  group('AC-11 a new photo is needed', () {
    testWidgets('the camera opens with HR\'s reason', (tester) async {
      sentBack();
      await start(tester);
      await tapAlert(tester, tapOf('id_sent_back'));
      expect(camera, findsOneWidget);
      expect(find.text('The last one was too dark.'), findsOneWidget);
      expect(find.text('Fit all four corners'), findsOneWidget);
      expect(rig.lock.confirmed, 1);
    });

    testWidgets('the notice comes first when it was never accepted', (
      tester,
    ) async {
      mine.consented = false;
      sentBack();
      await start(tester);
      await tapAlert(tester, tapOf('id_sent_back'));
      expect(find.byType(ConsentScreen), findsOneWidget);
      expect(camera, findsNothing);
    });

    testWidgets('no reason: no line; a long one stops at two lines, also at '
        'the largest text', (tester) async {
      sentBack(reason: '');
      await start(tester);
      await tapAlert(tester, tapOf('id_sent_back'));
      expect(camera, findsOneWidget);
      expect(key('camera-reason'), findsNothing);
      final semantics = tester.ensureSemantics();
      await tester.tap(find.bySemanticsLabel('Close'));
      await tester.pumpAndSettle();
      semantics.dispose();
      sentBack(reason: 'Too dark. ' * 40);
      tester.platformDispatcher.textScaleFactorTestValue = 2.5;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await tapAlert(tester, tapOf('id_sent_back', alertId: 'a2'));
      final line = tester.widget<Text>(key('camera-reason'));
      expect(line.maxLines, 2);
      expect(line.overflow, TextOverflow.ellipsis);
      expect(tester.takeException(), isNull);
    });

    for (final (name, state) in [
      ('with HR', 'WITH_HR'),
      ('accepted', 'ACCEPTED'),
      ('not sent yet', 'NOT_UPLOADED'),
    ]) {
      testWidgets('now $name: Home, no camera', (tester) async {
        await start(tester);
        mine.idState = state;
        if (state != 'NOT_UPLOADED') mine.idFiles.add({'state': state});
        await tapAlert(tester, tapOf('id_sent_back'));
        expect(camera, findsNothing);
      });
    }

    testWidgets('a company that is paused, or a failed read: Home', (
      tester,
    ) async {
      sentBack();
      await start(tester);
      mine.fails['/v1/me/requests'] = (500, 'no');
      mine.offline = true;
      await tapAlert(tester, tapOf('id_sent_back'));
      expect(camera, findsNothing);
    });

    testWidgets('the old answer says sent back but the fresh read fails: no '
        'camera', (tester) async {
      sentBack();
      await start(tester);
      expect(key('upload-id'), findsOneWidget);
      mine.offline = true;
      await tapAlert(tester, tapOf('id_sent_back'));
      expect(camera, findsNothing);
    });

    testWidgets('the ordinary refresh at the same moment: it opens, once', (
      tester,
    ) async {
      sentBack();
      await start(tester);
      rig.phone.tap(tapOf('id_sent_back'));
      // The app coming back starts the ordinary read just as the tap arrives.
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();
      expect(camera, findsOneWidget);
    });
  });

  group('AC-12 accepted', () {
    testWidgets('Home with the Documents panel, after a fresh read', (
      tester,
    ) async {
      mine.catchUp('ACCEPTED');
      await start(tester);
      mine.calls.clear();
      await tapAlert(tester, tapOf('id_accepted'));
      expect(key('doc-NATIONAL_ID'), findsOneWidget);
      expect(mine.calls, contains('GET /v1/me'));
    });
  });

  group('AC-8 the face check', () {
    testWidgets('open app: "Checking it\'s you" while it is asked, and one '
        'check only', (tester) async {
      final lock = _HeldLock()..hold = Completer<bool>();
      sentBack();
      await start(tester, lock: lock);
      rig.phone.tap(tapOf('id_sent_back'));
      await tester.pump();
      await tester.pump();
      expect(find.text("Checking it's you"), findsOneWidget);
      lock.hold!.complete(true);
      await tester.pumpAndSettle();
      expect(find.text("Checking it's you"), findsNothing);
      expect(camera, findsOneWidget);
      expect(lock.confirmed, 1);
    });

    testWidgets('open app, not passed: stays signed in on Home; HR sees the '
        'existing line', (tester) async {
      await start(tester, groups: ['hr_staff']);
      rig.lock.confirmOpens = false;
      await tapAlert(tester, tapOf('id_waiting', id: 'doc-1'));
      expect(rig.auth.status.name, 'signedIn');
      expect(panel, findsNothing);
      expect(
        find.text(
          'The ID stays closed until your face or fingerprint is checked.',
        ),
        findsOneWidget,
      );
      expect(hr.calls.any((c) => c.contains('/url')), isFalse);
      await tester.pump(const Duration(seconds: 4));
      await tester.pumpAndSettle();
    });

    testWidgets('open app, not passed, employee: the card with Take photo '
        'still works', (tester) async {
      sentBack();
      await start(tester);
      rig.lock.confirmOpens = false;
      await tapAlert(tester, tapOf('id_sent_back'));
      expect(rig.auth.status.name, 'signedIn');
      expect(camera, findsNothing);
      expect(key('upload-id'), findsOneWidget);
      await tester.tap(find.text('Take photo'));
      await tester.pumpAndSettle();
      expect(camera, findsOneWidget);
    });

    testWidgets('closed, session kept: the unlock screen, the check starts by '
        'itself, then the screen', (tester) async {
      sentBack();
      await start(tester, signIn: false);
      // A kept session from an earlier start.
      await rig.store.write(
        const SavedSession(username: 'u', refreshToken: 'r'),
      );
      rig.phone.early.add(tapOf('id_sent_back'));
      await rig.alerts.start();
      await rig.auth.restore();
      await tester.pumpAndSettle();
      expect(rig.lock.asked, 1, reason: 'started by itself');
      expect(camera, findsOneWidget);
      // That one check was the tap's check.
      expect(rig.lock.confirmed, 0);
    });

    testWidgets('closed, HR: the unlock also opens the ID, with no second '
        'check', (tester) async {
      await start(tester, groups: ['hr_staff'], signIn: false);
      await rig.store.write(
        const SavedSession(username: 'u', refreshToken: 'r'),
      );
      rig.phone.early.add(tapOf('id_waiting', id: 'doc-1'));
      await rig.alerts.start();
      await rig.auth.restore();
      await tester.pumpAndSettle();
      await drawn(tester);
      expect(rig.lock.asked, 1);
      expect(rig.lock.confirmed, 0);
      expect(panel, findsOneWidget);
    });

    testWidgets('away 5 minutes: the unlock screen, the check starts by '
        'itself', (tester) async {
      sentBack();
      await start(tester);
      rig.phone.tap(tapOf('id_sent_back'));
      // The tap arrives while away: nothing opens under the lock.
      for (final s in [
        AppLifecycleState.inactive,
        AppLifecycleState.hidden,
        AppLifecycleState.paused,
      ]) {
        tester.binding.handleAppLifecycleStateChanged(s);
      }
      now = now.add(const Duration(minutes: 6));
      for (final s in [
        AppLifecycleState.hidden,
        AppLifecycleState.inactive,
        AppLifecycleState.resumed,
      ]) {
        tester.binding.handleAppLifecycleStateChanged(s);
      }
      await tester.pumpAndSettle();
      expect(rig.lock.asked, 1);
      expect(camera, findsOneWidget);
    });

    testWidgets('closed, not passed: the password screen, the tap waits and '
        'opens after sign-in; an employee goes straight on', (tester) async {
      sentBack();
      await start(tester, signIn: false);
      await rig.store.write(
        const SavedSession(username: 'u', refreshToken: 'r'),
      );
      rig.lock.opens = false;
      rig.phone.early.add(tapOf('id_sent_back'));
      await rig.alerts.start();
      await rig.auth.restore();
      await tester.pumpAndSettle();
      expect(key('signed-out'), findsOneWidget);
      expect(camera, findsNothing);
      await rig.auth.signIn('test@example.com', 'pw');
      await tester.pumpAndSettle();
      expect(camera, findsOneWidget);
      expect(rig.lock.confirmed, 0, reason: 'a password is not a face check');
    });

    testWidgets('a password is not a face check: HR is still asked before the '
        'ID opens', (tester) async {
      await start(tester, groups: ['hr_staff'], signIn: false);
      rig.phone.tap(tapOf('id_waiting', id: 'doc-1'));
      await tester.pumpAndSettle();
      expect(key('signed-out'), findsOneWidget);
      await rig.auth.signIn('test@example.com', 'pw');
      await tester.pumpAndSettle();
      await drawn(tester);
      expect(rig.lock.confirmed, 1);
      expect(panel, findsOneWidget);
    });
  });

  group('AC-13 signed out, then in', () {
    testWidgets('another HR person of the same company may get that ID, after '
        'their own check; an employee\'s alert opens HR Home', (tester) async {
      await start(tester, groups: ['hr_staff'], signIn: false);
      rig.phone.tap(tapOf('id_sent_back'));
      await tester.pumpAndSettle();
      await rig.auth.signIn('test@example.com', 'pw');
      await tester.pumpAndSettle();
      expect(camera, findsNothing);
      expect(find.text('2 things need you'), findsOneWidget);
    });

    testWidgets('after 15 minutes: Home', (tester) async {
      sentBack();
      await start(tester, signIn: false);
      rig.phone.tap(tapOf('id_sent_back'));
      await tester.pumpAndSettle();
      now = now.add(const Duration(minutes: 16));
      await rig.auth.signIn('test@example.com', 'pw');
      await tester.pumpAndSettle();
      expect(camera, findsNothing);
      expect(key('upload-id'), findsOneWidget);
    });

    testWidgets('Sign out drops a waiting tap', (tester) async {
      sentBack();
      await start(tester, signIn: false);
      rig.phone.tap(tapOf('id_sent_back'));
      await tester.pumpAndSettle();
      rig.alerts.taps.drop();
      await rig.auth.signIn('test@example.com', 'pw');
      await tester.pumpAndSettle();
      expect(camera, findsNothing);
    });
  });

  group('AC-14 in the middle of something', () {
    testWidgets('a photo being taken is not closed, no check meanwhile; the '
        'tap opens after, face first', (tester) async {
      hr.waiting.clear();
      sentBack();
      await start(tester);
      await tester.tap(find.text('Take photo'));
      await tester.pumpAndSettle();
      expect(camera, findsOneWidget);
      rig.phone.tap(tapOf('id_sent_back'));
      await tester.pumpAndSettle();
      // Still the same camera; nobody was asked.
      expect(camera, findsOneWidget);
      expect(rig.lock.confirmed, 0);
      final semantics = tester.ensureSemantics();
      await tester.tap(find.bySemanticsLabel('Close'));
      await tester.pumpAndSettle();
      semantics.dispose();
      // The flow ended: the tap now holds, face first, and opens the camera.
      expect(rig.lock.confirmed, 1);
      expect(camera, findsOneWidget);
    });

    testWidgets('a plain panel closes', (tester) async {
      mine.catchUp('ACCEPTED');
      await start(tester);
      await tester.tap(key('tile-documents'));
      await tester.pumpAndSettle();
      expect(key('doc-NATIONAL_ID'), findsOneWidget);
      sentBack();
      await tapAlert(tester, tapOf('id_sent_back'));
      expect(key('doc-NATIONAL_ID'), findsNothing);
      expect(camera, findsOneWidget);
    });

    testWidgets('the same ID already open: it stays, no check asked', (
      tester,
    ) async {
      await start(tester, groups: ['hr_staff']);
      await tester.tap(find.text('Check').first);
      await drawn(tester);
      expect(panel, findsOneWidget);
      final asked = rig.lock.confirmed;
      await tapAlert(tester, tapOf('id_waiting', id: 'doc-1'));
      expect(panel, findsOneWidget);
      expect(rig.lock.confirmed, asked);
    });
  });

  group('AC-15 / AC-16', () {
    testWidgets('an unknown kind, or hr_replied today: the app as normal', (
      tester,
    ) async {
      sentBack();
      await start(tester);
      await tapAlert(tester, tapOf('hr_replied', id: null));
      await tapAlert(tester, tapOf('brand_new', alertId: 'a2'));
      expect(camera, findsNothing);
      expect(rig.lock.confirmed, 0);
    });

    testWidgets('an alert arrives in the open app: Home reads again, nothing '
        'opens', (tester) async {
      await start(tester);
      expect(key('upload-id'), findsOneWidget);
      sentBack();
      mine.calls.clear();
      rig.phone.arrive();
      await tester.pumpAndSettle();
      expect(mine.calls, contains('GET /v1/me/requests'));
      expect(camera, findsNothing);
      expect(find.text('The last one was too dark.'), findsOneWidget);
    });
  });

  group('AC-17 gone', () {
    testWidgets('no Phone test on Me for either role', (tester) async {
      await start(tester);
      await tester.tap(find.text('Me').last);
      await tester.pumpAndSettle();
      expect(find.text('Phone test'), findsNothing);
      expect(find.text('See the parts'), findsNothing);
    });

    testWidgets('no Phone test on HR Me', (tester) async {
      await start(tester, groups: ['hr_staff']);
      await tester.tap(find.text('Me').last);
      await tester.pumpAndSettle();
      expect(find.text('Phone test'), findsNothing);
    });
  });

  group('AC-2 / AC-18 the "Alerts are off" row', () {
    testWidgets('employee: in the account panel, above Auto/Light/Dark, and a '
        'tap opens Settings', (tester) async {
      await start(tester, permission: AlertPermission.off);
      await tester.tap(find.text('T'));
      await tester.pumpAndSettle();
      expect(find.text('Alerts are off'), findsOneWidget);
      expect(find.text('Turn them on in Settings.'), findsOneWidget);
      await tester.tap(key('alerts-off'));
      expect(rig.phone.settingsOpened, 1);
    });

    testWidgets('HR: on Me; never asked shows nothing', (tester) async {
      await start(
        tester,
        groups: ['hr_staff'],
        permission: AlertPermission.notAsked,
      );
      await tester.tap(find.text('Me').last);
      await tester.pumpAndSettle();
      expect(key('alerts-off'), findsNothing);
    });

    testWidgets('at 320 wide and the largest text, in light and dark, it fits '
        'and is read out', (tester) async {
      final semantics = tester.ensureSemantics();
      tester.platformDispatcher.textScaleFactorTestValue = 3;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      for (final b in [Brightness.light, Brightness.dark]) {
        tester.platformDispatcher.platformBrightnessTestValue = b;
        await start(
          tester,
          groups: ['hr_staff'],
          permission: AlertPermission.off,
        );
        tester.view.physicalSize = const Size(960, 2000);
        tester.view.devicePixelRatio = 3;
        await tester.tap(find.text('Me').last);
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        expect(key('alerts-off'), findsOneWidget);
        expect(find.bySemanticsLabel(RegExp('Alerts are off')), findsWidgets);
      }
      tester.platformDispatcher.clearPlatformBrightnessTestValue();
      semantics.dispose();
    });
  });

  group('AC-1 where the question comes', () {
    testWidgets('employee: when the ID shows as with HR', (tester) async {
      mine.catchUp('WITH_HR');
      await start(tester, permission: AlertPermission.notAsked);
      expect(rig.phone.asked, 1);
    });

    testWidgets('employee: an ID sent from start to "Done" is asked once, '
        'after "Done" and not before', (tester) async {
      final semantics = tester.ensureSemantics();
      mine.consented = true;
      // Only the ID is owed: its journey alone (the run has its own test).
      mine.bankOwed = false;
      shots.next = testPhoto();
      await start(tester, permission: AlertPermission.notAsked);
      await tester.tap(find.text('Take photo'));
      await tester.pumpAndSettle();
      await tester.tap(find.bySemanticsLabel('Take photo'));
      await tester.pumpAndSettle();
      await tester.runAsync(() async {
        await tester.tap(key('send-id'));
        for (var i = 0; i < 200; i++) {
          await Future<void>.delayed(const Duration(milliseconds: 50));
          await tester.pump(const Duration(milliseconds: 500));
          if (key('done').evaluate().isNotEmpty) break;
        }
      });
      await tester.pumpAndSettle();
      // "With HR." shows while the check screen is still on top: not asked.
      expect(key('done'), findsOneWidget);
      expect(rig.phone.asked, 0);
      await tester.tap(key('done'));
      await tester.pumpAndSettle();
      expect(rig.phone.asked, 1);
      // Not again on a tab change.
      await tester.tap(find.text('Me').last);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Home').last);
      await tester.pumpAndSettle();
      expect(rig.phone.asked, 1);
      semantics.dispose();
    });

    testWidgets('employee: a run of documents is asked once, after "Done", '
        'even when the first photo is the ID', (tester) async {
      final semantics = tester.ensureSemantics();
      mine.consented = true;
      shots.next = testPhoto();
      await start(tester, permission: AlertPermission.notAsked);
      await tester.tap(find.text('Take photo'));
      await tester.pumpAndSettle();
      Future<void> next() async {
        await tester.tap(find.bySemanticsLabel('Take photo'));
        await tester.pumpAndSettle();
        await tester.runAsync(() async {
          await tester.tap(key('send-id'));
          for (var i = 0; i < 200; i++) {
            await Future<void>.delayed(const Duration(milliseconds: 40));
            await tester.pump(const Duration(milliseconds: 400));
            if (find.text('Fit all four corners').evaluate().isNotEmpty ||
                key('run-sent').evaluate().isNotEmpty) {
              break;
            }
          }
        });
        await tester.pump(const Duration(milliseconds: 400));
      }

      await next();
      // The ID is with HR while the run is on top: not asked.
      expect(rig.phone.asked, 0);
      await next();
      expect(key('run-sent'), findsOneWidget);
      expect(rig.phone.asked, 0);
      await tester.tap(find.text('Done'));
      await tester.pumpAndSettle();
      expect(rig.phone.asked, 1);
      semantics.dispose();
    });

    testWidgets('employee: not with the ID still to send', (tester) async {
      await start(tester, permission: AlertPermission.notAsked);
      expect(rig.phone.asked, 0);
    });

    testWidgets('HR: after the first list', (tester) async {
      await start(
        tester,
        groups: ['hr_staff'],
        permission: AlertPermission.notAsked,
      );
      expect(rig.phone.asked, 1);
    });
  });

  group('review round 1: taps that meet something else going on', () {
    Map<String, dynamic> idRow(String v, String n) => {
      'document_id': v,
      'employee_id': 'emp-$n',
      'employee_name': n,
      'document_type': 'NATIONAL_ID',
      'check': 'MATCHES',
    };

    testWidgets(
      'two rows share the id: an ordinary Check after the tap still asks',
      (tester) async {
        hr.waiting
          ..clear()
          ..add(idRow('dup', 'Ann'))
          ..add(idRow('dup', 'Ben'));
        await start(tester, groups: ['hr_staff']);
        await tapAlert(tester, tapOf('id_waiting', id: 'dup'));
        expect(panel, findsNothing);
        expect(rig.lock.confirmed, 1);
        await tester.tap(find.text('Check').first);
        await tester.pumpAndSettle();
        await drawn(tester);
        expect(rig.lock.confirmed, 2, reason: 'ordinary Check asks every time');
      },
    );

    testWidgets('a failed read, then an ordinary Check: it asks', (
      tester,
    ) async {
      await start(tester, groups: ['hr_staff']);
      hr.fails['/v1/verifications'] = (500, 'x');
      await tapAlert(tester, tapOf('id_waiting', id: 'doc-1'));
      hr.fails.clear();
      await tester.tap(find.text('Check').first);
      await tester.pumpAndSettle();
      await drawn(tester);
      expect(rig.lock.confirmed, 2);
    });

    testWidgets(
      'a second alert while the panel of the first is open opens the second ID',
      (tester) async {
        hr.waiting.add(idRow('doc-3', 'Third'));
        await start(tester, groups: ['hr_staff']);
        await tapAlert(tester, tapOf('id_waiting', id: 'doc-1'));
        await drawn(tester);
        expect(panel, findsOneWidget);
        await tapAlert(tester, tapOf('id_waiting', id: 'doc-3', alertId: 'a2'));
        await drawn(tester);
        expect(hr.calls.any((c) => c.contains('doc-3/url')), isTrue);
        expect(tester.widget<IdCheckPanel>(panel).document.id, 'doc-3');
      },
    );

    testWidgets(
      'a panel opened by hand, a slow refresh, an alert for another ID: the panel opens',
      (tester) async {
        hr.waiting.add(idRow('doc-3', 'Third'));
        await start(tester, groups: ['hr_staff']);
        await tester.tap(find.text('Check').first);
        await tester.pumpAndSettle();
        await drawn(tester);
        expect(panel, findsOneWidget);
        final slow = Completer<void>();
        hr.holdNext.add(slow); // the refresh after the panel closes
        await tapAlert(tester, tapOf('id_waiting', id: 'doc-3'));
        await drawn(tester);
        slow.complete();
        await tester.pumpAndSettle();
        await drawn(tester);
        expect(panel, findsOneWidget);
      },
    );

    for (final role in ['hr_staff', 'employee']) {
      testWidgets(
        'cold start, the read fails, $role: the usual message with Try again',
        (tester) async {
          mine.fails['/v1/me/documents'] = (500, 'x');
          hr.fails['/v1/verifications'] = (500, 'x');
          final slow = Completer<void>();
          (role == 'hr_staff' ? hr.holdNext : mine.holdNext).add(slow);
          await start(tester, groups: [role], signIn: false);
          rig.phone.tap(
            tapOf(role == 'hr_staff' ? 'id_waiting' : 'id_sent_back'),
          );
          await tester.pump();
          await rig.auth.signIn('test@example.com', 'pw');
          for (var i = 0; i < 20; i++) {
            await tester.pump(const Duration(milliseconds: 100));
          }
          slow.complete();
          for (var i = 0; i < 20; i++) {
            await tester.pump(const Duration(milliseconds: 100));
          }
          expect(find.text('Try again'), findsOneWidget);
        },
      );
    }

    testWidgets(
      'a refresh that starts just after the read for the tap: the camera keeps the reason',
      (tester) async {
        mine.idState = 'WITH_HR';
        mine.idFiles.add({'state': 'WITH_HR'});
        await start(tester);
        sentBack();
        final tapRead = Completer<void>();
        final refresh = Completer<void>();
        mine.holdNext
          ..add(tapRead)
          ..add(refresh);
        rig.phone.tap(tapOf('id_sent_back'));
        for (var i = 0; i < 10; i++) {
          await tester.pump(const Duration(milliseconds: 50));
        }
        tester.binding.handleAppLifecycleStateChanged(
          AppLifecycleState.inactive,
        );
        tester.binding.handleAppLifecycleStateChanged(
          AppLifecycleState.resumed,
        );
        await tester.pump();
        tapRead.complete();
        for (var i = 0; i < 20; i++) {
          await tester.pump(const Duration(milliseconds: 50));
        }
        expect(camera, findsOneWidget);
        final shown = key('camera-reason').evaluate().length;
        refresh.complete();
        await tester.pumpAndSettle();
        expect(shown, 1);
      },
    );

    testWidgets(
      'the face check on return starts only once the app is in front',
      (tester) async {
        await start(tester, groups: ['hr_staff']);
        final b = tester.binding;
        b.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
        b.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
        now = now.add(const Duration(minutes: 6));
        b.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
        rig.phone.tap(tapOf('id_waiting'));
        await tester.pump();
        await tester.pump();
        final early = rig.lock.asked;
        b.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
        await tester.pumpAndSettle();
        await drawn(tester);
        expect(early, 0);
      },
    );

    testWidgets(
      'a tap handed over just before the lock falls, face fails, password: the employee goes straight to the camera',
      (tester) async {
        sentBack();
        await start(tester);
        final b = tester.binding;
        b.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
        b.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
        now = now.add(const Duration(minutes: 6));
        rig.lock.opens = false;
        rig.lock.confirmOpens = false;
        rig.phone.tap(tapOf('id_sent_back'));
        await tester.pump();
        b.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
        b.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
        await tester.pumpAndSettle();
        expect(rig.auth.status.name, 'signedOut');
        await rig.auth.signIn('test@example.com', 'pw');
        await tester.pumpAndSettle();
        expect(rig.lock.confirmed, 0);
        expect(camera, findsOneWidget);
      },
    );
  });
}
