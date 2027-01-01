import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:local_auth/local_auth.dart';

/// What the phone says about the faces and fingerprints set up on it (NH-559).
/// Only the phone's own change marker, hashed; never a face or a fingerprint.
enum FaceSetKind {
  /// Something is set up; [FaceSet.mark] tells which set (64 hex characters).
  set,

  /// Nothing is set up, or the phone has no passcode.
  none,

  /// The phone cannot say right now: too many tries, Face ID off for the app.
  /// Nothing is ended because of it, and nothing opens.
  notNow,

  /// A fault, no answer in time, or a build that cannot ask.
  unreadable,
}

class FaceSet {
  const FaceSet(this.kind, [this.mark]);

  const FaceSet.none() : this(FaceSetKind.none);
  const FaceSet.notNow() : this(FaceSetKind.notNow);
  const FaceSet.unreadable() : this(FaceSetKind.unreadable);

  final FaceSetKind kind;
  final String? mark;

  /// What is saved with a sign-in and compared later. Null when there is
  /// nothing trustworthy to save.
  String? get baseline => switch (kind) {
    FaceSetKind.set => mark,
    FaceSetKind.none => 'none',
    _ => null,
  };
}

/// The lock on this phone in front of a kept session (NH-523). It only guards
/// the app on the phone; the server still checks every request.
abstract class DeviceLock {
  /// False when there is nothing to ask (the web build).
  bool get isOn;

  /// True only on an iPhone: the phone can say which faces are set up
  /// (NH-559). When false, no face-set check is made anywhere.
  bool get readsFaces;

  /// The faces and fingerprints set up now. Never throws; answers within a few
  /// seconds.
  Future<FaceSet> faceSet();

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
  bool get readsFaces => false;

  @override
  Future<FaceSet> faceSet() async => const FaceSet.unreadable();

  @override
  Future<bool> unlock({String? reason, bool carryOnAway = true}) async => true;

  @override
  Future<bool> confirm() async => true;
}

/// Face or fingerprint. Anything else (cancelled, too many tries, none set up,
/// not allowed) is false, so the person signs in with their password.
class BiometricLock implements DeviceLock {
  BiometricLock([
    LocalAuthentication? auth,
    Future<String?> Function()? faceReader,
    bool? readsFaces,
  ]) : _auth = auth ?? LocalAuthentication(),
       _faceReader = faceReader ?? _askThePhone,
       readsFaces =
           readsFaces ??
           (!kIsWeb && defaultTargetPlatform == TargetPlatform.iOS);

  final LocalAuthentication _auth;
  final Future<String?> Function() _faceReader;

  static const _channel = MethodChannel('com.naleko.peopleMobile/faces');

  /// How long the phone has to answer before the answer is "unreadable".
  static const faceAnswerLimit = Duration(seconds: 3);

  static Future<String?> _askThePhone() =>
      _channel.invokeMethod<String>('faceSet');

  @override
  final bool readsFaces;

  @override
  Future<FaceSet> faceSet() async {
    if (!readsFaces) return const FaceSet.unreadable();
    try {
      final said = await _faceReader().timeout(faceAnswerLimit);
      if (said == 'none') return const FaceSet.none();
      if (said == 'notNow') return const FaceSet.notNow();
      if (said != null && RegExp(r'^[0-9a-f]{64}$').hasMatch(said)) {
        return FaceSet(FaceSetKind.set, said);
      }
      return const FaceSet.unreadable();
    } catch (_) {
      return const FaceSet.unreadable();
    }
  }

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
