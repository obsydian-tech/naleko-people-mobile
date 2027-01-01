import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:people_mobile/auth/install_mark.dart';
import 'package:people_mobile/auth/session_store.dart';

class _Mark implements InstallMark {
  bool there = false;

  @override
  Future<bool> isSet() async => there;

  @override
  Future<void> set() async => there = true;
}

// Kept apart from session_store_test.dart: that file swaps the storage for an
// in-memory copy, and this one needs the real channel so a delete can fail.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  // A clean-up that fails part way must not leave the old sign-in to open at the
  // next start (NH-522 independent check, T-1). Fails if the two lines in
  // SecureSessionStore.read are swapped (mark first, clear second).
  const ch = MethodChannel('plugins.it_nomads.com/flutter_secure_storage');
  final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  late Map<String, String> chain;
  var deletes = 0;
  int? failAt;

  setUp(() {
    chain = {
      'naleko.session.username': 'old',
      'naleko.session.refresh': 'r-old',
      'naleko.company.colour': '#fff',
      'naleko.company.tenant': 't',
    };
    deletes = 0;
    failAt = null;
    messenger.setMockMethodCallHandler(ch, (c) async {
      final k = (c.arguments as Map)['key'];
      switch (c.method) {
        case 'read':
          return chain[k];
        case 'write':
          chain['$k'] = (c.arguments as Map)['value'] as String;
          return null;
        case 'delete':
          if (++deletes == failAt) throw PlatformException(code: 'x');
          chain.remove(k);
          return null;
      }
      return null;
    });
  });
  tearDown(() => messenger.setMockMethodCallHandler(ch, null));

  for (final f in [1, 2, 3, 4]) {
    test('clean-up fails at delete $f: never opened, now or at the next start', () async {
      const plug = FlutterSecureStorage();
      final mark = _Mark();
      failAt = f;
      SavedSession? first;
      try {
        first = await SecureSessionStore(storage: plug, mark: mark).read();
      } on PlatformException {
        // The failure may come out; what matters is what is left.
      }
      expect(first, isNull);
      expect(mark.there, false);
      // Next start: the clean-up finishes, and the old sign-in is not opened.
      final next = await SecureSessionStore(storage: plug, mark: mark).read();
      expect(next, isNull);
      expect(chain, isEmpty);
      expect(mark.there, true);
    });
  }
}
