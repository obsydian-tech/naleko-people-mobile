import 'package:local_auth/local_auth.dart';

/// The lock on this phone in front of a kept session (NH-523). It only guards
/// the app on the phone; the server still checks every request.
abstract class DeviceLock {
  /// False when there is nothing to ask (the web build).
  bool get isOn;

  /// True when the kept session may be opened. Never throws.
  ///
  /// [reason] is the phone's own prompt text. [carryOnAway] false ends the
  /// check when the app goes out of sight, so a Show cannot finish long after
  /// the tap (NH-542). Face or fingerprint only, in every case.
  Future<bool> unlock({String? reason, bool carryOnAway = true});
}

/// No lock: the web build (used for development) and tests.
class NoLock implements DeviceLock {
  const NoLock();

  @override
  bool get isOn => false;

  @override
  Future<bool> unlock({String? reason, bool carryOnAway = true}) async => true;
}

/// Face or fingerprint. Anything else (cancelled, too many tries, none set up,
/// not allowed) is false, so the person signs in with their password.
class BiometricLock implements DeviceLock {
  BiometricLock([LocalAuthentication? auth])
    : _auth = auth ?? LocalAuthentication();

  final LocalAuthentication _auth;

  static const reason = 'Open Naleko People';

  @override
  bool get isOn => true;

  @override
  Future<bool> unlock({String? reason, bool carryOnAway = true}) async {
    try {
      return await _auth.authenticate(
        localizedReason: reason ?? BiometricLock.reason,
        // The phone's passcode does not count: the fallback is the password.
        biometricOnly: true,
        // A call or a glance at another app does not count as failing.
        persistAcrossBackgrounding: carryOnAway,
      );
    } catch (_) {
      return false;
    }
  }
}
