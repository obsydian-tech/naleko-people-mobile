import 'dart:convert';

import 'package:amazon_cognito_identity_dart_2/cognito.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:people_mobile/auth/auth_words.dart';
import 'package:people_mobile/auth/cognito_gateway.dart';

/// The real library with a fake web client, so the true error names are tested
/// (NH-538 AC-3 to AC-5).
void main() {
  late List<(String, Map<String, dynamic>)> calls;

  SrpCognitoGateway gateway(http.Response Function(String op) answer) {
    calls = [];
    final web = MockClient((request) async {
      final op = request.headers['X-Amz-Target']!.split('.').last;
      calls.add((op, jsonDecode(request.body) as Map<String, dynamic>));
      return answer(op);
    });
    return SrpCognitoGateway(
      userPoolId: 'eu-west-1_x',
      clientId: 'c',
      pool: CognitoUserPool(
        'eu-west-1_x',
        'c',
        customClient: Client(region: 'eu-west-1', client: web),
      ),
    );
  }

  http.Response fails(
    String type, [
    String message = 'The service said this',
  ]) => http.Response(
    jsonEncode({'__type': type, 'message': message}),
    400,
    headers: {'x-amzn-errortype': type},
  );

  final ok = http.Response('{}', 200);

  test('a code is asked for once, with the trimmed email', () async {
    final g = gateway((_) => ok);
    expect(await g.requestReset('  zodwa@example.com '), isNull);
    expect(calls.length, 1);
    expect(calls.single.$1, 'ForgotPassword');
    expect(calls.single.$2['Username'], 'zodwa@example.com');
  });

  test('the new password goes exactly as typed, once', () async {
    final g = gateway((_) => ok);
    expect(
      await g.confirmReset('zodwa@example.com', '123456', 'My  pass!word1'),
      isNull,
    );
    expect(calls.length, 1);
    expect(calls.single.$1, 'ConfirmForgotPassword');
    expect(calls.single.$2['ConfirmationCode'], '123456');
    expect(calls.single.$2['Password'], 'My  pass!word1');
  });

  test('every service error becomes a name, never its message', () async {
    final expected = <String, ResetProblem>{
      'CodeMismatchException': ResetProblem.wrongCode,
      'ExpiredCodeException': ResetProblem.expired,
      'InvalidPasswordException': ResetProblem.badPassword,
      'LimitExceededException': ResetProblem.tooMany,
      'TooManyRequestsException': ResetProblem.tooMany,
      'UserNotFoundException': ResetProblem.wrongCode,
      'NotAuthorizedException': ResetProblem.other,
      'InvalidParameterException': ResetProblem.other,
      'UserLambdaValidationException': ResetProblem.other,
      'SomethingNobodyHeardOf': ResetProblem.other,
    };
    for (final e in expected.entries) {
      final g = gateway((_) => fails(e.key));
      expect(
        await g.confirmReset('a@b.co', '123456', 'Pass!word12345'),
        e.value,
        reason: e.key,
      );
    }
  });

  test('no connection reads as offline for both calls', () async {
    final g = SrpCognitoGateway(
      userPoolId: 'eu-west-1_x',
      clientId: 'c',
      pool: CognitoUserPool(
        'eu-west-1_x',
        'c',
        customClient: Client(
          region: 'eu-west-1',
          client: MockClient(
            (_) async => throw Exception('Failed host lookup: x'),
          ),
        ),
      ),
    );
    expect(await g.requestReset('a@b.co'), ResetProblem.offline);
    expect(
      await g.confirmReset('a@b.co', '123456', 'Pass!word12345'),
      ResetProblem.offline,
    );
  });

  test('the library\'s "Unknown error" code means no connection', () async {
    final g = SrpCognitoGateway(
      userPoolId: 'eu-west-1_x',
      clientId: 'c',
      pool: CognitoUserPool(
        'eu-west-1_x',
        'c',
        customClient: Client(
          region: 'eu-west-1',
          client: MockClient((_) async => throw Exception('socket closed')),
        ),
      ),
    );
    expect(await g.requestReset('a@b.co'), ResetProblem.offline);
    expect(resetProblemForCode('Unknown error'), ResetProblem.offline);
  });

  test('the service words are not in any answer', () async {
    final g = gateway(
      (_) => fails(
        'UserNotFoundException',
        'Username/client id combination not found.',
      ),
    );
    final problem = await g.requestReset('nobody@example.com');
    expect(problem.toString(), isNot(contains('combination')));
    for (final words in resetProblemWords.values) {
      expect(words, isNot(contains('combination')));
    }
  });

  test('the web password rules, in the web order', () {
    expect(passwordRuleLines('Abcdefghij1!'), '');
    expect(
      passwordRuleLines(''),
      'Use at least 12 characters. Add an upper case letter. Add a lower case letter. Add a number. Add a symbol, such as ! or #.',
    );
    expect(
      passwordRuleLines('abcdefghijkl'),
      'Add an upper case letter. Add a number. Add a symbol, such as ! or #.',
    );
    expect(
      passwordRuleLines('Aa1!${'x' * 260}'),
      'Use 256 characters or fewer.',
    );
  });
}
