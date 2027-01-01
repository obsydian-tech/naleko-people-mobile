import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:people_mobile/auth/auth_controller.dart';
import 'package:people_mobile/auth/auth_words.dart';
import 'package:people_mobile/auth/cognito_gateway.dart';
import 'package:people_mobile/auth/install_mark.dart';
import 'package:people_mobile/auth/session_store.dart';
import 'package:people_mobile/device/lock.dart';
import 'package:people_mobile/me/reveal_controller.dart';

import '../me/fake_me_server.dart';
import 'fakes.dart';

/// NH-559: the saved sign-in opens only for the faces that were set up when it
/// was saved. Tests B-1 to B-16 of specs/NH-559.md (with C-1 to C-10).
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late FakeGateway gateway;
  late MemorySessionStore store;
  late FakeLock lock;
  late DateTime time;
  late AuthController auth;

  const a = FaceSet(FaceSetKind.set, FakeLock.markA);
  const b = FaceSet(FaceSetKind.set, FakeLock.markB);

  setUp(() {
    gateway = FakeGateway(
      fakeIdToken(expires: DateTime.now().add(const Duration(hours: 1))),
    );
    store = MemorySessionStore();
    lock = FakeLock(readsFaces: true);
    time = DateTime(2027, 1, 1, 9);
    auth = AuthController(
      gateway: gateway,
      store: store,
      lock: lock,
      clock: () => time,
    );
  });

  Future<void> signInWithPassword() async {
    await auth.restore();
    await auth.signIn('a@b.co', 'pw');
    expect(auth.status, AuthStatus.signedIn);
  }

  /// A phone restarted the app with a kept sign-in.
  Future<void> startWithKept({String? faces = FakeLock.markA}) async {
    store.saved = SavedSession(
      username: 'a@b.co',
      refreshToken: 'r1',
      faces: faces,
    );
    await auth.restore();
  }

  void expectEnded() {
    expect(auth.status, AuthStatus.signedOut);
    expect(auth.problem, SignInProblem.facesChanged);
    expect(store.saved, isNull);
    expect(gateway.revoked, ['r1']);
  }

  group('the baseline', () {
    test(
      'B-1 is taken at password sign-in and saved with the session',
      () async {
        await signInWithPassword();
        expect(store.saved!.faces, FakeLock.markA);
      },
    );

    test('B-5 nothing set up is kept as "none"', () async {
      lock.faces = const FaceSet.none();
      await signInWithPassword();
      expect(store.saved!.faces, 'none');
      // Nothing set up before, nothing after: fine.
      await auth.restore();
      expect(auth.status, AuthStatus.locked);
    });

    test(
      'B-2 a renewal writes back the old baseline, not a new reading',
      () async {
        await signInWithPassword();
        lock.faces = b;
        final reads = lock.faceReads;
        await auth.renewedIdTokenFor(auth.user!.identity);
        expect(gateway.refreshes, 1);
        expect(store.saved!.faces, FakeLock.markA);
        expect(lock.faceReads, reads); // renewing asks the phone nothing
      },
    );

    test('B-2 a resume after the unlock keeps the old baseline', () async {
      await startWithKept();
      await auth.unlock();
      expect(auth.status, AuthStatus.signedIn);
      expect(store.saved!.faces, FakeLock.markA);
    });

    test('C-5 a phone that cannot tell at sign-in keeps nothing', () async {
      lock.faces = const FaceSet.unreadable();
      await signInWithPassword();
      expect(store.saved, isNull);
      await auth.renewedIdTokenFor(auth.user!.identity);
      expect(store.saved, isNull); // renewals do not save either
      // The first check ends it.
      auth.appHidden();
      auth.appReturned();
      await Future<void>.delayed(Duration.zero);
      expect(auth.status, AuthStatus.signedOut);
      expect(auth.problem, SignInProblem.facesChanged);
    });

    test(
      'C-5 "not now" at sign-in is treated like an unreadable phone',
      () async {
        lock.faces = const FaceSet.notNow();
        await signInWithPassword();
        expect(store.saved, isNull);
      },
    );
  });

  group('a changed face set ends the kept sign-in', () {
    test('B-3 at the start, before the token is used', () async {
      lock.faces = b;
      await startWithKept();
      expectEnded();
      expect(gateway.refreshes, 0);
    });

    test('B-3 at unlock()', () async {
      await startWithKept();
      expect(auth.status, AuthStatus.locked);
      lock.faces = b;
      await auth.unlock();
      expectEnded();
      expect(lock.asked, 0); // not even asked
      expect(gateway.refreshes, 0);
    });

    test('B-3 on coming back, well inside five minutes', () async {
      await signInWithPassword();
      auth.appHidden();
      time = time.add(const Duration(seconds: 20));
      lock.faces = b;
      auth.appReturned();
      await Future<void>.delayed(Duration.zero);
      expectEnded();
    });

    test('B-3 at a fresh ID check', () async {
      await signInWithPassword();
      lock.faces = b;
      expect(await auth.confirmFace(), isFalse);
      expectEnded();
      expect(lock.confirmed, 0);
    });

    test('B-3 at a Show', () async {
      await signInWithPassword();
      lock.faces = b;
      expect(await auth.guardedFace(() => lock.unlock()), isFalse);
      expectEnded();
      expect(lock.asked, 0);
    });

    test('B-4 an old kept session with no baseline is not trusted', () async {
      await startWithKept(faces: null);
      expectEnded();
      expect(gateway.refreshes, 0);
    });

    test('B-5 nothing set up, then a face is set up', () async {
      lock.faces = const FaceSet.none();
      await signInWithPassword();
      lock.faces = a;
      await auth.restore(); // a new start
      expectEnded();
    });

    test('B-9 a check that throws ends the session', () async {
      await signInWithPassword();
      lock.onFaceRead = () => throw StateError('no');
      expect(await auth.confirmFace(), isFalse);
      expectEnded();
    });

    test(
      'B-11 a face added while the prompt waits does not pass (unlock)',
      () async {
        await startWithKept();
        // The prompt opens, then someone adds a face, then it passes.
        lock.answer = Future.delayed(Duration.zero, () {
          lock.faces = b;
          return true;
        });
        await auth.unlock();
        expectEnded();
        expect(gateway.refreshes, 0);
      },
    );

    test(
      'B-11 a face added while the prompt waits does not pass (ID check)',
      () async {
        await signInWithPassword();
        lock.confirmOpens = true;
        final ask = auth.guardedFace(() async {
          lock.faces = b;
          return true;
        });
        expect(await ask, isFalse);
        expectEnded();
      },
    );

    test(
      'B-14 a renewal under way when the check ends it saves nothing after',
      () async {
        final slow = _SlowRefresh(gateway.idToken);
        auth = AuthController(gateway: slow, store: store, lock: lock);
        await startWithKept();
        await auth.unlock();
        expect(auth.status, AuthStatus.signedIn);
        slow.gate = Completer<void>();
        final renewing = auth.renewedIdTokenFor(auth.user!.identity);
        await Future<void>.delayed(Duration.zero);
        lock.faces = b;
        expect(await auth.confirmFace(), isFalse);
        slow.gate!.complete();
        await expectLater(renewing, throwsA(isA<SignInChanged>()));
        expect(store.saved, isNull);
        expect(slow.revoked, ['r1']);
      },
    );

    test('B-16 two checks at once end it once', () async {
      await signInWithPassword();
      lock.faces = b;
      lock.faceHold = Completer<void>();
      final one = auth.confirmFace();
      final two = auth.guardedFace(() => lock.unlock());
      await Future<void>.delayed(Duration.zero);
      lock.faceHold!.complete();
      expect(await one, isFalse);
      expect(await two, isFalse);
      expect(gateway.revoked, ['r1']);
    });

    test('C-3 a call for the session waits for a check under way', () async {
      await signInWithPassword();
      lock.faces = b;
      lock.faceHold = Completer<void>();
      final check = auth.confirmFace();
      await Future<void>.delayed(Duration.zero);
      final token = auth.idToken();
      lock.faceHold!.complete();
      await check;
      expect(await token, isNull);
    });
  });

  group('what does not end anything', () {
    test('B-3 the same face set opens and works as today', () async {
      await startWithKept();
      await auth.unlock();
      expect(auth.status, AuthStatus.signedIn);
      expect(await auth.confirmFace(), isTrue);
      expect(gateway.revoked, isEmpty);
    });

    test(
      'B-12 "not now" at the start shows the unlock screen, nothing ends',
      () async {
        await startWithKept();
        await auth.restore(); // still the kept session
        lock.faces = const FaceSet.notNow();
        await auth.restore();
        expect(auth.status, AuthStatus.locked);
        expect(store.saved, isNotNull);
        expect(gateway.revoked, isEmpty);
      },
    );

    test(
      'B-12 "not now" on return asks the face again, nothing ends',
      () async {
        await signInWithPassword();
        auth.appHidden();
        lock.faces = const FaceSet.notNow();
        auth.appReturned();
        await Future<void>.delayed(Duration.zero);
        expect(auth.status, AuthStatus.signedIn);
        expect(auth.relocked, isTrue);
        expect(store.saved, isNotNull);
      },
    );

    test('B-12 "not now" at unlock opens only when the phone then agrees', () async {
      await startWithKept();
      lock.faces = const FaceSet.notNow();
      await auth.unlock();
      // The prompt ran, but "not now" after it is not a pass: password screen,
      // the kept session stays for the next start.
      expect(auth.status, AuthStatus.signedOut);
      expect(auth.problem, isNull);
      expect(store.saved, isNotNull);
      expect(gateway.refreshes, 0);
      expect(gateway.revoked, isEmpty);
    });

    test(
      'B-12 "not now" at an ID check or a Show answers no, nothing ends',
      () async {
        await signInWithPassword();
        lock.faces = const FaceSet.notNow();
        expect(await auth.confirmFace(), isFalse);
        expect(await auth.guardedFace(() => lock.unlock()), isFalse);
        expect(auth.status, AuthStatus.signedIn);
        expect(gateway.revoked, isEmpty);
      },
    );

    test('B-13 "Use password" then a return changes nothing', () async {
      await startWithKept();
      await auth.usePassword();
      expect(auth.status, AuthStatus.signedOut);
      expect(store.saved, isNotNull);
      auth.appHidden();
      lock.faces = b;
      auth.appReturned();
      await Future<void>.delayed(Duration.zero);
      expect(store.saved, isNotNull); // the kept sign-in was not wiped
      expect(gateway.revoked, isEmpty);
      expect(auth.problem, isNull);
    });

    test('B-13 a return during a sign-in, same faces, drops nothing', () async {
      final hold = Completer<void>();
      auth = AuthController(
        gateway: _SlowSignIn(gateway.idToken, hold.future),
        store: store,
        lock: lock,
        clock: () => time,
      );
      await auth.restore();
      final pending = auth.signIn('a@b.co', 'pw');
      await Future<void>.delayed(Duration.zero);
      auth.appHidden();
      auth.appReturned();
      hold.complete();
      await pending;
      await Future<void>.delayed(Duration.zero);
      expect(auth.status, AuthStatus.signedIn);
      expect(store.saved!.faces, FakeLock.markA);
      expect(lock.faceReads, 3); // before, after, and the return check
    });

    test('B-7 a lock that cannot read faces is never checked', () async {
      lock = FakeLock(); // readsFaces false, like Android and the web build
      auth = AuthController(gateway: gateway, store: store, lock: lock);
      await auth.restore();
      await auth.signIn('a@b.co', 'pw');
      expect(store.saved!.faces, isNull);
      lock.faces = b;
      auth.appHidden();
      auth.appReturned();
      expect(await auth.confirmFace(), isTrue);
      expect(lock.faceReads, 0);
      await auth.restore();
      expect(auth.status, AuthStatus.locked);
      await auth.unlock();
      expect(auth.status, AuthStatus.signedIn);
    });

    test('B-15 no lock at all: sign-in and start work as before', () async {
      auth = AuthController(
        gateway: gateway,
        store: store,
        lock: const NoLock(),
      );
      await auth.restore();
      await auth.signIn('a@b.co', 'pw');
      expect(store.saved!.faces, isNull);
      expect(auth.status, AuthStatus.signedIn);
      await auth.restore();
      expect(auth.status, AuthStatus.signedIn);
    });
  });

  group('NH-559 review fixes', () {
    test(
      'F-1 a face added while the password is being sent is not trusted',
      () async {
        final hold = Completer<void>();
        auth = AuthController(
          gateway: _SlowSignIn(gateway.idToken, hold.future),
          store: store,
          lock: lock,
          clock: () => time,
        );
        await auth.restore();
        final pending = auth.signIn('a@b.co', 'pw');
        await Future<void>.delayed(Duration.zero);
        auth.appHidden();
        lock.faces = b; // added while the sign-in is under way
        auth.appReturned();
        hold.complete();
        await pending;
        await Future<void>.delayed(Duration.zero);
        expect(auth.status, AuthStatus.signedOut);
        expect(auth.problem, SignInProblem.facesChanged);
        expect(store.saved, isNull);
      },
    );

    test(
      'F-1 a face added just after the reading ends it on the return check',
      () async {
        final hold = Completer<void>();
        auth = AuthController(
          gateway: _SlowSignIn(gateway.idToken, hold.future),
          store: store,
          lock: lock,
          clock: () => time,
        );
        await auth.restore();
        lock.faceQueue.addAll([a, a]); // before and after the password
        final pending = auth.signIn('a@b.co', 'pw');
        await Future<void>.delayed(Duration.zero);
        auth.appHidden();
        lock.faces = b;
        auth.appReturned();
        hold.complete();
        await pending;
        await Future<void>.delayed(Duration.zero);
        expect(auth.status, AuthStatus.signedOut);
        expect(auth.problem, SignInProblem.facesChanged);
        expect(store.saved, isNull);
      },
    );

    test('B-2 a resume never takes a new reading', () async {
      await startWithKept();
      lock.faceQueue.addAll([a, a]); // the two checks around the prompt
      lock.faces = b; // anything read after that would be different
      await auth.unlock();
      expect(auth.status, AuthStatus.signedIn);
      expect(store.saved!.faces, FakeLock.markA);
    });

    test('a return after six minutes with a changed set ends it', () async {
      await signInWithPassword();
      auth.appHidden();
      time = time.add(const Duration(minutes: 6));
      lock.faces = b;
      auth.appReturned();
      expect(auth.relocked, isTrue); // at once, as before
      await Future<void>.delayed(Duration.zero);
      expectEnded();
    });

    test('a return on the unlock screen with a changed set ends it', () async {
      await startWithKept();
      expect(auth.status, AuthStatus.locked);
      auth.appHidden();
      lock.faces = b;
      auth.appReturned();
      await Future<void>.delayed(Duration.zero);
      expectEnded();
    });

    test('a Show with a changed set: no call, no prompt, signed out', () async {
      await signInWithPassword();
      lock.faces = b;
      final server = FakeMeServer();
      final reveal = RevealController(api: server.api, auth: auth);
      await reveal.toggle('bank_account');
      expect(server.reveals, isEmpty);
      expect(lock.asked, 0);
      expectEnded();
      reveal.dispose();
    });

    test('renewedIdTokenFor waits for a check under way', () async {
      await signInWithPassword();
      lock.faces = b;
      lock.faceHold = Completer<void>();
      final check = auth.confirmFace();
      await Future<void>.delayed(Duration.zero);
      final renewed = auth.renewedIdTokenFor(auth.user!.identity);
      lock.faceHold!.complete();
      await check;
      await expectLater(renewed, throwsA(isA<SignInChanged>()));
      expect(gateway.refreshes, 0);
    });

    test('the real lock: iPhone asks, Android does not', () async {
      final calls = <String>[];
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(
            const MethodChannel('com.naleko.peopleMobile/faces'),
            (call) async {
              calls.add(call.method);
              return 'c' * 64;
            },
          );
      addTearDown(() {
        debugDefaultTargetPlatformOverride = null;
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(
              const MethodChannel('com.naleko.peopleMobile/faces'),
              null,
            );
      });
      debugDefaultTargetPlatformOverride = TargetPlatform.android;
      expect(BiometricLock().readsFaces, isFalse);
      expect((await BiometricLock().faceSet()).kind, FaceSetKind.unreadable);
      expect(calls, isEmpty);
      debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
      final ios = BiometricLock();
      expect(ios.readsFaces, isTrue);
      final got = await ios.faceSet();
      expect(got.kind, FaceSetKind.set);
      expect(got.baseline, 'c' * 64);
      expect(calls, ['faceSet']);
    });
  });

  group('the store', () {
    setUp(() => FlutterSecureStorage.setMockInitialValues({}));

    test('B-6 faces are kept, read and removed with the session', () async {
      final kept = SecureSessionStore(mark: const _There());
      await kept.write(
        const SavedSession(
          username: 'u',
          refreshToken: 'r',
          faces: FakeLock.markA,
        ),
      );
      expect((await kept.read())!.faces, FakeLock.markA);
      await kept.clear();
      expect(await const FlutterSecureStorage().readAll(), isEmpty);
    });

    test('C-4 a session without faces reads as a session', () async {
      final kept = SecureSessionStore(mark: const _There());
      await kept.write(const SavedSession(username: 'u', refreshToken: 'r'));
      final read = await kept.read();
      expect(read!.refreshToken, 'r');
      expect(read.faces, isNull);
    });

    test(
      'C-5 the old baseline is gone before the new token is written',
      () async {
        final storage = _FailOnToken();
        final kept = SecureSessionStore(storage: storage, mark: const _There());
        await kept.write(
          const SavedSession(
            username: 'u',
            refreshToken: 'r',
            faces: FakeLock.markA,
          ),
        );
        storage.failToken = true;
        await expectLater(
          kept.write(const SavedSession(username: 'u', refreshToken: 'r2')),
          throwsStateError,
        );
        expect(await storage.read(key: 'naleko.session.faces'), isNull);
      },
    );

    test('C-5 a new token never sits beside an old baseline', () async {
      final kept = SecureSessionStore(mark: const _There());
      await kept.write(
        const SavedSession(
          username: 'u',
          refreshToken: 'r',
          faces: FakeLock.markA,
        ),
      );
      await kept.write(const SavedSession(username: 'u', refreshToken: 'r2'));
      expect((await kept.read())!.faces, isNull);
    });
  });

  group('the reader', () {
    test('C-7 no answer in time is "unreadable"', () async {
      final lock = BiometricLock(null, () => Completer<String?>().future, true);
      expect((await lock.faceSet()).kind, FaceSetKind.unreadable);
    }, timeout: const Timeout(Duration(seconds: 10)));

    test(
      'C-7 a fault, or an answer that is not a hash, is "unreadable"',
      () async {
        for (final said in <Future<String?> Function()>[
          () async => throw StateError('x'),
          () async => null,
          () async => 'abc',
          () async => 'A' * 64,
        ]) {
          final l = BiometricLock(null, said, true);
          expect((await l.faceSet()).kind, FaceSetKind.unreadable);
        }
      },
    );

    test('the three real answers are read as they are', () async {
      Future<FaceSet> ask(String said) =>
          BiometricLock(null, () async => said, true).faceSet();
      expect((await ask('none')).kind, FaceSetKind.none);
      expect((await ask('notNow')).kind, FaceSetKind.notNow);
      final set = await ask('c' * 64);
      expect(set.kind, FaceSetKind.set);
      expect(set.baseline, 'c' * 64);
    });

    test('a phone that cannot read faces never asks', () async {
      var asked = false;
      final l = BiometricLock(null, () async {
        asked = true;
        return 'none';
      }, false);
      expect((await l.faceSet()).kind, FaceSetKind.unreadable);
      expect(asked, isFalse);
    });
  });

  test('B-8 nothing in the app uses the lock without the check', () {
    final bad = <String>[];
    for (final f in Directory('lib').listSync(recursive: true)) {
      if (f is! File || !f.path.endsWith('.dart')) continue;
      if (f.path.endsWith('device/lock.dart')) continue;
      final lines = f.readAsLinesSync();
      for (var i = 0; i < lines.length; i++) {
        final l = lines[i];
        if (l.trimLeft().startsWith('//')) continue;
        if (RegExp(
          r'lock\.(unlock|confirm)\b',
          caseSensitive: false,
        ).hasMatch(l)) {
          final ok =
              f.path.endsWith('auth/auth_controller.dart') ||
              f.path.endsWith('me/reveal_controller.dart');
          if (!ok) bad.add('${f.path}:${i + 1}');
        }
      }
    }
    expect(bad, isEmpty);
    // The two that are allowed hand the prompt to the guard.
    final reveal = File('lib/me/reveal_controller.dart').readAsStringSync();
    expect(reveal.contains('auth.guardedFace('), isTrue);
    final alerts = File('lib/alerts/alerts_controller.dart').readAsStringSync();
    expect(alerts.contains('auth.confirmFace('), isTrue);
  });
}

class _There implements InstallMark {
  const _There();
  @override
  Future<bool> isSet() async => true;
  @override
  Future<void> set() async {}
}

class _SlowRefresh extends FakeGateway {
  _SlowRefresh(super.idToken);
  Completer<void>? gate;

  @override
  Future<AuthTokens> refresh(String username, String refreshToken) async {
    await gate?.future;
    return super.refresh(username, refreshToken);
  }
}

class _SlowSignIn extends FakeGateway {
  _SlowSignIn(super.idToken, this.gate);
  final Future<void> gate;

  @override
  Future<AuthTokens> signIn(String email, String password) async {
    await gate;
    return super.signIn(email, password);
  }
}

class _FailOnToken extends FlutterSecureStorage {
  _FailOnToken();
  bool failToken = false;
  final _data = <String, String>{};

  @override
  Future<void> write({
    required String key,
    required String? value,
    AppleOptions? iOptions,
    AndroidOptions? aOptions,
    LinuxOptions? lOptions,
    WebOptions? webOptions,
    AppleOptions? mOptions,
    WindowsOptions? wOptions,
  }) async {
    if (failToken && key == 'naleko.session.refresh') throw StateError('no');
    _data[key] = value!;
  }

  @override
  Future<String?> read({
    required String key,
    AppleOptions? iOptions,
    AndroidOptions? aOptions,
    LinuxOptions? lOptions,
    WebOptions? webOptions,
    AppleOptions? mOptions,
    WindowsOptions? wOptions,
  }) async => _data[key];

  @override
  Future<void> delete({
    required String key,
    AppleOptions? iOptions,
    AndroidOptions? aOptions,
    LinuxOptions? lOptions,
    WebOptions? webOptions,
    AppleOptions? mOptions,
    WindowsOptions? wOptions,
  }) async => _data.remove(key);
}
