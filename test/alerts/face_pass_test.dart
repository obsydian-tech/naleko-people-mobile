import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fakes.dart';

/// NH-529 AC-9: the face check of an alert tap also opens that one ID, once,
/// for a minute, and nothing else.
void main() {
  late DateTime now;
  late Rig rig;

  Future<void> signedIn(WidgetTester tester) async {
    now = DateTime.utc(2027, 1, 1, 12);
    rig = Rig(groups: ['hr_staff'], clock: () => now);
    addTearDown(rig.alerts.dispose);
    await rig.auth.signIn('test@example.com', 'pw');
    await tester.pump();
  }

  testWidgets('opens that document once, with no new check', (tester) async {
    await signedIn(tester);
    rig.auth.grantPass('doc-1');
    expect(await rig.auth.confirmFace(documentId: 'doc-1'), isTrue);
    expect(rig.lock.confirmed, 0);
    // Once: the next one asks.
    await rig.auth.confirmFace(documentId: 'doc-1');
    expect(rig.lock.confirmed, 1);
  });

  testWidgets('not after 60 seconds', (tester) async {
    await signedIn(tester);
    rig.auth.grantPass('doc-1');
    now = now.add(const Duration(seconds: 61));
    await rig.auth.confirmFace(documentId: 'doc-1');
    expect(rig.lock.confirmed, 1);
  });

  testWidgets('59 seconds still holds', (tester) async {
    await signedIn(tester);
    rig.auth.grantPass('doc-1');
    now = now.add(const Duration(seconds: 59));
    await rig.auth.confirmFace(documentId: 'doc-1');
    expect(rig.lock.confirmed, 0);
  });

  testWidgets('not after the app was really out of sight', (tester) async {
    await signedIn(tester);
    rig.auth.grantPass('doc-1');
    rig.auth.appHidden();
    await rig.auth.confirmFace(documentId: 'doc-1');
    expect(rig.lock.confirmed, 1);
  });

  testWidgets('"inactive" alone (the face prompt, the drawer) keeps it', (
    tester,
  ) async {
    await signedIn(tester);
    rig.auth.grantPass('doc-1');
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await rig.auth.confirmFace(documentId: 'doc-1');
    expect(rig.lock.confirmed, 0);
  });

  testWidgets('not after the session ended, for any reason', (tester) async {
    await signedIn(tester);
    rig.auth.grantPass('doc-1');
    await rig.auth.signOut();
    await rig.auth.signIn('test@example.com', 'pw');
    await rig.auth.confirmFace(documentId: 'doc-1');
    expect(rig.lock.confirmed, 1);
  });

  testWidgets('not for another document, and not for the ordinary Check', (
    tester,
  ) async {
    await signedIn(tester);
    rig.auth.grantPass('doc-1');
    await rig.auth.confirmFace(documentId: 'doc-2');
    expect(rig.lock.confirmed, 1);
    rig.auth.grantPass('doc-1');
    await rig.auth.confirmFace();
    expect(rig.lock.confirmed, 2);
  });

  testWidgets('a refused check gives no pass and no document route is asked', (
    tester,
  ) async {
    await signedIn(tester);
    rig.lock.confirmOpens = false;
    expect(await rig.auth.confirmFace(documentId: 'doc-1'), isFalse);
    expect(rig.auth.hasPassFor('doc-1'), isFalse);
  });
}
