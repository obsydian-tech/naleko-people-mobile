import 'dart:async';
import 'dart:convert';

import 'package:amazon_cognito_identity_dart_2/cognito.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:people_mobile/auth/auth_words.dart';
import 'package:people_mobile/auth/cognito_gateway.dart';

import 'fakes.dart';

/// Sign-in, renewal and the end of a sign-in through the real library, with a
/// fake web client (NH-522 security review).
void main() {
  late List<(String, Map<String, dynamic>)> calls;
  late CognitoUserPool pool;

  SrpCognitoGateway gateway(
    FutureOr<http.Response> Function(String op) answer, {
    Duration limit = const Duration(seconds: 30),
  }) {
    calls = [];
    final web = MockClient((request) async {
      final op = request.headers['X-Amz-Target']!.split('.').last;
      calls.add((op, jsonDecode(request.body) as Map<String, dynamic>));
      return answer(op);
    });
    pool = CognitoUserPool(
      'eu-west-1_x',
      'c',
      customClient: Client(region: 'eu-west-1', client: web),
    );
    return SrpCognitoGateway(
      userPoolId: 'eu-west-1_x',
      clientId: 'c',
      pool: pool,
      limit: limit,
    );
  }

  http.Response says(Object body) => http.Response(jsonEncode(body), 200);
  http.Response fails(String type) => http.Response(
    jsonEncode({'__type': type, 'message': 'm'}),
    400,
    headers: {'x-amzn-errortype': type},
  );

  final id = fakeIdToken(expires: DateTime.utc(2030));
  final tokens = {
    'AuthenticationResult': {
      'IdToken': id,
      'AccessToken': id,
      'RefreshToken': 'r1',
    },
  };
  final challenge = {
    'ChallengeName': 'PASSWORD_VERIFIER',
    'ChallengeParameters': {
      'USER_ID_FOR_SRP': 'person-1',
      'SRP_B': '5',
      'SALT': 'a1',
      'SECRET_BLOCK': base64Encode([1, 2, 3]),
    },
  };

  Matcher problem(SignInProblem p) =>
      throwsA(isA<SignInFailure>().having((e) => e.problem, 'problem', p));

  /// What the library still holds once the call is over.
  Future<List<Object?>> leftBehind(String name) async => [
    for (final what in ['idToken', 'accessToken', 'refreshToken'])
      await pool.storage.getItem(
        'CognitoIdentityServiceProvider.c.$name.$what',
      ),
    await pool.storage.getItem(pool.lastUserKey),
  ];

  test('the password is in nothing that is sent, and no token stays in the '
      'library', () async {
    final g = gateway(
      (op) => says(op == 'InitiateAuth' ? challenge : tokens),
    );
    final got = await g.signIn(' a@b.co ', 'My pass!word1');
    expect(got.refreshToken, 'r1');
    expect(got.username, 'person-1');
    expect(calls.map((c) => c.$1), ['InitiateAuth', 'RespondToAuthChallenge']);
    expect(calls.first.$2['AuthFlow'], 'USER_SRP_AUTH');
    expect(jsonEncode([for (final c in calls) c.$2]), isNot(contains('My pass')));
    expect(await leftBehind('person-1'), everyElement(isNull));
  });

  test('a renewal leaves no token in the library', () async {
    final g = gateway((_) => says(tokens));
    await g.refresh('person-1', 'r1');
    expect(await leftBehind('person-1'), everyElement(isNull));
  });

  test('an answer nobody can read is told, never let in', () async {
    for (final odd in [says({}), http.Response('<html>', 200)]) {
      final g = gateway((_) => odd);
      await expectLater(g.signIn('a@b.co', 'pw'), problem(SignInProblem.unknown));
      await expectLater(g.refresh('a', 'r1'), problem(SignInProblem.unknown));
    }
  });

  test('no answer at all ends as no connection', () async {
    final g = gateway(
      (_) => Completer<http.Response>().future,
      limit: const Duration(milliseconds: 20),
    );
    await expectLater(g.signIn('a@b.co', 'pw'), problem(SignInProblem.offline));
    await expectLater(g.refresh('a', 'r1'), problem(SignInProblem.offline));
    await g.revoke('r1'); // ends by itself
  });

  for (final code in [
    'NotAuthorizedException',
    'UserNotFoundException',
    'PasswordResetRequiredException',
    'UserNotConfirmedException',
  ]) {
    test('a renewal refused with $code ends the session', () async {
      final g = gateway((_) => fails(code));
      await expectLater(
        g.refresh('a', 'r1'),
        problem(SignInProblem.sessionEnded),
      );
    });
  }

  test('the end of a sign-in goes once, with that token and no password or '
      'name', () async {
    final g = gateway((_) => http.Response('', 200));
    await g.revoke('r1');
    expect(calls.single.$1, 'RevokeToken');
    expect(calls.single.$2, {'ClientId': 'c', 'Token': 'r1'});
  });

  test('a refused end never throws', () async {
    await gateway((_) => fails('UnsupportedOperationException')).revoke('r1');
    await gateway((_) => throw http.ClientException('offline')).revoke('r1');
  });
}
