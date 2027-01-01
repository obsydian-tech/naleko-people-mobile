import 'dart:async';

import 'package:material_ui/material_ui.dart';

import 'api/api_client.dart';
import 'auth/auth_controller.dart';
import 'auth/session_store.dart';

/// What the server said about the company's colour.
sealed class ColourAnswer {
  const ColourAnswer();
}

/// A valid colour: exactly six of 0-9A-F.
class ColourIs extends ColourAnswer {
  const ColourIs(this.hex);
  final String hex;
}

/// The company has none, or the saved one is not exactly six of 0-9A-F.
class ColourNone extends ColourAnswer {
  const ColourNone();
}

/// No answer worth using (no connection, 401, 403, 404, 500, unreadable body).
class ColourFailed extends ColourAnswer {
  const ColourFailed();
}

typedef ColourFetch = Future<ColourAnswer> Function();

final _hex = RegExp(r'^[0-9A-F]{6}$');

/// Reads `GET /v1/company`. The company comes from the sign-in, never sent.
/// Only `colour.light.header` counts; the rest is for the web's surfaces.
ColourFetch fetchCompanyColour(ApiClient client) => () async {
  try {
    final body = await client.getJson('/v1/company');
    final colour = body['colour'];
    final light = colour is Map ? colour['light'] : null;
    final header = light is Map ? light['header'] : null;
    return header is String && _hex.hasMatch(header)
        ? ColourIs(header)
        : const ColourNone();
  } catch (_) {
    return const ColourFailed();
  }
};

/// The company's own colour on the phone (NH-552). Nothing waits for it and
/// nothing is shown about it: purple stays until a colour is known.
class CompanyColour extends ChangeNotifier {
  CompanyColour({
    required this.auth,
    required this.store,
    required this.fetch,
    DateTime Function()? clock,
  }) : _clock = clock ?? DateTime.now {
    _wasSignedIn = auth.status == AuthStatus.signedIn;
    auth.addListener(_onAuth);
    unawaited(_loadKept());
    if (_wasSignedIn) unawaited(_read());
  }

  final AuthController auth;
  final SessionStore store;
  final ColourFetch fetch;
  final DateTime Function() _clock;

  /// Read again on return to the app after this long since the last answer.
  static const refreshAfter = Duration(hours: 1);

  Color? _kept;
  String? _keptTenant;
  bool _opened = false;
  bool _wasSignedIn = false;
  bool _retry = false;
  int? _readingEpoch;
  DateTime? _lastGood;

  /// Counts every end of a sign-in, so a late answer for someone who has gone
  /// is dropped.
  int _epoch = 0;
  int _saving = 0;

  /// The company colour to show now, or null for Naleko purple.
  Color? get colour {
    if (!_opened) return null;
    switch (auth.status) {
      case AuthStatus.locked:
      case AuthStatus.signedIn:
        return _kept;
      case AuthStatus.starting:
      case AuthStatus.signedOut:
        return null;
    }
  }

  /// The opening circles have finished their movement.
  void opened() {
    if (_opened) return;
    _opened = true;
    notifyListeners();
  }

  /// The app is back at the front.
  void appReturned() {
    if (auth.status != AuthStatus.signedIn) return;
    final last = _lastGood;
    final old = last == null || _clock().difference(last) > refreshAfter;
    if (_retry || old) unawaited(_read());
  }

  /// What the phone holds now: after the opening, and after a sign-out or
  /// "Use password" (the first has nothing left, the second keeps it).
  Future<void> _loadKept() async {
    final epoch = _epoch;
    KeptColour? kept;
    try {
      kept = await store.readColour();
    } catch (_) {
      // Not readable: purple.
    }
    // A newer read starts at each sign-out; a change to locked or signed in
    // while this one waited does not make it stale.
    if (epoch != _epoch && auth.status == AuthStatus.signedOut) return;
    if (kept != null && _hex.hasMatch(kept.hex)) {
      _kept ??= _fromHex(kept.hex);
      _keptTenant ??= kept.tenantId;
    } else if (auth.status != AuthStatus.signedIn) {
      _kept = null;
      _keptTenant = null;
    }
    _checkTenant();
    notifyListeners();
  }

  /// Who, which company and which rights the colour on show is for.
  String? _identity;

  void _onAuth() {
    final signedIn = auth.status == AuthStatus.signedIn;
    final identity = signedIn ? auth.user?.identity : null;
    // Another company or other rights while signed in (NH-554, A-22): a read
    // still on its way for the first is dropped, and the new one is read.
    if (signedIn &&
        _wasSignedIn &&
        _identity != null &&
        identity != null &&
        identity != _identity) {
      _epoch++;
      _lastGood = null;
      _retry = false;
      _readingEpoch = null;
      // A kept colour of another company goes at once; rights alone keep it.
      _checkTenant();
      _identity = identity;
      _wasSignedIn = true;
      notifyListeners();
      unawaited(_read());
      return;
    }
    _identity = identity;
    if (!signedIn) {
      _epoch++;
      _lastGood = null;
      _retry = false;
      if (auth.status == AuthStatus.signedOut) {
        _kept = null;
        _keptTenant = null;
        unawaited(_loadKept());
      }
    }
    if (signedIn) {
      _checkTenant();
      if (!_wasSignedIn) unawaited(_read());
    }
    _wasSignedIn = signedIn;
    notifyListeners();
  }

  /// A kept colour that is not this person's company goes at once, before any
  /// read, so a failed read cannot leave it for the next opening.
  void _checkTenant() {
    final tenant = auth.user?.tenantId;
    if (tenant == null || _keptTenant == null || _keptTenant == tenant) return;
    _kept = null;
    _keptTenant = null;
    unawaited(_forget());
  }

  Future<void> _forget() async {
    try {
      await store.clearColour();
    } catch (_) {}
  }

  Future<void> _read() async {
    final user = auth.user;
    if (user == null || user.tenantId == null) return;
    final tenant = user.tenantId!;
    final epoch = _epoch;
    if (_readingEpoch == epoch) return;
    _readingEpoch = epoch;
    try {
      final answer = await fetch();
      if (epoch != _epoch || auth.status != AuthStatus.signedIn) return;
      switch (answer) {
        case ColourFailed():
          // Change nothing; try again at the next return to the app.
          _retry = true;
        case ColourNone():
          _retry = false;
          _lastGood = _clock();
          _kept = null;
          _keptTenant = null;
          notifyListeners();
          await _forget();
        case ColourIs(:final hex):
          _retry = false;
          _lastGood = _clock();
          _kept = _fromHex(hex);
          _keptTenant = tenant;
          notifyListeners();
          final saving = ++_saving;
          try {
            await store.writeColour(KeptColour(hex: hex, tenantId: tenant));
          } catch (_) {}
          // Someone signed out or in while it was being saved: remove it.
          if (epoch != _epoch || saving != _saving) await _forget();
      }
    } finally {
      if (_readingEpoch == epoch) _readingEpoch = null;
    }
  }

  static Color _fromHex(String hex) =>
      Color(0xFF000000 | int.parse(hex, radix: 16));

  @override
  void dispose() {
    auth.removeListener(_onAuth);
    super.dispose();
  }
}
