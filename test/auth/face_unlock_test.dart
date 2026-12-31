import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:people_mobile/auth/auth_controller.dart';
import 'package:people_mobile/auth/session_store.dart';
import 'package:people_mobile/config/app_config.dart';
import 'package:people_mobile/main.dart';

import 'fakes.dart';

const _config = AppConfig(
  apiBaseUrl: 'https://api.test',
  cognitoRegion: 'eu-west-1',
  cognitoUserPoolId: 'eu-west-1_x',
  cognitoClientId: 'c',
);

void main() {
  late FakeGateway gateway;
  late MemorySessionStore store;
  late FakeLock lock;

  setUp(() {
    gateway = FakeGateway(
      fakeIdToken(expires: DateTime.now().add(const Duration(hours: 1))),
    );
    store = MemorySessionStore();
    lock = FakeLock();
  });

  void keepSession() => store.saved = const SavedSession(
    username: 'test@example.com',
    refreshToken: 'r1',
  );

  Future<void> open(WidgetTester tester) async {
    final auth = AuthController(gateway: gateway, store: store, lock: lock);
    await tester.pumpWidget(NalekoPeopleApp(config: _config, auth: auth));
    await tester.pumpAndSettle();
  }

  testWidgets('face or fingerprint opens a kept session', (tester) async {
    keepSession();
    await open(tester);
    expect(lock.asked, 1);
    expect(find.text('Nothing to do now'), findsOneWidget);
  });

  testWidgets('if it fails the password screen shows and nothing is renewed', (
    tester,
  ) async {
    keepSession();
    lock.opens = false;
    await open(tester);
    expect(find.byKey(const Key('password')), findsOneWidget);
    expect(find.byKey(const Key('problem')), findsNothing);
    expect(gateway.refreshes, 0);
    expect(store.saved, isNotNull);
  });

  testWidgets('the password works after a failed check', (tester) async {
    keepSession();
    lock.opens = false;
    await open(tester);
    await tester.enterText(find.byKey(const Key('email')), 'test@example.com');
    await tester.enterText(find.byKey(const Key('password')), 'pw');
    await tester.tap(find.byKey(const Key('sign-in')));
    await tester.pumpAndSettle();
    expect(find.text('Nothing to do now'), findsOneWidget);
  });

  testWidgets('with nothing kept, face or fingerprint is not asked for', (
    tester,
  ) async {
    await open(tester);
    expect(lock.asked, 0);
    expect(find.byKey(const Key('password')), findsOneWidget);
  });
}
