import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:phone_parts/phone_parts.dart';

import '../api/api_client.dart';
import '../auth/auth_controller.dart';
import '../auth/auth_words.dart';
import '../auth/cognito_gateway.dart';
import '../auth/session_store.dart';
import '../config/app_config.dart';
import '../device/lock.dart';
import '../main.dart';
import '../onboarding/onboarding_api.dart';
import 'parts_gallery.dart';
import '../look.dart';

/// For looking at the app next to the prototype. Its own start file, so none of
/// it is in the real app:
///
///   flutter run -d chrome -t lib/dev/gallery.dart
///
/// In the address: ?show=app or a page in parts_gallery.dart, os=ios|android,
/// look=light|dark, role=employee|hr, kept=yes for the Face ID screen.
/// Everything here is made up.
void main() {
  final q = Uri.base.queryParameters;
  final platform = q['os'] == 'android'
      ? TargetPlatform.android
      : TargetPlatform.iOS;
  final mode = q['look'] == 'dark' ? ThemeMode.dark : ThemeMode.light;
  final show = q['show'] ?? 'app';
  if (show == 'app') {
    final hr = q['role'] == 'hr';
    // ?api=http://localhost:8013 points every request at a stand-in server
    // on this computer (tool/stand_in_server.py), so each screen asks and
    // answers for real. Without it, everything is made up inside the page.
    final api = q['api'] ?? 'https://example.com';
    final config = AppConfig(
      apiBaseUrl: api,
      documentApiBaseUrl: q['api'] ?? '',
      cognitoRegion: 'x',
      cognitoUserPoolId: 'x_x',
      cognitoClientId: 'x',
    );
    runApp(
      NalekoPeopleApp(
        config: config,
        platform: platform,
        look: LookController()..choose(mode),
        auth: AuthController(
          gateway: _Made(hr),
          store: MemorySessionStore()
            ..saved = q['kept'] == 'yes'
                ? const SavedSession(username: 'x', refreshToken: 'x')
                : null,
          lock: _SlowLock(),
        ),
        onboardingApi: q['api'] == null
            ? OnboardingApi(
                client: ApiClient(
                  config: config,
                  tokenProvider: () async => 'made-up',
                  httpClient: MockClient(_answer),
                ),
              )
            : null,
      ),
    );
    return;
  }
  runApp(
    MaterialApp(
      debugShowCheckedModeBanner: false,
      themeMode: mode,
      theme: buildAppTheme(brightness: Brightness.light, platform: platform),
      darkTheme: buildAppTheme(brightness: Brightness.dark, platform: platform),
      home: PartsPage(show),
    ),
  );
}

Future<http.Response> _answer(http.Request request) async => http.Response(
  jsonEncode(
    request.url.path.endsWith('documents')
        ? {
            'documents': [
              {'type': 'NATIONAL_ID', 'state': 'SENT_BACK', 'required': true},
            ],
          }
        : {
            'consent': {'version': '1'},
            'notice': {
              'version': '1',
              'title': 'Notice',
              'intro': '',
              'terms': <Object>[],
              'full': <Object>[],
            },
          },
  ),
  200,
);

class _SlowLock implements DeviceLock {
  @override
  bool get isOn => true;

  @override
  bool get readsFaces => false;

  @override
  Future<FaceSet> faceSet() async => const FaceSet.unreadable();

  @override
  Future<bool> unlock({String? reason, bool carryOnAway = true}) async {
    await Future<void>.delayed(const Duration(milliseconds: 1100));
    return true;
  }

  @override
  Future<bool> confirm() async => true;
}

/// Signs anyone in as a made-up person.
class _Made implements CognitoGateway {
  _Made(this.hr);

  final bool hr;

  AuthTokens get _tokens {
    String part(Object o) =>
        base64Url.encode(utf8.encode(jsonEncode(o))).replaceAll('=', '');
    final claims = {
      'email': hr ? 'nandi@example.com' : 'zodwa@example.com',
      'given_name': hr ? 'Nandi' : 'Zodwa',
      'family_name': hr ? 'Buthelezi' : 'Ngcobo',
      'cognito:groups': [hr ? 'hr_staff' : 'employee'],
      'tenant_id': 'made-up',
      'exp': 4102444800,
    };
    return AuthTokens(
      idToken: '${part({})}.${part(claims)}.x',
      refreshToken: 'x',
      username: 'x',
    );
  }

  @override
  Future<void> revoke(String refreshToken) async {}

  @override
  Future<ResetProblem?> requestReset(String email) async => null;

  @override
  Future<ResetProblem?> confirmReset(
    String email,
    String code,
    String newPassword,
  ) async => null;

  @override
  Future<AuthTokens> signIn(String email, String password) async {
    await Future<void>.delayed(const Duration(milliseconds: 600));
    if (password == 'wrong') throw const SignInFailure(SignInProblem.wrong);
    return _tokens;
  }

  @override
  Future<AuthTokens> refresh(String username, String refreshToken) async =>
      _tokens;
}
