import 'dart:async';

import 'package:flutter/widgets.dart';

import '../api/api_client.dart';
import '../auth/auth_controller.dart';
import '../auth/signed_in_user.dart';
import 'alert_kinds.dart';
import 'alert_phone.dart';
import 'alert_screens.dart';
import 'alert_taps.dart';
import 'phones_api.dart';
import 'protected_work.dart';

/// Whether the 10 second clean-up window has closed.
class _Window {
  bool over = false;
}

/// Builds the phone routes' client for one sign-in token.
typedef PhonesApiFor = PhonesApi Function(TokenProvider token);

/// Everything the phone does about alerts (NH-529): asks once, tells the
/// server which phone to send to, stops when the person signs out, and opens
/// the right screen when an alert is tapped. The rules live here, in Dart,
/// where tests run; Swift only passes things on.
class AlertsController extends ChangeNotifier with WidgetsBindingObserver {
  AlertsController({
    required this.auth,
    required this.phone,
    required this.apiFor,
    DateTime Function()? clock,
    this.requestTimeout = const Duration(seconds: 10),
    this.registerWait = const Duration(seconds: 4),
    this.cleanUpWindow = const Duration(seconds: 10),
  }) : _clock = clock ?? DateTime.now,
       taps = AlertTaps(clock: clock) {
    auth.addListener(_onAuth);
    auth.onSigningOut = _signingOut;
    work.addListener(_tryRun);
    if (phone.supported) {
      WidgetsBinding.instance.addObserver(this);
      _subs
        ..add(phone.taps.listen(_tapped))
        ..add(phone.newTokens.listen((_) => _newToken()))
        ..add(phone.arrived.listen((_) => _screens?.refreshHome()));
    }
    _wasSignedIn = auth.status == AuthStatus.signedIn;
  }

  final AuthController auth;
  final AlertPhone phone;
  final PhonesApiFor apiFor;
  final DateTime Function() _clock;
  final Duration requestTimeout;
  final Duration registerWait;
  final Duration cleanUpWindow;

  final AlertTaps taps;
  final ProtectedWork work = ProtectedWork();
  final _subs = <StreamSubscription<Object?>>[];

  AlertPermission _permission = AlertPermission.notAsked;
  AlertPermission get permission => _permission;

  /// "Alerts are off": only when the iPhone says plainly "denied".
  bool get showOffRow => phone.supported && _permission == AlertPermission.off;

  /// The face check is being asked in the open app: "Checking it's you".
  bool get checking => _checking;
  bool _checking = false;

  bool _wasSignedIn = false;
  bool _wasReady = false;

  /// Counts every session start and end, so a late answer for a person who
  /// has gone is dropped.
  int _epoch = 0;

  PhoneToken? _phoneToken;
  String? _registered;
  bool _stopped = false;
  bool _retry = false;
  bool _force = false;

  /// A remove got no answer: register once more on the next return to the
  /// front, even if the last register was a 200.
  bool _recheck = false;
  bool _again = false;
  bool _asking = false;
  Future<void>? _flight;
  Completer<void>? _cleaning;

  // The tap.
  AlertScreens? _screens;
  bool _played = false;
  bool _resumed = true;
  bool _tapRunning = false;

  bool get _signedIn => auth.status == AuthStatus.signedIn;
  bool get _ready => _signedIn && !auth.relocked && !auth.checking;

  /// Reads what the phone already knows: its permission and any tap that came
  /// before Dart was ready.
  Future<void> start() async {
    if (!phone.supported) return;
    await refreshStatus();
    final early = await phone.takeTaps();
    for (final r in early) {
      _tapped(r);
    }
  }

  @override
  void dispose() {
    auth.removeListener(_onAuth);
    if (auth.onSigningOut == _signingOut) auth.onSigningOut = null;
    work.removeListener(_tryRun);
    work.dispose();
    for (final s in _subs) {
      s.cancel();
    }
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  // ------------------------------------------------------------ permission

  Future<void> refreshStatus() async {
    if (!phone.supported) return;
    final now = await phone.status();
    if (now == _permission) return;
    _permission = now;
    notifyListeners();
    if (now == AlertPermission.on) unawaited(registerIfReady());
  }

  /// The iPhone's own question, once: only when it has never asked, with
  /// nothing waiting. The caller says nothing is open on top. No screen of our
  /// own comes first (D-529.2).
  Future<void> askOnce() async {
    if (!phone.supported || _asking || taps.waiting != null) return;
    _asking = true;
    try {
      await refreshStatus();
      if (_permission != AlertPermission.notAsked) return;
      final answer = await phone.ask();
      _permission = answer;
      notifyListeners();
      if (answer == AlertPermission.on) unawaited(registerIfReady());
    } finally {
      _asking = false;
    }
  }

  Future<void> openSettings() => phone.openSettings();

  // -------------------------------------------------------------- register

  Future<void> registerIfReady({bool force = false}) {
    if (force) _force = true;
    if (!phone.supported || !_ready || _stopped) return Future.value();
    if (_flight != null) {
      _again = true;
      return _flight!;
    }
    return _flight = _register().whenComplete(() => _flight = null);
  }

  Future<void> _register() async {
    do {
      _again = false;
      final cleaning = _cleaning;
      if (cleaning != null) await cleaning.future;
      if (!_ready || _stopped || _permission != AlertPermission.on) return;
      final epoch = _epoch;
      PhoneToken? got;
      try {
        got = await phone.token().timeout(requestTimeout);
      } catch (_) {
        got = null;
      }
      if (epoch != _epoch) {
        // A new session: start over, unless nobody is signed in now.
        if (!_ready) return;
        _again = true;
        continue;
      }
      if (got == null) {
        _retry = true;
        return;
      }
      // Held in memory only: never stored, logged or shown.
      _phoneToken = got;
      if (_registered == got.token && !_force) return;
      final id = await auth.idToken();
      if (epoch != _epoch) {
        // A new session: start over, unless nobody is signed in now.
        if (!_ready) return;
        _again = true;
        continue;
      }
      if (id == null) {
        _retry = true;
        return;
      }
      _force = false;
      try {
        await apiFor(() async => id)
            .register(got.token, got.service)
            .timeout(requestTimeout);
        if (epoch != _epoch) {
          if (!_ready) return;
          _again = true;
          continue;
        }
        _registered = got.token;
        _retry = false;
      } on ApiException catch (e) {
        if (epoch != _epoch) {
          if (!_ready) return;
          _again = true;
          continue;
        }
        if (e.statusCode == 409 || e.statusCode == 400 || e.statusCode == 403) {
          // A newer sign-in holds the phone, or the server will not take it:
          // stop for this session, say nothing.
          _stopped = true;
          return;
        }
        _retry = true;
        return;
      } catch (_) {
        if (epoch != _epoch) {
          if (!_ready) return;
          _again = true;
          continue;
        }
        _retry = true;
        return;
      }
    } while (_again);
  }

  void _newToken() {
    _again = true;
    unawaited(registerIfReady());
  }

  // --------------------------------------------------------------- session

  void _onAuth() {
    final signedIn = _signedIn;
    if (signedIn != _wasSignedIn) {
      _epoch++;
      _registered = null;
      _stopped = false;
      _retry = false;
      _wasSignedIn = signedIn;
      // A waiting tap is not dropped here: a face check that did not pass
      // ends the session too, and the tap then opens after the password. Only
      // the Sign out button drops it (_signingOut).
    }
    final ready = _ready;
    // The lock fell (or the session went) after the tap arrived: how the
    // person comes back decides, not how the app was when the tap came.
    if (!ready) {
      final w = taps.waiting;
      if (w != null) w.checkInApp = false;
    }
    if (ready && !_wasReady) unawaited(_sessionOpened());
    _wasReady = ready;
    _tryRun();
  }

  Future<void> _sessionOpened() async {
    await refreshStatus();
    await registerIfReady();
  }

  /// The person pressed Sign out (4.3). Nothing here may make the sign-in
  /// screen wait: the phone is stopped at once and the server told behind it.
  /// The answer ends when the clean-up is over, after 10 seconds at most.
  Future<void> _signingOut(SignOutCopy copy) {
    if (!phone.supported) return Future.value();
    final token = _phoneToken?.token;
    taps.drop();
    _syncWaiting();
    unawaited(phone.stop());
    unawaited(phone.clearShown());
    _epoch++;
    _registered = null;
    _stopped = false;
    _retry = false;
    final done = Completer<void>();
    _cleaning = done;
    unawaited(_cleanUp(copy, token, done));
    return done.future;
  }

  Future<void> _cleanUp(
    SignOutCopy copy,
    String? tokenBefore,
    Completer<void> done,
  ) async {
    var answered = false;
    final window = _Window();
    try {
      await _removeBehind(copy, tokenBefore, window).timeout(
        cleanUpWindow,
        onTimeout: () {
          window.over = true;
          throw TimeoutException('clean-up');
        },
      );
      answered = true;
    } catch (_) {
      answered = false;
    } finally {
      if (_phoneToken?.token == tokenBefore || tokenBefore == null) {
        _phoneToken = null;
      }
      // No answer: register once more when the app next comes to the front,
      // even after a 200, because the late remove may have taken a new row.
      if (!answered) _recheck = true;
      done.complete();
      if (identical(_cleaning, done)) _cleaning = null;
    }
  }

  Future<void> _removeBehind(
    SignOutCopy copy,
    String? tokenBefore,
    _Window window,
  ) async {
    // A register still under way finishes first, for at most a few seconds.
    final flight = _flight;
    if (flight != null) {
      try {
        await flight.timeout(registerWait);
      } catch (_) {}
    }
    final token = _phoneToken?.token ?? tokenBefore;
    // No phone token in memory: nothing to remove.
    if (token == null) return;
    var id = copy.tokens.idToken;
    final expired = SignedInUser.fromIdToken(id)
        .expiresWithin(const Duration(minutes: 1), _clock());
    if (expired) {
      // Renewed once, without touching the app's session or storage.
      final fresh = await auth.gateway.refresh(
        copy.tokens.username,
        copy.tokens.refreshToken,
      );
      id = fresh.idToken;
    }
    // The window may have closed while the renewal took its time: a remove now
    // could take the row of the person who signed in since.
    if (window.over) throw TimeoutException('clean-up');
    await apiFor(() async => id).remove(token);
  }

  // ------------------------------------------------------------- lifecycle

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _resumed = state == AppLifecycleState.resumed;
    if (_resumed) {
      unawaited(_cameBack());
      _tryRun();
    }
  }

  Future<void> _cameBack() async {
    await refreshStatus();
    // The extra register is kept (as _force) until one really goes out, also
    // when the app comes back locked and registers after the unlock.
    if (_recheck) {
      _recheck = false;
      _force = true;
    }
    if (_retry || _force) await registerIfReady();
  }

  // ------------------------------------------------------------------ taps

  void attach(AlertScreens screens) {
    _screens = screens;
    // Attached while Home is being built: try after, never inside the build.
    scheduleMicrotask(_tryRun);
  }

  void detach(AlertScreens screens) {
    if (identical(_screens, screens)) _screens = null;
  }

  /// The opening has played: a tap may open something now.
  void openingPlayed() {
    _played = true;
    _tryRun();
  }

  void _tapped(AlertResponse response) {
    final inApp = _ready;
    if (taps.receive(response, checkInApp: inApp)) {
      _syncWaiting();
      _tryRun();
    }
  }

  void _syncWaiting() {
    final w = taps.waiting;
    auth.alertWaiting(waits: w != null, id: w?.id);
  }

  void _tryRun() {
    _syncWaiting();
    if (_tapRunning || taps.waiting == null) return;
    if (!_played || !_ready || !_resumed || work.busy) return;
    if (_screens == null) return;
    unawaited(_run());
  }

  Future<void> _run() async {
    _tapRunning = true;
    final epoch = _epoch;
    var handedOver = false;
    try {
      final tap = taps.take();
      _syncWaiting();
      final screens = _screens;
      final user = auth.user;
      if (tap == null || screens == null || user == null) return;
      // The other role's alert, or an id that is missing or odd: Home.
      if (tap.kind.role != user.role || tap.id == null) {
        screens.goHome();
        return;
      }
      final id = tap.id!;
      // That very screen is open already: it stays, and no check is asked.
      if (screens.isAlreadyOpen(tap.kind.opens, id)) return;
      // HR's ID asks nothing more here (NH-566): opening the app and coming
      // back after 5 minutes already asked. The employee's new photo still asks.
      if (tap.checkInApp &&
          tap.kind.opens != AlertOpens.idToCheck &&
          !auth.hasPassFor(id)) {
        _checking = true;
        notifyListeners();
        bool passed;
        try {
          passed = await auth.lock.confirm();
        } finally {
          _checking = false;
          notifyListeners();
        }
        if (epoch != _epoch || !_ready) return;
        if (!passed) {
          screens.goHome();
          if (user.role == AppRole.hr) screens.stayClosed();
          return;
        }
        auth.grantPass(id);
      }
      screens.goHome();
      // HR's screen ends the pass itself when its attempt ends; it opens the
      // panel without holding this up, so a second alert can be taken while
      // the first ID is on screen.
      handedOver = tap.kind.opens == AlertOpens.idToCheck;
      await screens.open(tap.kind.opens, id);
    } finally {
      if (!handedOver) auth.clearPass();
      _tapRunning = false;
      // A newer tap may have come while this one ran.
      scheduleMicrotask(_tryRun);
    }
  }
}
