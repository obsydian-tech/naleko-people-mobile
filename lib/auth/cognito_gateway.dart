import 'package:amazon_cognito_identity_dart_2/cognito.dart';

import 'auth_words.dart';

class AuthTokens {
  const AuthTokens({
    required this.idToken,
    required this.refreshToken,
    required this.username,
  });

  final String idToken;
  final String refreshToken;
  final String username;
}

/// The sign-in service refused or could not be reached.
class SignInFailure implements Exception {
  const SignInFailure(this.problem);

  final SignInProblem problem;

  @override
  String toString() => 'SignInFailure($problem)';
}

/// The only place that talks to the sign-in service, so tests can fake it.
abstract class CognitoGateway {
  /// Secure remote password sign-in: the password is never sent.
  Future<AuthTokens> signIn(String email, String password);

  /// Asks for fresh tokens. Throws [SignInFailure] when the refresh token no
  /// longer works (the session ran out) or there is no connection.
  Future<AuthTokens> refresh(String username, String refreshToken);
}

class SrpCognitoGateway implements CognitoGateway {
  SrpCognitoGateway({
    required String userPoolId,
    required String clientId,
    CognitoUserPool? pool,
  }) : _pool =
           pool ??
           // Default storage is memory only: the library keeps nothing on disk.
           CognitoUserPool(userPoolId, clientId);

  final CognitoUserPool _pool;

  @override
  Future<AuthTokens> signIn(String email, String password) async {
    final user = CognitoUser(email.trim(), _pool); // SRP is the default flow
    try {
      final session = await user.authenticateUser(
        AuthenticationDetails(username: email.trim(), password: password),
      );
      return _tokens(user.username ?? email.trim(), session);
    } on CognitoUserNewPasswordRequiredException {
      throw const SignInFailure(SignInProblem.setPassword);
    } on CognitoUserConfirmationNecessaryException {
      throw const SignInFailure(SignInProblem.setPassword);
    } on CognitoUserException {
      // Any other challenge (second step, device, custom).
      throw const SignInFailure(SignInProblem.secondStep);
    } on CognitoClientException catch (e) {
      throw SignInFailure(problemForCode(e.code, e.message));
    }
  }

  @override
  Future<AuthTokens> refresh(String username, String refreshToken) async {
    final user = CognitoUser(username, _pool);
    try {
      final session = await user.refreshSession(
        CognitoRefreshToken(refreshToken),
      );
      return _tokens(username, session, fallbackRefresh: refreshToken);
    } on CognitoClientException catch (e) {
      final problem = problemForCode(e.code, e.message);
      // A refused refresh token means the session ran out.
      throw SignInFailure(
        problem == SignInProblem.wrong ? SignInProblem.sessionEnded : problem,
      );
    }
  }

  AuthTokens _tokens(
    String username,
    CognitoUserSession? session, {
    String? fallbackRefresh,
  }) {
    final id = session?.idToken.jwtToken;
    final refresh = session?.refreshToken?.token ?? fallbackRefresh;
    if (id == null || refresh == null) {
      throw const SignInFailure(SignInProblem.unknown);
    }
    return AuthTokens(idToken: id, refreshToken: refresh, username: username);
  }
}

/// Turns a service error code into one of the sign-in problems. A wrong
/// password and an unknown email are the same problem on purpose.
SignInProblem problemForCode(String? code, String? message) {
  switch (code) {
    // The library names every network failure one of these two.
    case 'NetworkError':
    case 'Unknown error':
      return SignInProblem.offline;
    case 'TooManyRequestsException':
    case 'LimitExceededException':
      return SignInProblem.tooMany;
    case 'NotAuthorizedException':
      if (RegExp(
        'attempts exceeded',
        caseSensitive: false,
      ).hasMatch(message ?? '')) {
        return SignInProblem.tooMany;
      }
      return SignInProblem.wrong;
    case 'UserNotFoundException':
      return SignInProblem.wrong;
    case 'PasswordResetRequiredException':
    case 'UserNotConfirmedException':
      return SignInProblem.setPassword;
    default:
      return SignInProblem.unknown;
  }
}
