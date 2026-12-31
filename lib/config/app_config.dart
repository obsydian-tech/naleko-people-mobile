/// Test-system addresses, passed in when the app is built, never kept in
/// the repository:
///
///   flutter run --dart-define=API_BASE_URL=... --dart-define=COGNITO_USER_POOL_ID=... \
///     --dart-define=COGNITO_CLIENT_ID=... --dart-define=COGNITO_REGION=...
///
/// See docs/CHOICES.md.
class AppConfig {
  const AppConfig({
    required this.apiBaseUrl,
    required this.cognitoRegion,
    required this.cognitoUserPoolId,
    required this.cognitoClientId,
  });

  /// Reads the values given with `--dart-define` at build time.
  factory AppConfig.fromEnvironment() => const AppConfig(
        apiBaseUrl: String.fromEnvironment('API_BASE_URL'),
        cognitoRegion: String.fromEnvironment('COGNITO_REGION'),
        cognitoUserPoolId: String.fromEnvironment('COGNITO_USER_POOL_ID'),
        cognitoClientId: String.fromEnvironment('COGNITO_CLIENT_ID'),
      );

  final String apiBaseUrl;
  final String cognitoRegion;
  final String cognitoUserPoolId;
  final String cognitoClientId;

  /// Names of the values that were not given at build time.
  List<String> get missing => [
        if (apiBaseUrl.isEmpty) 'API_BASE_URL',
        if (cognitoRegion.isEmpty) 'COGNITO_REGION',
        if (cognitoUserPoolId.isEmpty) 'COGNITO_USER_POOL_ID',
        if (cognitoClientId.isEmpty) 'COGNITO_CLIENT_ID',
      ];

  bool get isComplete => missing.isEmpty;
}
