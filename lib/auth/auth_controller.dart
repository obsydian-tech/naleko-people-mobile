import 'dart:async';

import 'package:flutter/foundation.dart';

import '../device/lock.dart';
import 'auth_words.dart';
import 'cognito_gateway.dart';
import 'session_store.dart';
import 'signed_in_user.dart';

/// `locked`: a kept session waits for face or fingerprint (NH-523).
enum AuthStatus { starting, locked, signedOut, signedIn }

/// What the phone-alert clean-up needs after Sign out, kept in memory only
/// (NH-529, 4.3): the sign-in's own tokens, so the server can be told this
/// phone is no longer this person's even though the session is already gone.
class SignOutCopy {
  const SignOutCopy(this.tokens);

  final AuthTokens tokens;
}

/// A call that began for one sign-in was about to leave the phone under
/// another: the person, the company or a right changed, or the person went
/// (NH-554, A-23). It is never sent.
class SignInChanged implements Exception {
  const SignInChanged();

  @override
  String toString() => 'SignInChanged';
}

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

  /// Set by the alerts: told, before the session is cleared, that the person
  /// pressed Sign out. Only the Sign out button calls it (NH-529, D-529.4).
  /// What it gives back ends when the clean-up has finished with the copy.
  FutureOr<void> Function(SignOutCopy copy)? onSigningOut;

  /// The id of the alert tap that is waiting, if any. While one waits, the
  /// unlock screen starts the face check by itself (NH-529, 5.3).
  String? get waitingAlertId => _waitingAlertId;
  String? _waitingAlertId;
  bool _alertWaits = false;

  /// True while a known alert tap waits, with or without an id.
  bool get alertWaits => _alertWaits;

  void alertWaiting({required bool waits, String? id}) {
    if (_alertWaits == waits && _waitingAlertId == id) return;
    _alertWaits = waits;
    _waitingAlertId = waits ? id : null;
    notifyListeners();
  }

  /// A face check that passed for one alert tap: it opens that one document,
  /// once, for a minute (NH-529, 5.3). Ended when the app is really out of
  /// sight and when the session ends.
  static const passLasts = Duration(seconds: 60);
  ({String id, DateTime at})? _pass;

  void grantPass(String? id) {
    if (id == null) return;
    _pass = (id: id, at: _clock());
  }

  bool hasPassFor(String? id) {
    final pass = _pass;
    if (pass == null || id == null || pass.id != id) return false;
    final age = _clock().difference(pass.at);
    // A negative time means the phone's clock was moved back: over.
    return !age.isNegative && age <= passLasts;
  }

  /// The alert tap's attempt is over, whatever happened: its pass goes.
  void clearPass() => _pass = null;

  /// Face or fingerprint before an ID opens: the pass of an alert tap for
  /// this very document, once, or else a fresh check as always.
  Future<bool> confirmFace({String? documentId}) {
    if (hasPassFor(documentId)) {
      _pass = null;
      return Future.value(true);
    }
    _pass = null;
    return lock.confirm();
  }

  /// The app went out of sight.
  void appHidden() {
    // Only a real leave ends a pass; the face prompt itself is "inactive".
    _pass = null;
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
      // It also counts as the check for the alert tap that is waiting.
      if (_alertWaits) grantPass(_waitingAlertId);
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

  /// Ends the session here and on the server. The saved token is removed from
  /// the phone at once; the server is told behind it, so the sign-in screen
  /// never waits.
  Future<void> signOut() {
    final tokens = _tokens;
    if (tokens != null) {
      final cleanUp = onSigningOut?.call(SignOutCopy(tokens));
      unawaited(_revokeAfter(cleanUp, tokens.refreshToken));
    }
    return _end(null);
  }

  /// The alerts' clean-up may still renew this sign-in once, to tell the
  /// server to stop alerts on this phone. So the token is ended after it.
  Future<void> _revokeAfter(FutureOr<void> cleanUp, String refreshToken) async {
    try {
      await cleanUp;
    } catch (_) {}
    await gateway.revoke(refreshToken);
  }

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

  /// The ID token for a call that began for the sign-in named [identity]
  /// ([SignedInUser.identity]). If that is no longer the sign-in, now or once
  /// a renewal has finished, nothing is given and the call stops with
  /// [SignInChanged] before any request is made. Giving "no token" instead
  /// would let the request go out without one.
  Future<String?> idTokenFor(String identity) async {
    if (_user?.identity != identity) throw const SignInChanged();
    final epoch = _epoch;
    final token = await idToken();
    if (_epoch != epoch || _user?.identity != identity) {
      throw const SignInChanged();
    }
    return token;
  }

  /// Like [idTokenFor], but the session is renewed first even when the token
  /// has time left: for one server that said 401 (NH-547). Null when renewing
  /// did not work.
  Future<String?> renewedIdTokenFor(String identity) async {
    if (_user?.identity != identity) throw const SignInChanged();
    final epoch = _epoch;
    final tokens = _tokens;
    if (tokens == null) return null;
    final renewed = await (_renewing ??= _renew(tokens, _epoch).whenComplete(
      () {
        _renewing = null;
      },
    ));
    if (_epoch != epoch || _user?.identity != identity) {
      throw const SignInChanged();
    }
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
    // than one) or no role at all: refuse, keep nothing.
    if (user.tenantId == null || !user.rights.hasRole) {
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
    _pass = null;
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
