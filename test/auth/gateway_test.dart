import 'package:flutter_test/flutter_test.dart';
import 'package:people_mobile/auth/auth_words.dart';
import 'package:people_mobile/auth/cognito_gateway.dart';

void main() {
  test('error codes become the web\'s sign-in problems', () {
    expect(
      problemForCode(
        'NotAuthorizedException',
        'Incorrect username or password.',
      ),
      SignInProblem.wrong,
    );
    expect(problemForCode('UserNotFoundException', ''), SignInProblem.wrong);
    expect(
      problemForCode('NotAuthorizedException', 'Password attempts exceeded'),
      SignInProblem.tooMany,
    );
    expect(
      problemForCode('TooManyRequestsException', ''),
      SignInProblem.tooMany,
    );
    expect(problemForCode('LimitExceededException', ''), SignInProblem.tooMany);
    expect(problemForCode('NetworkError', ''), SignInProblem.offline);
    expect(problemForCode('Unknown error', ''), SignInProblem.offline);
    expect(
      problemForCode('PasswordResetRequiredException', ''),
      SignInProblem.setPassword,
    );
    expect(
      problemForCode('UserNotConfirmedException', ''),
      SignInProblem.setPassword,
    );
    expect(problemForCode('SomethingElse', ''), SignInProblem.unknown);
  });

  test('a wrong password and an unknown email read the same', () {
    expect(
      signInWords[problemForCode('UserNotFoundException', '')],
      signInWords[problemForCode('NotAuthorizedException', 'x')],
    );
  });
}
