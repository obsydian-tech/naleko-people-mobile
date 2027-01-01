import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:people_mobile/auth/auth_controller.dart';
import 'package:people_mobile/auth/auth_words.dart';
import 'package:people_mobile/auth/cognito_gateway.dart';
import 'package:people_mobile/auth/session_store.dart';
import 'package:people_mobile/device/lock.dart';
import 'package:people_mobile/auth/signed_in_user.dart';

import 'fakes.dart';

void main() {
  raceTests();
  final now = DateTime.utc(2027, 1, 1, 12);
  String token({
    List<String> groups = const ['employee'],
    String? tenant = 'ten_x',
    Duration life = const Duration(hours: 1),
  }) => fakeIdToken(groups: groups, tenantId: tenant, expires: now.add(life));

  AuthController make(FakeGateway g, MemorySessionStore s) => AuthController(
    gateway: g,
    store: s,
    clock: () => now,
    lock: const NoLock(),
  );

  test('an employee signs in and lands as employee; only the refresh token is kept', () async {
    final store = MemorySessionStore();
    final auth = make(FakeGateway(token()), store);
    await auth.signIn('test@example.com', 'pw');
    expect(auth.status, AuthStatus.signedIn);
    expect(auth.user!.role, AppRole.employee);
    expect(store.saved!.refreshToken, 'r1');
  });

  test('HR staff land as HR', () async {
    final auth = make(
      FakeGateway(token(groups: ['hr_staff', 'admin'])),
      MemorySessionStore(),
    );
    await auth.signIn('hr@example.com', 'pw');
    expect(auth.user!.role, AppRole.hr);
  });

  test('sign out clears the saved session', () async {
    final store = MemorySessionStore();
    final auth = make(FakeGateway(token()), store);
    await auth.signIn('test@example.com', 'pw');
    await auth.signOut();
    expect(auth.status, AuthStatus.signedOut);
    expect(store.saved, isNull);
    expect(await auth.idToken(), isNull);
  });

  test('sign out ends the sign-in on the server, after the clean-up', () async {
    final g = FakeGateway(token());
    final auth = make(g, MemorySessionStore());
    final cleanUp = Completer<void>();
    auth.onSigningOut = (_) => cleanUp.future;
    await auth.signIn('test@example.com', 'pw');
    await auth.signOut();
    expect(auth.status, AuthStatus.signedOut, reason: 'never waits');
    await Future<void>.delayed(Duration.zero);
    expect(g.revoked, isEmpty, reason: 'the clean-up may still renew it');
    cleanUp.complete();
    await Future<void>.delayed(Duration.zero);
    expect(g.revoked, ['r1']);
  });

  test('a clean-up that fails does not stop the end on the server', () async {
    final g = FakeGateway(token());
    final auth = make(g, MemorySessionStore());
    auth.onSigningOut = (_) => Future<void>.error(Exception('no'));
    await auth.signIn('test@example.com', 'pw');
    await auth.signOut();
    await Future<void>.delayed(Duration.zero);
    expect(g.revoked, ['r1']);
  });

  test('"Use password" keeps the sign-in: nothing is ended', () async {
    final g = FakeGateway(token());
    final store = MemorySessionStore()
      ..saved = const SavedSession(username: 'u', refreshToken: 'r0');
    final auth = AuthController(
      gateway: g,
      store: store,
      clock: () => now,
      lock: FakeLock(),
    );
    await auth.restore();
    await auth.usePassword();
    await Future<void>.delayed(Duration.zero);
    expect(g.revoked, isEmpty);
    expect(store.saved, isNotNull);
  });

  for (final p in [
    SignInProblem.wrong,
    SignInProblem.setPassword,
    SignInProblem.offline,
    SignInProblem.tooMany,
    SignInProblem.secondStep,
  ]) {
    test('shows $p and stays signed out', () async {
      final g = FakeGateway(token())..signInFails = p;
      final store = MemorySessionStore();
      final auth = make(g, store);
      await auth.signIn('test@example.com', 'pw');
      expect(auth.status, AuthStatus.signedOut);
      expect(auth.problem, p);
      expect(store.saved, isNull);
    });
  }

  test('empty or bad entries are caught before any request', () async {
    final g = FakeGateway(token());
    final auth = make(g, MemorySessionStore());
    await auth.signIn('nope', 'pw');
    expect(auth.problem, SignInProblem.badEmail);
    await auth.signIn('a@b.co', '');
    expect(auth.problem, SignInProblem.noPassword);
    expect(g.signIns, 0);
  });

  test(
    'a person with no single company is refused and nothing is kept',
    () async {
      final store = MemorySessionStore();
      final auth = make(FakeGateway(token(tenant: null)), store);
      await auth.signIn('two@example.com', 'pw');
      expect(auth.status, AuthStatus.signedOut);
      expect(auth.problem, SignInProblem.noAccess);
      expect(store.saved, isNull);
    },
  );

  test('a role this app has no home for is refused', () async {
    final auth = make(
      FakeGateway(token(groups: ['guest'])),
      MemorySessionStore(),
    );
    await auth.signIn('m@example.com', 'pw');
    expect(auth.problem, SignInProblem.noAccess);
  });

  test('restore signs a saved session back in', () async {
    final store = MemorySessionStore()
      ..saved = const SavedSession(username: 'u', refreshToken: 'r0');
    final g = FakeGateway(token());
    final auth = make(g, store);
    await auth.restore();
    expect(auth.status, AuthStatus.signedIn);
    expect(g.refreshes, 1);
  });

  test('restore with nothing saved goes to sign-in', () async {
    final auth = make(FakeGateway(token()), MemorySessionStore());
    await auth.restore();
    expect(auth.status, AuthStatus.signedOut);
    expect(auth.problem, isNull);
  });

  test('restore with a run-out session says so and clears it', () async {
    final store = MemorySessionStore()
      ..saved = const SavedSession(username: 'u', refreshToken: 'r0');
    final g = FakeGateway(token())..refreshFails = SignInProblem.sessionEnded;
    final auth = make(g, store);
    await auth.restore();
    expect(auth.problem, SignInProblem.sessionEnded);
    expect(store.saved, isNull);
  });

  test(
    'restore with no connection keeps the saved session for a retry',
    () async {
      final store = MemorySessionStore()
        ..saved = const SavedSession(username: 'u', refreshToken: 'r0');
      final g = FakeGateway(token())..refreshFails = SignInProblem.offline;
      final auth = make(g, store);
      await auth.restore();
      expect(auth.problem, SignInProblem.offline);
      expect(store.saved, isNotNull);
    },
  );

  test('a token about to expire is renewed; a fresh one is not', () async {
    final g = FakeGateway(token(life: const Duration(seconds: 30)));
    final auth = make(g, MemorySessionStore());
    await auth.signIn('test@example.com', 'pw');
    g.idToken = token();
    expect(await auth.idToken(), g.idToken);
    expect(g.refreshes, 1);
    await auth.idToken();
    expect(g.refreshes, 1);
  });

  test('two requests at once renew once', () async {
    final g = FakeGateway(token(life: const Duration(seconds: 30)));
    final auth = make(g, MemorySessionStore());
    await auth.signIn('test@example.com', 'pw');
    await Future.wait([auth.idToken(), auth.idToken()]);
    expect(g.refreshes, 1);
  });

  test(
    'a session that ran out signs the person out with a clear message',
    () async {
      final store = MemorySessionStore();
      final g = FakeGateway(token(life: const Duration(seconds: 30)));
      final auth = make(g, store);
      await auth.signIn('test@example.com', 'pw');
      g.refreshFails = SignInProblem.sessionEnded;
      expect(await auth.idToken(), isNull);
      expect(auth.status, AuthStatus.signedOut);
      expect(auth.problem, SignInProblem.sessionEnded);
      expect(store.saved, isNull);
    },
  );

  test('no connection while renewing keeps the person signed in', () async {
    final g = FakeGateway(token(life: const Duration(seconds: 30)));
    final auth = make(g, MemorySessionStore());
    await auth.signIn('test@example.com', 'pw');
    g.refreshFails = SignInProblem.offline;
    expect(await auth.idToken(), isNull);
    expect(auth.status, AuthStatus.signedIn);
  });
}

class _ThrowingStore implements SessionStore {
  @override
  Future<SavedSession?> read() async => throw Exception('Failed to unwrap key');
  @override
  Future<void> write(SavedSession s) async => throw Exception('no');
  @override
  Future<void> clear() async => throw Exception('no');
  @override
  Future<KeptColour?> readColour() async => null;
  @override
  Future<void> writeColour(KeptColour c) async => throw Exception('no');
  @override
  Future<void> clearColour() async => throw Exception('no');
}

void raceTests() {
  final now = DateTime.utc(2027, 1, 1, 12);
  String tok(Duration life) => fakeIdToken(expires: now.add(life));

  test('a store that cannot be read ends at sign-in, not a spinner', () async {
    final auth = AuthController(
      gateway: FakeGateway(tok(const Duration(hours: 1))),
      store: _ThrowingStore(),
      clock: () => now,
      lock: const NoLock(),
    );
    await auth.restore();
    expect(auth.status, AuthStatus.signedOut);
  });

  test('a store that cannot be written refuses the sign-in', () async {
    final auth = AuthController(
      gateway: FakeGateway(tok(const Duration(hours: 1))),
      store: _ThrowingStore(),
      clock: () => now,
      lock: const NoLock(),
    );
    await auth.signIn('a@b.co', 'pw');
    expect(auth.status, AuthStatus.signedOut);
  });

  for (final p in [
    SignInProblem.tooMany,
    SignInProblem.unknown,
    SignInProblem.offline,
  ]) {
    test('renewal answered with $p keeps the person signed in', () async {
      final g = FakeGateway(tok(const Duration(seconds: 30)));
      final store = MemorySessionStore();
      final auth = AuthController(
        gateway: g,
        store: store,
        clock: () => now,
        lock: const NoLock(),
      );
      await auth.signIn('a@b.co', 'pw');
      g.refreshFails = p;
      await auth.idToken();
      expect(auth.status, AuthStatus.signedIn);
      expect(store.saved, isNotNull);
    });
  }

  for (final p in [SignInProblem.tooMany, SignInProblem.unknown]) {
    test('start answered with $p keeps the saved session', () async {
      final store = MemorySessionStore()
        ..saved = const SavedSession(username: 'u', refreshToken: 'r0');
      final g = FakeGateway(tok(const Duration(hours: 1)))..refreshFails = p;
      final auth = AuthController(
        gateway: g,
        store: store,
        clock: () => now,
        lock: const NoLock(),
      );
      await auth.restore();
      expect(auth.status, AuthStatus.signedOut);
      expect(store.saved, isNotNull);
    });
  }

  test('signing out while a renewal runs is not undone', () async {
    final g = _SlowGateway(tok(const Duration(seconds: 30)));
    final store = MemorySessionStore();
    final auth = AuthController(
      gateway: g,
      store: store,
      clock: () => now,
      lock: const NoLock(),
    );
    await auth.signIn('a@b.co', 'pw');
    final pending = auth.idToken();
    await Future<void>.delayed(Duration.zero);
    await auth.signOut();
    g.release.complete();
    expect(await pending, isNull);
    expect(auth.status, AuthStatus.signedOut);
    expect(store.saved, isNull);
  });

  test(
    'a late renewal for the first person does not replace the next person',
    () async {
      final g = _SlowGateway(tok(const Duration(seconds: 30)));
      final store = MemorySessionStore();
      final auth = AuthController(
        gateway: g,
        store: store,
        clock: () => now,
        lock: const NoLock(),
      );
      await auth.signIn('a@b.co', 'pw');
      final pending = auth.idToken();
      await Future<void>.delayed(Duration.zero);
      await auth.signOut();
      g.slow = false;
      g.idToken = fakeIdToken(
        email: 'b@b.co',
        expires: now.add(const Duration(hours: 1)),
      );
      await auth.signIn('b@b.co', 'pw');
      g.release.complete();
      await pending;
      expect(auth.user!.email, 'b@b.co');
      expect(store.saved!.username, 'b@b.co');
    },
  );
}

class _SlowGateway extends FakeGateway {
  _SlowGateway(super.idToken);
  bool slow = true;
  final release = Completer<void>();

  @override
  Future<AuthTokens> refresh(String username, String refreshToken) async {
    if (slow) await release.future;
    return super.refresh(username, refreshToken);
  }
}
