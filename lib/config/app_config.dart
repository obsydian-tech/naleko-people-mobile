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
    this.documentApiBaseUrl = '',
  });

  /// Reads the values given with `--dart-define` at build time.
  factory AppConfig.fromEnvironment() => const AppConfig(
    apiBaseUrl: String.fromEnvironment('API_BASE_URL'),
    cognitoRegion: String.fromEnvironment('COGNITO_REGION'),
    cognitoUserPoolId: String.fromEnvironment('COGNITO_USER_POOL_ID'),
    cognitoClientId: String.fromEnvironment('COGNITO_CLIENT_ID'),
    documentApiBaseUrl: String.fromEnvironment('DOCUMENT_API_BASE_URL'),
  );

  final String apiBaseUrl;
  final String cognitoRegion;
  final String cognitoUserPoolId;
  final String cognitoClientId;

  /// The second server address, where HR's document routes live. Only HR's
  /// phone uses it, so a build without it still starts; HR then cannot open
  /// documents (NH-526).
  final String documentApiBaseUrl;

  /// This config with the document address as its one server address.
  AppConfig get forDocuments => AppConfig(
    apiBaseUrl: documentApiBaseUrl,
    cognitoRegion: cognitoRegion,
    cognitoUserPoolId: cognitoUserPoolId,
    cognitoClientId: cognitoClientId,
  );

  /// Names of the values that were not given at build time.
  List<String> get missing => [
    if (apiBaseUrl.isEmpty) 'API_BASE_URL',
    if (cognitoRegion.isEmpty) 'COGNITO_REGION',
    if (cognitoUserPoolId.isEmpty) 'COGNITO_USER_POOL_ID',
    if (cognitoClientId.isEmpty) 'COGNITO_CLIENT_ID',
  ];

  bool get isComplete => missing.isEmpty;
}
