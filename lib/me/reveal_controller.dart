import 'dart:async';

import 'package:flutter/widgets.dart';

import '../auth/auth_controller.dart';
import 'me_words.dart';
import 'my_details.dart';

/// Shows a hidden number only after face or fingerprint, one number per check
/// (NH-542, docs/YOUR-DETAILS.md). It lives as long as one open panel.
///
/// A number is shown only when, after the check passes and before the call, the
/// panel is still open, the app has not gone out of sight since the tap, the
/// unlock screen is not up and the same person is signed in. Every answer that
/// arrives later is dropped. The number is kept only here, in memory.
class RevealController extends ChangeNotifier with WidgetsBindingObserver {
  RevealController({
    required this.api,
    required this.auth,
    this.isOpen,
    this.hideAfter = const Duration(minutes: 2),
  }) : _email = auth.user?.email {
    WidgetsBinding.instance.addObserver(this);
    auth.addListener(_authChanged);
  }

  final MyDetailsApi api;
  final AuthController auth;
  final Duration hideAfter;

  /// False once the panel's route is no longer the active one (it is sliding
  /// shut), so nothing is asked for or drawn after the person closed it.
  final bool Function()? isOpen;
  final String? _email;

  final Map<String, Revealed> shown = {};
  final Map<String, Timer> _timers = {};

  /// The words under the numbers, or null.
  String? problem;

  /// A tap is under way; a second tap does nothing.
  bool busy = false;

  int _epoch = 0;
  bool _dead = false;

  bool _live(int mine) =>
      !_dead &&
      (isOpen?.call() ?? true) &&
      mine == _epoch &&
      auth.status == AuthStatus.signedIn &&
      auth.user?.email == _email &&
      !auth.relocked;

  Future<void> toggle(String field) async {
    if (_dead) return;
    if (shown.containsKey(field)) {
      _hide(field);
      notifyListeners();
      return;
    }
    if (busy) return;
    final mine = ++_epoch;
    busy = true;
    problem = null;
    notifyListeners();
    try {
      final lock = auth.lock;
      // No lock in this build: the number stays hidden. (HR's Check uses
      // `confirm()`, which says yes in a build with no lock; a Show must not.)
      final passed =
          lock.isOn &&
          await auth.guardedFace(
            () => lock.unlock(reason: meWords.prompt, carryOnAway: false),
          );
      if (!_live(mine)) return;
      if (!passed) {
        problem = meWords.stayHidden;
        return;
      }
      final got = await api.reveal(field);
      if (!_live(mine)) return;
      shown[field] = got;
      _timers[field]?.cancel();
      _timers[field] = Timer(hideAfter, () {
        if (_dead) return;
        _hide(field);
        notifyListeners();
      });
    } on NotOnRecord {
      if (_live(mine)) problem = meWords.missing;
    } on NoRecord catch (e) {
      if (_live(mine)) problem = e.words;
    } catch (_) {
      if (_live(mine)) problem = meWords.offline;
    } finally {
      if (!_dead && mine == _epoch) {
        busy = false;
        notifyListeners();
      }
    }
  }

  void _hide(String field) {
    shown.remove(field);
    _timers.remove(field)?.cancel();
  }

  /// Everything goes, and any tap or answer still on its way is dropped.
  void _end() {
    _epoch++;
    busy = false;
    problem = null;
    for (final t in _timers.values) {
      t.cancel();
    }
    _timers.clear();
    shown.clear();
  }

  void _authChanged() {
    if (auth.status != AuthStatus.signedIn ||
        auth.user?.email != _email ||
        auth.relocked) {
      _end();
      notifyListeners();
    }
  }

  /// "Out of sight", not "inactive": the face prompt itself makes the app
  /// inactive.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.hidden ||
        state == AppLifecycleState.paused ||
        state == AppLifecycleState.detached) {
      _end();
      notifyListeners();
    }
  }

  @override
  void dispose() {
    _dead = true;
    _end();
    auth.removeListener(_authChanged);
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }
}
