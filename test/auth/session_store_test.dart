import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:people_mobile/auth/install_mark.dart';
import 'package:people_mobile/auth/session_store.dart';

class _Mark implements InstallMark {
  _Mark(this.there);
  bool there;

  @override
  Future<bool> isSet() async => there;

  @override
  Future<void> set() async => there = true;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const old = SavedSession(username: 'u', refreshToken: 'r0');

  setUp(() => FlutterSecureStorage.setMockInitialValues({}));

  test('a session left by a deleted app is not opened by a new install', () async {
    await SecureSessionStore(mark: _Mark(true)).write(old);
    final mark = _Mark(false);
    final store = SecureSessionStore(mark: mark);
    expect(await store.read(), isNull);
    expect(mark.there, true);
    // Gone for good, not only hidden this once.
    expect(await const FlutterSecureStorage().readAll(), isEmpty);
    // The next person's session is kept as always.
    await store.write(old);
    expect((await store.read())!.refreshToken, 'r0');
  });

  test('the same install keeps its session', () async {
    final store = SecureSessionStore(mark: _Mark(true));
    await store.write(old);
    expect((await store.read())!.refreshToken, 'r0');
  });
}
