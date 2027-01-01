import 'dart:async';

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

  /// Ends the sign-in this refresh token belongs to, on the server, so a copy
  /// of it is worth nothing. One try; never throws.
  Future<void> revoke(String refreshToken);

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
    this.limit = const Duration(seconds: 30),
  }) : _pool = pool ?? CognitoUserPool(userPoolId, clientId);

  final CognitoUserPool _pool;

  /// How long a sign-in or a renewal may take before it counts as no
  /// connection. The library has no limit of its own.
  final Duration limit;

  /// Runs one call to the library. It keeps copies of every token it is given;
  /// here they live in this call's own memory and go when the call is over,
  /// also when it ends after the limit.
  Future<T> _call<T>(String username, Future<T> Function(CognitoUser) run) {
    final memory = CognitoMemoryStorage();
    final user = CognitoUser(username, _pool, storage: memory);
    return run(user)
        .whenComplete(memory.clear)
        .timeout(
          limit,
          onTimeout: () => throw const SignInFailure(SignInProblem.offline),
        );
  }

  @override
  Future<AuthTokens> signIn(String email, String password) =>
      _call(email.trim(), (user) => _signIn(user, email, password));

  Future<AuthTokens> _signIn(
    CognitoUser user, // SRP is the default flow
    String email,
    String password,
  ) async {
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
    } on SignInFailure {
      rethrow;
    } catch (_) {
      // An answer the library could not read. Nobody is let in, and the person
      // is told, instead of the button doing nothing.
      throw const SignInFailure(SignInProblem.unknown);
    }
  }

  @override
  Future<AuthTokens> refresh(String username, String refreshToken) =>
      _call(username, (user) => _refresh(user, username, refreshToken));

  Future<AuthTokens> _refresh(
    CognitoUser user,
    String username,
    String refreshToken,
  ) async {
    try {
      final session = await user.refreshSession(
        CognitoRefreshToken(refreshToken),
      );
      return _tokens(username, session, fallbackRefresh: refreshToken);
    } on CognitoClientException catch (e) {
      final problem = problemForCode(e.code, e.message);
      // A refused refresh token means the session ran out. So does an account
      // whose password must be set again: the old sign-in may not carry on.
      throw SignInFailure(
        problem == SignInProblem.wrong || problem == SignInProblem.setPassword
            ? SignInProblem.sessionEnded
            : problem,
      );
    } on SignInFailure {
      rethrow;
    } catch (_) {
      throw const SignInFailure(SignInProblem.unknown);
    }
  }

  @override
  Future<void> revoke(String refreshToken) async {
    try {
      final Future<dynamic> sent = _pool.client!.request('RevokeToken', {
        'ClientId': _pool.getClientId(),
        'Token': refreshToken,
      });
      await sent.timeout(limit);
    } catch (_) {
      // No connection, or refused: the token still runs out by itself, and it
      // is no longer on this phone.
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
