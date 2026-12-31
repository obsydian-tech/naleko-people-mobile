import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';

import '../api/api_client.dart';
import '../auth/auth_controller.dart';
import '../auth/auth_words.dart';
import '../auth/cognito_gateway.dart';
import '../auth/session_store.dart';
import '../config/app_config.dart';
import '../device/lock.dart';
import '../main.dart';
import '../onboarding/onboarding_api.dart';
import '../ui/brand.dart';
import '../ui/icons.dart';
import '../ui/look.dart';
import '../ui/parts.dart';
import '../ui/photo_parts.dart';
import '../ui/theme.dart';

/// For looking at the app next to the prototype. Its own start file, so none of
/// it is in the real app:
///
///   flutter run -d chrome -t lib/dev/gallery.dart
///
/// In the address: ?show=app|parts|camera|check|sending|sent, os=ios|android,
/// look=light|dark, role=employee|hr,
/// kept=yes for the Face ID screen. Everything here is made up.
void main() {
  final q = Uri.base.queryParameters;
  final platform = q['os'] == 'android'
      ? TargetPlatform.android
      : TargetPlatform.iOS;
  final mode = q['look'] == 'dark' ? ThemeMode.dark : ThemeMode.light;
  final show = q['show'] ?? 'app';
  if (show == 'app') {
    final hr = q['role'] == 'hr';
    const config = AppConfig(
      apiBaseUrl: 'https://example.com',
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
        onboardingApi: OnboardingApi(
          client: ApiClient(
            config: config,
            tokenProvider: () async => 'made-up',
            httpClient: MockClient(_answer),
          ),
        ),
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
      home: Scaffold(body: _Show(show)),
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
  Future<bool> unlock() async {
    await Future<void>.delayed(const Duration(milliseconds: 1100));
    return true;
  }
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
  Future<AuthTokens> signIn(String email, String password) async {
    await Future<void>.delayed(const Duration(milliseconds: 600));
    if (password == 'wrong') throw const SignInFailure(SignInProblem.wrong);
    return _tokens;
  }

  @override
  Future<AuthTokens> refresh(String username, String refreshToken) async =>
      _tokens;
}

class _Show extends StatelessWidget {
  const _Show(this.what);

  final String what;

  @override
  Widget build(BuildContext context) => switch (what) {
    'camera' => CameraLayout(
      title: 'ID card',
      hint: 'Fit all four corners',
      chooseLabel: 'Choose a file',
      shutterLabel: 'Take photo',
      closeLabel: 'Close',
      onClose: () {},
      onChoose: () {},
      onShoot: () {},
    ),
    'check' => const AppPage(
      title: null,
      children: [
        CheckList(
          rows: [
            CheckRow('Light enough', ok: true),
            CheckRow('Blurred', ok: false),
          ],
        ),
      ],
    ),
    'sending' => const SendingView(label: 'Sending'),
    'sent' => SentView(
      title: 'Sent',
      line: 'HR will check it.',
      buttonLabel: 'Done',
      onDone: () {},
    ),
    _ => const _Parts(),
  };
}

class _Parts extends StatefulWidget {
  const _Parts();

  @override
  State<_Parts> createState() => _PartsState();
}

class _PartsState extends State<_Parts> {
  final _field = TextEditingController();
  bool _ticked = true;
  int _choice = 0;

  @override
  void dispose() {
    _field.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AppPage(
    title: 'Parts',
    mark: true,
    initials: 'ZN',
    onAccount: () => showComingSoon(context, 'Panel'),
    children: [
      NowCard(
        title: 'New ID photo needed',
        detail: 'The last one was too dark.',
        icon: AppIcons.idCard,
        chip: 'Due in 22 days',
        chipIcon: AppIcons.clock,
        buttonLabel: 'Take photo',
        buttonIcon: AppIcons.camera,
        pulse: true,
        onPressed: () {},
      ),
      AppList(
        children: [
          AppListItem(
            title: 'Bank',
            subtitle: '•••• 4417',
            icon: AppIcons.landmark,
            onTap: () {},
          ),
          const AppListItem(
            title: 'Bank letter',
            icon: AppIcons.fileText,
            trailing: StatusChip('With HR'),
          ),
        ],
      ),
      AppField(label: 'Email', controller: _field),
      AppCheckbox(
        label: 'I have read and agree',
        value: _ticked,
        onChanged: (v) => setState(() => _ticked = v),
      ),
      AppSegments(
        choices: const {0: 'Auto', 1: 'Light', 2: 'Dark'},
        chosen: _choice,
        onChanged: (v) => setState(() => _choice = v),
      ),
      BigButton(
        label: 'Main button',
        onPressed: () => showAppToast(context, 'Reply sent'),
      ),
      BigButton(
        label: 'Second choice',
        style: BigButtonStyle.quiet,
        onPressed: () {},
      ),
      const Center(child: BrandMark()),
    ],
  );
}
