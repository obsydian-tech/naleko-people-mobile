import 'dart:async';
import 'dart:convert';

import 'package:people_mobile/auth/auth_words.dart';
import 'package:people_mobile/auth/cognito_gateway.dart';
import 'package:people_mobile/device/lock.dart';

/// A token with the given claims. Not signed: the app only reads it.
String fakeIdToken({
  String email = 'test@example.com',
  List<String> groups = const ['employee'],
  String? tenantId = 'ten_aaaaaaaaaaaaaaaaaaaaaaaaaa',
  required DateTime expires,
  String? firstName,
  String? lastName,
  bool paused = false,
}) {
  String part(Map<String, dynamic> m) =>
      base64Url.encode(utf8.encode(jsonEncode(m))).replaceAll('=', '');
  return '${part({'alg': 'none'})}.${part({'email': email, 'cognito:groups': groups, 'tenant_id': ?tenantId, 'given_name': ?firstName, 'family_name': ?lastName, 'company_paused': ?(paused ? 'true' : null), 'exp': expires.millisecondsSinceEpoch ~/ 1000})}.sig';
}

class FakeGateway implements CognitoGateway {
  FakeGateway(this.idToken);

  String idToken;
  SignInProblem? signInFails;
  SignInProblem? refreshFails;
  int signIns = 0;
  int refreshes = 0;
  String? lastPassword;

  // Password reset (NH-538).
  ResetProblem? requestFails;
  ResetProblem? confirmFails;
  int requests = 0;
  int confirms = 0;
  String? lastResetEmail;
  String? lastCode;
  String? lastNewPassword;

  /// Set to make a call wait; completing it answers the call.
  Completer<ResetProblem?>? requestHold;
  Completer<ResetProblem?>? confirmHold;

  /// Refresh tokens ended on the server, in order.
  final revoked = <String>[];

  @override
  Future<void> revoke(String refreshToken) async => revoked.add(refreshToken);

  @override
  Future<ResetProblem?> requestReset(String email) async {
    requests++;
    lastResetEmail = email;
    if (requestHold != null) return requestHold!.future;
    return requestFails;
  }

  @override
  Future<ResetProblem?> confirmReset(
    String email,
    String code,
    String newPassword,
  ) async {
    confirms++;
    lastResetEmail = email;
    lastCode = code;
    lastNewPassword = newPassword;
    if (confirmHold != null) return confirmHold!.future;
    return confirmFails;
  }

  @override
  Future<AuthTokens> signIn(String email, String password) async {
    signIns++;
    lastPassword = password;
    if (signInFails != null) throw SignInFailure(signInFails!);
    return AuthTokens(idToken: idToken, refreshToken: 'r1', username: email);
  }

  @override
  Future<AuthTokens> refresh(String username, String refreshToken) async {
    refreshes++;
    if (refreshFails != null) throw SignInFailure(refreshFails!);
    return AuthTokens(
      idToken: idToken,
      refreshToken: refreshToken,
      username: username,
    );
  }
}

class FakeLock implements DeviceLock {
  FakeLock({this.opens = true, this.readsFaces = false});

  bool opens;

  /// NH-559: an iPhone says which faces are set up; other phones do not.
  @override
  bool readsFaces;

  /// What the phone says the face set is now. Readings in [faceQueue] are
  /// given first, one per question, then this one.
  FaceSet faces = const FaceSet(FaceSetKind.set, markA);
  final faceQueue = <FaceSet>[];
  int faceReads = 0;

  /// Runs at each question, before the answer (to change things mid-check).
  void Function()? onFaceRead;

  /// Set to hold the question open.
  Completer<void>? faceHold;

  /// Two face sets to use in tests: the one at sign-in, and another.
  static const markA =
      'aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa';
  static const markB =
      'bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb';

  @override
  Future<FaceSet> faceSet() async {
    faceReads++;
    onFaceRead?.call();
    final hold = faceHold;
    if (hold != null) await hold.future;
    if (faceQueue.isNotEmpty) return faceQueue.removeAt(0);
    return faces;
  }

  int asked = 0;
  String? lastReason;
  bool? lastCarryOn;

  /// Set to hold the check open.
  Future<bool>? answer;

  @override
  bool get isOn => true;

  @override
  Future<bool> unlock({String? reason, bool carryOnAway = true}) async {
    asked++;
    lastReason = reason;
    lastCarryOn = carryOnAway;
    return answer ?? opens;
  }

  /// Before an ID opens (NH-526): counted apart from opening the app.
  int confirmed = 0;
  bool confirmOpens = true;

  @override
  Future<bool> confirm() async {
    confirmed++;
    return confirmOpens;
  }
}
