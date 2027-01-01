import 'alert_kinds.dart';
import 'alert_phone.dart';

/// One tap on an alert that Dart accepted, waiting to open something.
class AlertTap {
  AlertTap({
    required this.kind,
    required this.id,
    required this.at,
    required this.checkInApp,
  });

  final AlertKind kind;

  /// The id the alert carries, or null when it was missing or odd: the tap
  /// then opens Home and nothing else.
  final String? id;
  final DateTime at;

  /// The app was open and unlocked when the tap arrived, so the face check is
  /// asked in the app. Otherwise the unlock screen asks it, or a password was
  /// used and the ordinary Check asks later.
  /// Decided again when the tap runs: the lock falling after the tap arrived
  /// turns it off (a password is then how the person came back).
  bool checkInApp;
}

/// Decides which taps count and keeps the one that waits (NH-529, 5.1 and 5.2).
/// Swift hands over every response as it came; the choosing is here, where
/// tests run.
class AlertTaps {
  AlertTaps({DateTime Function()? clock, this.kinds = alertKinds})
    : _clock = clock ?? DateTime.now;

  final DateTime Function() _clock;
  final List<AlertKind> kinds;

  /// A waiting tap is given up after this long.
  static const waitsFor = Duration(minutes: 15);

  static final _idShape = RegExp(r'^[A-Za-z0-9_-]{1,100}$');

  AlertTap? _waiting;

  /// Kept after the tap was handed on: the second copy may come later.
  String? _lastAlertId;

  /// The waiting tap, if it is still fresh.
  AlertTap? get waiting {
    final w = _waiting;
    if (w == null) return null;
    final age = _clock().difference(w.at);
    // A negative time means the phone's clock was moved back: over.
    if (age.isNegative || age > waitsFor) {
      _waiting = null;
      return null;
    }
    return w;
  }

  /// Returns true when the response counted as a tap for a known kind.
  bool receive(AlertResponse response, {required bool checkInApp}) {
    // Only the normal tap counts, not a swipe away.
    if (response.action != 'default') return false;
    final alertId = response.alertId;
    if (alertId != null && alertId == _lastAlertId) return false;
    final kindWord = response.data['kind'];
    if (kindWord is! String) return false;
    final kind = alertKindFor(kindWord, kinds);
    if (kind == null) return false;
    _lastAlertId = alertId ?? _lastAlertId;
    final raw = response.data[kind.idName];
    final id = raw is String && _idShape.hasMatch(raw) ? raw : null;
    _waiting = AlertTap(
      kind: kind,
      id: id,
      at: _clock(),
      checkInApp: checkInApp,
    );
    return true;
  }

  /// Hands the waiting tap on and forgets it: a tap is tried once.
  AlertTap? take() {
    final w = waiting;
    _waiting = null;
    return w;
  }

  void drop() => _waiting = null;
}
