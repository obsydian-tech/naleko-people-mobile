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
  bool _returnedWhileBusy = false;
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

  /// The phone's face set when this sign-in was made with a password, carried
  /// with every renewal unchanged (NH-559). Null when the phone cannot tell.
  String? _faces;

  /// A face-set check that is running; calls for the session wait for it.
  Future<void>? _faceChecking;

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
    return guardedFace(lock.confirm);
  }

  /// Runs a face or fingerprint prompt with the face-set check on both sides
  /// of it (NH-559, C-1): before it, and again after it passes, so a face added
  /// while the prompt waited does not count. False when the check failed, the
  /// face set changed (the sign-in is then ended) or the phone cannot say
  /// right now. Every use of the lock goes through here.
  Future<bool> guardedFace(Future<bool> Function() prompt) async {
    final epoch = _epoch;
    if (await _faceSetOutcome(epoch) == _Faces.changed) return false;
    if (epoch != _epoch) return false;
    final passed = await prompt();
    if (!passed || epoch != _epoch) return false;
    return await _faceSetOutcome(epoch) == _Faces.same && epoch == _epoch;
  }

  /// Compares the phone's face set with the one saved at sign-in. Ends the
  /// sign-in itself when it changed or cannot be trusted; "not now" ends
  /// nothing. Without a face-set reader (Android, web) it is always the same.
  Future<_Faces> _faceSetOutcome(int epoch) async {
    if (!lock.readsFaces) return _Faces.same;
    final running = _faceChecking;
    if (running != null) await running;
    if (epoch != _epoch) return _Faces.changed;
    final done = Completer<void>();
    _faceChecking = done.future;
    _Faces outcome;
    try {
      final baseline = _faces;
      final FaceSet now = await lock.faceSet();
      if (epoch != _epoch) {
        // Someone else ended or replaced this sign-in while we asked.
        outcome = _Faces.changed;
      } else if (now.kind == FaceSetKind.notNow) {
        outcome = _Faces.notNow;
      } else if (baseline == null || now.baseline != baseline) {
        outcome = _Faces.changed;
        await _endForFaces(epoch);
      } else {
        outcome = _Faces.same;
      }
    } catch (_) {
      outcome = _Faces.changed;
      await _endForFaces(epoch);
    } finally {
      done.complete();
      if (identical(_faceChecking, done.future)) _faceChecking = null;
    }
    return outcome;
  }

  /// The face set changed: the saved sign-in goes from the phone and is ended
  /// on the server (NH-559, D-559.6). Alerts are left on, as after "Use
  /// password". The token is copied before the session is emptied.
  Future<void> _endForFaces(int epoch) async {
    if (epoch != _epoch) return;
    final token = _tokens?.refreshToken ?? _locked?.refreshToken;
    await _end(SignInProblem.facesChanged);
    if (token != null) unawaited(gateway.revoke(token));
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
    if (_busy) _returnedWhileBusy = true;
    final away = _clock().difference(left);
    // A negative time means the phone's clock was moved back: ask.
    final askAgain = away >= relockAfter || away.isNegative;
    if (askAgain) {
      if (_status == AuthStatus.signedIn) {
        if (!_relocked) {
          _relocked = true;
          notifyListeners();
        }
      } else if (_busy || _checking) {
        _stale = true;
      }
    }
    // Whoever had the phone meanwhile may have added a face (NH-559, C-3):
    // only a kept or open sign-in is looked at, never a signed-out screen or
    // a sign-in that is under way.
    if ((_status == AuthStatus.signedIn || _status == AuthStatus.locked) &&
        lock.readsFaces &&
        !_busy) {
      unawaited(_checkAfterReturn());
    }
  }

  Future<void> _checkAfterReturn() async {
    final epoch = _epoch;
    final outcome = await _faceSetOutcome(epoch);
    if (outcome == _Faces.notNow &&
        epoch == _epoch &&
        _status == AuthStatus.signedIn &&
        !_relocked) {
      // Cannot tell now: the face check is asked again before anything opens.
      _relocked = true;
      notifyListeners();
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
      _faces = saved.faces;
      if (lock.readsFaces) {
        // Before the unlock screen: a changed face set ends the kept sign-in
        // without the token ever being used (NH-559).
        final epoch = _epoch;
        if (await _faceSetOutcome(epoch) == _Faces.changed) return;
        if (epoch != _epoch) return;
      }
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
      final unlocked = await guardedFace(lock.unlock);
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
      await _accept(tokens, epoch, faces: saved.faces);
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
    _returnedWhileBusy = false;
    _problem = null;
    notifyListeners();
    final epoch = ++_epoch;
    try {
      final String? before = lock.readsFaces
          ? (await lock.faceSet()).baseline
          : null;
      final tokens = await gateway.signIn(email, password);
      // The phone's face set at this password sign-in is the one the saved
      // sign-in is tied to (NH-559). Taken here and nowhere else.
      final String? after = lock.readsFaces
          ? (await lock.faceSet()).baseline
          : null;
      final faces = before == after ? after : null;
      await _accept(tokens, epoch, faces: faces);
      // A trip away while the password was sent is checked now; another one
      // during that check is checked too.
      while (_returnedWhileBusy && _status == AuthStatus.signedIn) {
        _returnedWhileBusy = false;
        await _checkAfterReturn();
      }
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
    final checking = _faceChecking;
    if (checking != null) await checking;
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
    final checking = _faceChecking;
    if (checking != null) await checking;
    if (_epoch != epoch) throw const SignInChanged();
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
      await _accept(fresh, epoch, faces: _faces);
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

  Future<void> _accept(AuthTokens tokens, int epoch, {String? faces}) async {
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
      if (lock.readsFaces && faces == null) {
        // The phone could not tell which faces are set up: nothing is kept,
        // and the first check ends this sign-in (NH-559, C-5).
        await store.clear();
      } else {
        await store.write(
          SavedSession(
            username: tokens.username,
            refreshToken: tokens.refreshToken,
            faces: faces,
          ),
        );
      }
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
    _faces = faces;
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
    _faces = null;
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

/// What the face-set check found (NH-559).
enum _Faces { same, changed, notNow }
