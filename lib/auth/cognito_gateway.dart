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

  /// Asks for a 6-digit code by email. Null when the service took the request;
  /// otherwise a problem name. The service's own message never leaves here.
  Future<ResetProblem?> requestReset(String email);

  /// Sets a new password with the emailed code. Null when it worked.
  Future<ResetProblem?> confirmReset(
    String email,
    String code,
    String newPassword,
  );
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

  @override
  Future<ResetProblem?> requestReset(String email) async {
    try {
      await CognitoUser(email.trim(), _pool).forgotPassword();
      return null;
    } on CognitoClientException catch (e) {
      return resetProblemForCode(e.code);
    } catch (_) {
      return ResetProblem.other;
    }
  }

  @override
  Future<ResetProblem?> confirmReset(
    String email,
    String code,
    String newPassword,
  ) async {
    try {
      await CognitoUser(email.trim(), _pool).confirmPassword(code, newPassword);
      return null;
    } on CognitoClientException catch (e) {
      return resetProblemForCode(e.code);
    } catch (_) {
      return ResetProblem.other;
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

/// Turns a service error code into a reset problem. An unknown email looks
/// like a wrong code, so the answer never tells who has an account.
ResetProblem resetProblemForCode(String? code) {
  switch (code) {
    case 'NetworkError':
    case 'Unknown error':
      return ResetProblem.offline;
    case 'TooManyRequestsException':
    case 'LimitExceededException':
      return ResetProblem.tooMany;
    case 'CodeMismatchException':
    case 'UserNotFoundException':
      return ResetProblem.wrongCode;
    case 'ExpiredCodeException':
      return ResetProblem.expired;
    case 'InvalidPasswordException':
      return ResetProblem.badPassword;
    default:
      return ResetProblem.other;
  }
}
