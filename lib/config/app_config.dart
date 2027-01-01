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
    this.talentFlowApiBaseUrl = '',
    this.agentApiBaseUrl = '',
  });

  /// Reads the values given with `--dart-define` at build time.
  factory AppConfig.fromEnvironment() => const AppConfig(
    apiBaseUrl: String.fromEnvironment('API_BASE_URL'),
    cognitoRegion: String.fromEnvironment('COGNITO_REGION'),
    cognitoUserPoolId: String.fromEnvironment('COGNITO_USER_POOL_ID'),
    cognitoClientId: String.fromEnvironment('COGNITO_CLIENT_ID'),
    documentApiBaseUrl: String.fromEnvironment('DOCUMENT_API_BASE_URL'),
    talentFlowApiBaseUrl: String.fromEnvironment('TALENT_FLOW_API_BASE_URL'),
    agentApiBaseUrl: String.fromEnvironment('AGENT_API_BASE_URL'),
  );

  final String apiBaseUrl;
  final String cognitoRegion;
  final String cognitoUserPoolId;
  final String cognitoClientId;

  /// The second server address, where HR's document routes live. Only HR's
  /// phone uses it, so a build without it still starts; HR then cannot open
  /// documents (NH-526).
  final String documentApiBaseUrl;

  /// The recruitment server's address, where feedback owed, candidates and
  /// offers live (NH-554, NH-545). Optional, https only: a build without it
  /// still starts, and a manager's Home then says some things could not be
  /// loaded instead of calling anywhere else.
  final String talentFlowApiBaseUrl;

  /// Batsi's server address, where the chat doors and the saved chats live
  /// (NH-547). Optional, https only: a build without it still starts, and the
  /// Batsi tab then says "This is coming soon." and calls nothing. The same
  /// value NH-546 uses.
  final String agentApiBaseUrl;

  /// True when the build has a usable Batsi address.
  bool get hasBatsiAddress => agentApiBaseUrl.startsWith('https://');

  /// This config with Batsi's address as its one server address.
  AppConfig get forBatsi => AppConfig(
    apiBaseUrl: agentApiBaseUrl,
    cognitoRegion: cognitoRegion,
    cognitoUserPoolId: cognitoUserPoolId,
    cognitoClientId: cognitoClientId,
  );

  /// True when the build has a usable recruitment address.
  bool get hasRecruitmentAddress => talentFlowApiBaseUrl.startsWith('https://');

  /// This config with the recruitment address as its one server address.
  AppConfig get forRecruitment => AppConfig(
    apiBaseUrl: talentFlowApiBaseUrl,
    cognitoRegion: cognitoRegion,
    cognitoUserPoolId: cognitoUserPoolId,
    cognitoClientId: cognitoClientId,
  );

  /// This config with the document address as its one server address.
  AppConfig get forDocuments => AppConfig(
    apiBaseUrl: documentApiBaseUrl,
    cognitoRegion: cognitoRegion,
    cognitoUserPoolId: cognitoUserPoolId,
    cognitoClientId: cognitoClientId,
  );

  /// Names of the values that were not given at build time. A server address
  /// that is not https counts as not given.
  List<String> get missing => [
    if (!apiBaseUrl.startsWith('https://')) 'API_BASE_URL',
    if (cognitoRegion.isEmpty) 'COGNITO_REGION',
    if (cognitoUserPoolId.isEmpty) 'COGNITO_USER_POOL_ID',
    if (cognitoClientId.isEmpty) 'COGNITO_CLIENT_ID',
  ];

  bool get isComplete => missing.isEmpty;
}
