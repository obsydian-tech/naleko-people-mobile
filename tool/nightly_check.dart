// The nightly sign-in check (NH-534).
//
// Signs in to the test system the way the phone app does (same sign-in code,
// same server calls), asks for the person's documents, and says which step
// failed. It prints counts and step names only: never a password, a token or
// a document.
//
// Run: dart run tool/nightly_check.dart
// Needs: NIGHTLY_EMAIL, NIGHTLY_PASSWORD (repository secrets) and the four
// test-system addresses as environment values (repository variables).
import 'dart:io';

import 'package:http/http.dart' as http;
import 'package:people_mobile/api/api_client.dart';
import 'package:people_mobile/auth/cognito_gateway.dart';
import 'package:people_mobile/config/app_config.dart';

Future<void> main() async {
  final env = Platform.environment;
  String value(String name) => (env[name] ?? '').trim();

  final missing = [
    for (final name in const [
      'NIGHTLY_EMAIL',
      'NIGHTLY_PASSWORD',
      'API_BASE_URL',
      'COGNITO_REGION',
      'COGNITO_USER_POOL_ID',
      'COGNITO_CLIENT_ID',
    ])
      if (value(name).isEmpty) name,
  ];
  if (missing.isNotEmpty) {
    _fail('set-up', 'these are not set: ${missing.join(', ')}');
  }

  final config = AppConfig(
    apiBaseUrl: value('API_BASE_URL'),
    cognitoRegion: value('COGNITO_REGION'),
    cognitoUserPoolId: value('COGNITO_USER_POOL_ID'),
    cognitoClientId: value('COGNITO_CLIENT_ID'),
  );

  // Step 1: sign in.
  final AuthTokens tokens;
  try {
    tokens = await SrpCognitoGateway(
      userPoolId: config.cognitoUserPoolId,
      clientId: config.cognitoClientId,
    ).signIn(value('NIGHTLY_EMAIL'), env['NIGHTLY_PASSWORD']!).timeout(
      const Duration(seconds: 45),
    );
  } on SignInFailure catch (e) {
    _fail('sign-in', 'the test system refused the sign-in (${e.problem.name})');
  } catch (e) {
    _fail('sign-in', 'the sign-in did not finish (${e.runtimeType})');
  }
  _pass('sign-in', 'the test system accepted the test login');

  final client = ApiClient(
    config: config,
    tokenProvider: () async => tokens.idToken,
    httpClient: http.Client(),
  );

  // Step 2: the person's record.
  try {
    await client
        .getJson('/v1/me')
        .timeout(const Duration(seconds: 45));
  } on ApiException catch (e) {
    _fail('my record', 'the server answered ${e.statusCode} for /v1/me');
  } catch (e) {
    _fail('my record', 'the server did not answer (${e.runtimeType})');
  }
  _pass('my record', 'the server found the person');

  // Step 3: list the documents.
  try {
    final answer = await client
        .getJson('/v1/me/documents')
        .timeout(const Duration(seconds: 45));
    final list = answer['documents'];
    if (list is! List) {
      _fail('documents', 'the answer had no list of documents');
    }
    _pass('documents', 'the list came back with ${list.length} documents');
  } on ApiException catch (e) {
    _fail(
      'documents',
      'the server answered ${e.statusCode} for /v1/me/documents',
    );
  } catch (e) {
    _fail('documents', 'the server did not answer (${e.runtimeType})');
  }
  exit(0);
}

void _pass(String step, String words) => stdout.writeln('PASS $step: $words');

Never _fail(String step, String words) {
  stdout.writeln('FAIL $step: $words');
  // Shows on the run's front page.
  stdout.writeln('::error title=Nightly sign-in check failed at $step::$words');
  exit(1);
}
