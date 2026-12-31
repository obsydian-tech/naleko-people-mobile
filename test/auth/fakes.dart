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
}) {
  String part(Map<String, dynamic> m) =>
      base64Url.encode(utf8.encode(jsonEncode(m))).replaceAll('=', '');
  return '${part({'alg': 'none'})}.${part({'email': email, 'cognito:groups': groups, 'tenant_id': ?tenantId, 'given_name': ?firstName, 'family_name': ?lastName, 'exp': expires.millisecondsSinceEpoch ~/ 1000})}.sig';
}

class FakeGateway implements CognitoGateway {
  FakeGateway(this.idToken);

  String idToken;
  SignInProblem? signInFails;
  SignInProblem? refreshFails;
  int signIns = 0;
  int refreshes = 0;
  String? lastPassword;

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
  FakeLock({this.opens = true});

  bool opens;
  int asked = 0;

  /// Set to hold the check open.
  Future<bool>? answer;

  @override
  bool get isOn => true;

  @override
  Future<bool> unlock() async {
    asked++;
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
