import 'package:local_auth/local_auth.dart';

/// The lock on this phone in front of a kept session (NH-523). It only guards
/// the app on the phone; the server still checks every request.
abstract class DeviceLock {
  /// False when there is nothing to ask (the web build).
  bool get isOn;

  /// True when the kept session may be opened. Never throws.
  Future<bool> unlock();
}

/// No lock: the web build (used for development) and tests.
class NoLock implements DeviceLock {
  const NoLock();

  @override
  bool get isOn => false;

  @override
  Future<bool> unlock() async => true;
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
  Future<bool> unlock() async {
    try {
      return await _auth.authenticate(
        localizedReason: reason,
        // The phone's passcode does not count: the fallback is the password.
        biometricOnly: true,
        // A call or a glance at another app does not count as failing.
        persistAcrossBackgrounding: true,
      );
    } catch (_) {
      return false;
    }
  }
}
