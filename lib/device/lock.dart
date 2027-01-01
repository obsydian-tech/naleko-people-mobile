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

  /// A fresh check before something private is opened, such as an ID document
  /// (NH-526). Always asked, whether or not [isOn]. Face or fingerprint only;
  /// the phone's passcode does not count, so a phone with none set up cannot
  /// open an ID. Never throws. The web build has nothing to ask and says yes.
  Future<bool> confirm();
}

/// No lock: the web build (used for development) and tests.
class NoLock implements DeviceLock {
  const NoLock();

  @override
  bool get isOn => false;

  @override
  Future<bool> unlock({String? reason, bool carryOnAway = true}) async => true;

  @override
  Future<bool> confirm() async => true;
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
  // The phone's passcode does not count to open the app: the fallback is the
  // password.
  Future<bool> unlock({String? reason, bool carryOnAway = true}) =>
      _ask(reason ?? BiometricLock.reason, carryOnAway: carryOnAway);

  @override
  // Also face or fingerprint only: "The ID does not open without face or
  // fingerprint again" (Iggie, 31 December).
  Future<bool> confirm() => _ask(BiometricLock.reason);

  Future<bool> _ask(String reason, {bool carryOnAway = true}) async {
    try {
      return await _auth.authenticate(
        localizedReason: reason,
        biometricOnly: true,
        // A call or a glance at another app does not count as failing.
        persistAcrossBackgrounding: carryOnAway,
      );
    } catch (_) {
      return false;
    }
  }
}
