import 'dart:async';

import 'package:flutter/foundation.dart';

import '../device/lock.dart';
import 'auth_words.dart';
import 'cognito_gateway.dart';
import 'session_store.dart';
import 'signed_in_user.dart';

/// `locked`: a kept session waits for face or fingerprint (NH-523).
enum AuthStatus { starting, locked, signedOut, signedIn }

/// Who is signed in, and the one place that renews the session.
class AuthController extends ChangeNotifier {
  AuthController({
    required this.gateway,
    required this.store,
    required this.lock,
    DateTime Function()? clock,
  }) : _clock = clock ?? DateTime.now;

  final CognitoGateway gateway;
  final SessionStore store;
  final DeviceLock lock;
  final DateTime Function() _clock;

  static const _renewMargin = Duration(minutes: 1);

  AuthStatus _status = AuthStatus.starting;
  SignedInUser? _user;
  SignInProblem? _problem;
  bool _busy = false;
  SavedSession? _locked;
  bool _checking = false;
  bool _relocked = false;
  DateTime? _leftAt;

  /// Away too long while a sign-in or unlock was still finishing.
  bool _stale = false;

  /// Time away from the app after which the check is asked again.
  static const relockAfter = Duration(minutes: 5);
  AuthTokens? _tokens;
  Future<AuthTokens?>? _renewing;

  /// Counts every sign-in and every end of a session, so a late answer for a
  /// person who has gone is dropped (as the web does, NH-412).
  int _epoch = 0;

  AuthStatus get status => _status;
  SignedInUser? get user => _user;
  SignInProblem? get problem => _problem;
  bool get busy => _busy;

  /// True while face or fingerprint is being checked and the session opens.
  bool get checking => _checking;

  /// True when a signed-in person was away too long and must pass the check
  /// again. They stay where they were underneath.
  bool get relocked => _relocked;

  /// The app went out of sight.
  void appHidden() {
    if (lock.isOn) _leftAt ??= _clock();
  }

  /// The app is coming back to the front.
  void appReturned() {
    final left = _leftAt;
    _leftAt = null;
    if (left == null) return;
    final away = _clock().difference(left);
    // A negative time means the phone's clock was moved back: ask.
    if (away < relockAfter && !away.isNegative) return;
    if (_status == AuthStatus.signedIn) {
      if (_relocked) return;
      _relocked = true;
      notifyListeners();
    } else if (_busy || _checking) {
      _stale = true;
    }
  }

  /// Picks up a session kept from an earlier start of the app.
  Future<void> restore() async {
    final SavedSession? saved;
    try {
      saved = await store.read();
    } catch (_) {
      // The secure store could not be read (for example a restored backup).
      await _end(null);
      return;
    }
    if (saved == null) {
      _set(AuthStatus.signedOut, null, null);
      return;
    }
    // Face or fingerprint first; the kept token is not used until it passes.
    if (lock.isOn) {
      _locked = saved;
      _set(AuthStatus.locked, null, null);
      return;
    }
    await _resume(saved);
  }

  /// Asks for face or fingerprint and opens the kept session. A failed check
  /// shows the password screen; the session stays for the next start.
  Future<void> unlock() async {
    final saved = _locked;
    if ((saved == null && !_relocked) || _checking) return;
    _checking = true;
    notifyListeners();
    final epoch = _epoch;
    try {
      final unlocked = await lock.unlock();
      if (epoch != _epoch) return;
      if (!unlocked) {
        await _end(null, keepSaved: true);
        return;
      }
      // This pass is new, however long the prompt waited.
      _stale = false;
      if (_relocked) {
        _relocked = false;
        return;
      }
      await _resume(saved!);
    } finally {
      _checking = false;
      notifyListeners();
    }
  }

  /// "Use password" on the locked screen.
  Future<void> usePassword() async {
    if ((_locked == null && !_relocked) || _checking) return;
    await _end(null, keepSaved: true);
  }

  Future<void> _resume(SavedSession saved) async {
    final epoch = _epoch;
    try {
      final tokens = await gateway.refresh(saved.username, saved.refreshToken);
      if (epoch != _epoch) return;
      await _accept(tokens, epoch);
    } on SignInFailure catch (e) {
      if (epoch != _epoch) return;
      // Only a refused token clears the saved session; no connection or a busy server keeps it for a retry.
      await _end(e.problem, keepSaved: e.problem != SignInProblem.sessionEnded);
    }
  }

  /// The phone's clock, so a screen counts time the same way the tests do.
  DateTime get now => _clock();

  /// How long a call to the sign-in service may take before the person is
  /// told there is no connection. The library has no limit of its own.
  static const resetTimeout = Duration(seconds: 20);

  /// Asks for a code. Null means "step 2 may open": every answer but no
  /// connection and too many tries looks the same, so no one learns who has
  /// an account (NH-538).
  Future<ResetProblem?> requestReset(String email) async {
    final ResetProblem? problem;
    try {
      problem = await gateway
          .requestReset(email)
          .timeout(resetTimeout, onTimeout: () => ResetProblem.offline);
    } catch (_) {
      return ResetProblem.offline;
    }
    if (problem == ResetProblem.offline || problem == ResetProblem.tooMany) {
      return problem;
    }
    return null;
  }

  /// Sets the new password. On success the session kept on this phone is
  /// removed, even when the answer comes after the screen gave up waiting.
  Future<ResetProblem?> confirmReset(
    String email,
    String code,
    String newPassword,
  ) {
    final done = gateway.confirmReset(email, code, newPassword).then((p) async {
      if (p == null && _tokens == null) await _clearQuietly();
      return p;
    });
    return done
        .timeout(resetTimeout, onTimeout: () => ResetProblem.offline)
        .catchError((_) => ResetProblem.other);
  }

  /// Forgets an old sign-in problem, such as after a password was reset.
  void clearProblem() {
    if (_problem == null) return;
    _problem = null;
    notifyListeners();
  }

  Future<void> signIn(String email, String password) async {
    if (_busy) return;
    if (!looksLikeEmail(email)) {
      _fail(SignInProblem.badEmail);
      return;
    }
    if (password.isEmpty) {
      _fail(SignInProblem.noPassword);
      return;
    }
    _busy = true;
    _problem = null;
    notifyListeners();
    final epoch = ++_epoch;
    try {
      final tokens = await gateway.signIn(email, password);
      await _accept(tokens, epoch);
    } on SignInFailure catch (e) {
      await _end(e.problem, keepSaved: true);
    } finally {
      _busy = false;
      notifyListeners();
    }
  }

  /// Ends the session here. The saved token is removed from the phone.
  Future<void> signOut() => _end(null);

  /// The ID token for the server, renewed first when it is about to run out.
  /// Null when nobody is signed in or the session ran out (the person is then
  /// signed out with [SignInProblem.sessionEnded]).
  Future<String?> idToken() async {
    final tokens = _tokens;
    final user = _user;
    if (tokens == null || user == null) return null;
    if (!user.expiresWithin(_renewMargin, _clock())) return tokens.idToken;
    final renewed = await (_renewing ??= _renew(tokens, _epoch).whenComplete(
      () {
        _renewing = null;
      },
    ));
    return renewed?.idToken;
  }

  Future<AuthTokens?> _renew(AuthTokens old, int epoch) async {
    try {
      final fresh = await gateway.refresh(old.username, old.refreshToken);
      if (epoch != _epoch) return null;
      await _accept(fresh, epoch);
      return epoch == _epoch && _tokens == fresh ? fresh : null;
    } on SignInFailure catch (e) {
      if (epoch != _epoch) return null;
      // Only a real refusal ends the session. No connection, a busy server or
      // a server fault keep the person signed in; the next request tries again.
      if (e.problem != SignInProblem.sessionEnded) return null;
      await _end(SignInProblem.sessionEnded);
      return null;
    }
  }

  Future<void> _accept(AuthTokens tokens, int epoch) async {
    final SignedInUser user;
    try {
      user = SignedInUser.fromIdToken(tokens.idToken);
    } on TokenException {
      await _end(SignInProblem.unknown);
      return;
    }
    // The server names one company in the token. No company (none, or more
    // than one) or no home for this role yet: refuse, keep nothing.
    if (user.tenantId == null || user.role == null) {
      await _end(SignInProblem.noAccess);
      return;
    }
    try {
      await store.write(
        SavedSession(
          username: tokens.username,
          refreshToken: tokens.refreshToken,
        ),
      );
    } catch (_) {
      await _end(SignInProblem.unknown);
      return;
    }
    // Someone signed out or in while the write ran: drop this answer.
    if (epoch != _epoch) {
      if (_tokens == null) await _clearQuietly();
      return;
    }
    _tokens = tokens;
    _locked = null;
    if (_stale) {
      _stale = false;
      _relocked = true;
    }
    _set(AuthStatus.signedIn, user, null);
  }

  Future<void> _clearQuietly() async {
    try {
      await store.clear();
    } catch (_) {}
  }

  Future<void> _end(SignInProblem? problem, {bool keepSaved = false}) async {
    _epoch++;
    _tokens = null;
    _locked = null;
    _relocked = false;
    _stale = false;
    _leftAt = null;
    if (!keepSaved) await _clearQuietly();
    _set(AuthStatus.signedOut, null, problem);
  }

  void _fail(SignInProblem problem) {
    _problem = problem;
    notifyListeners();
  }

  void _set(AuthStatus status, SignedInUser? user, SignInProblem? problem) {
    _status = status;
    _user = user;
    _problem = problem;
    notifyListeners();
  }

  static bool looksLikeEmail(String value) =>
      RegExp(r'^[^\s@]+@[^\s@.]+(\.[^\s@.]+)+$').hasMatch(value.trim());
}
