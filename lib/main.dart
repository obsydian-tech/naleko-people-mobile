import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:material_ui/material_ui.dart';
import 'package:phone_parts/phone_parts.dart';

import 'alerts/alert_phone.dart';
import 'alerts/alerts_controller.dart';
import 'alerts/phones_api.dart';
import 'auth/auth_controller.dart';
import 'auth/auth_words.dart';
import 'auth/cognito_gateway.dart';
import 'api/api_client.dart';
import 'auth/session_store.dart';
import 'company_colour.dart';
import 'batsi/batsi_api.dart';
import 'config/app_config.dart';
import 'device/camera.dart';
import 'device/files.dart';
import 'device/viewfinder.dart';
import 'device/lock.dart';

import 'package:http/http.dart' as http;

import 'device/links.dart';
import 'help/help_api.dart';
import 'me/my_details.dart';
import 'hr/hr_documents_api.dart';
import 'onboarding/onboarding_api.dart';
import 'screens/home_screen.dart';
import 'screens/sign_in_screen.dart';
import 'screens/unlock_screen.dart';
import 'look.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  final config = AppConfig.fromEnvironment();
  final auth = config.isComplete
      ? AuthController(
          gateway: SrpCognitoGateway(
            userPoolId: config.cognitoUserPoolId,
            clientId: config.cognitoClientId,
          ),
          store: SecureSessionStore(),
          lock: kIsWeb ? const NoLock() : BiometricLock(),
        )
      : null;
  runApp(
    NalekoPeopleApp(
      config: config,
      look: LookController(const FlutterSecureStorage()),
      auth: auth,
      alerts: auth == null
          ? null
          : AlertsController(
              auth: auth,
              phone: ApplePhone(),
              apiFor: (token) =>
                  PhonesApi(ApiClient(config: config, tokenProvider: token)),
            ),
    ),
  );
}

class NalekoPeopleApp extends StatefulWidget {
  const NalekoPeopleApp({
    super.key,
    required this.config,
    this.auth,
    this.platform,
    this.onboardingApi,
    this.hrApi,
    this.detailsApi,
    this.helpApi,
    this.batsiApi,
    this.links,
    this.camera,
    this.viewfinder,
    this.files,
    this.look,
    this.companyColour,
    this.alerts,
    this.httpClient,
  });

  final AppConfig config;

  /// The phone alerts. Null: none (tests that do not care, or no test system
  /// addresses in the build).
  final AlertsController? alerts;

  /// Only tests set this: what the server says about the company's colour.
  final ColourFetch? companyColour;

  /// Light or dark. Null (tests): follows the phone, and nothing is kept.
  final LookController? look;

  /// Null only when the build has no test system addresses.
  final AuthController? auth;

  /// Only tests set this, to see the other phone's look.
  final TargetPlatform? platform;

  /// Only tests set these: the server and the phone's camera.
  final OnboardingApi? onboardingApi;
  final HrDocumentsApi? hrApi;
  final MyDetailsApi? detailsApi;
  final HelpApi? helpApi;
  final BatsiApi? batsiApi;
  final LinkOpener? links;
  final Camera? camera;
  final Viewfinder? viewfinder;
  final FileChooser? files;

  /// Only tests set this: the one connection every call of the signed-in app
  /// uses, so a test can see every call that leaves the phone.
  final http.Client? httpClient;

  static const name = 'Naleko People';

  @override
  State<NalekoPeopleApp> createState() => _NalekoPeopleAppState();
}

class _NalekoPeopleAppState extends State<NalekoPeopleApp>
    with WidgetsBindingObserver {
  final _navigator = GlobalKey<NavigatorState>();
  late final _look = widget.look ?? LookController();
  final _routes = _Routes();
  var _wasSignedIn = false;

  /// Who, which company and which rights the open app is for.
  String? _identity;
  CompanyColour? _colour;

  AuthController? get auth => widget.auth;

  @override
  void initState() {
    super.initState();
    // Registered before MaterialApp's own observer, so the back button can be
    // swallowed while locked.
    WidgetsBinding.instance.addObserver(this);
    final auth = this.auth;
    auth?.addListener(_onAuth);
    widget.alerts?.start();
    if (auth != null) {
      _colour = CompanyColour(
        auth: auth,
        store: auth.store,
        fetch:
            widget.companyColour ??
            () {
              // Each read is bound to the sign-in it begins for: if the
              // company or a right changes first, it stops before it is sent.
              final who = auth.user?.identity;
              if (who == null) return Future.value(const ColourFailed());
              return fetchCompanyColour(
                ApiClient(
                  config: widget.config,
                  tokenProvider: () => auth.idTokenFor(who),
                  httpClient: widget.httpClient,
                ),
              )();
            },
      );
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    auth?.removeListener(_onAuth);
    _colour?.dispose();
    super.dispose();
  }

  /// However the session ends, no screen opened inside it stays on top.
  void _onAuth() {
    final signedIn = auth!.status == AuthStatus.signedIn;
    final identity = signedIn ? auth!.user?.identity : null;
    // Another person, company or set of rights while the app is open: every
    // screen and panel above Home closes, and Home starts afresh (NH-554).
    final changed =
        signedIn &&
        _identity != null &&
        identity != null &&
        identity != _identity;
    _identity = identity;
    if ((_wasSignedIn && !signedIn) || changed) {
      // Removed, not popped: a closing animation would show them for a moment.
      for (final route in _routes.above.reversed.toList()) {
        _navigator.currentState?.removeRoute(route);
      }
    }
    if (auth!.relocked) FocusManager.instance.primaryFocus?.unfocus();
    _wasSignedIn = signedIn;
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // "inactive" alone (a system sheet, the face prompt) is not leaving.
    if (state == AppLifecycleState.hidden) auth?.appHidden();
    // "inactive" on the way back already draws the screen, so ask there too.
    if (state == AppLifecycleState.inactive ||
        state == AppLifecycleState.resumed) {
      auth?.appReturned();
    }
    if (state == AppLifecycleState.resumed) _colour?.appReturned();
  }

  @override
  Future<bool> didPopRoute() async => auth?.relocked ?? false;

  /// The unlock screen covers every screen, panel and dialog after a long time
  /// away, without closing them.
  Widget _cover(BuildContext context, Widget? child) {
    final auth = this.auth;
    if (auth == null) return child!;
    return ListenableBuilder(
      listenable: Listenable.merge([auth, ?widget.alerts]),
      builder: (context, _) => Stack(
        children: [
          // Hidden, and closed to a keyboard as well as to touch.
          ExcludeFocus(
            excluding: auth.relocked,
            child: Offstage(
              offstage: auth.relocked,
              child: TickerMode(enabled: !auth.relocked, child: child!),
            ),
          ),
          if (auth.relocked) UnlockScreen(auth: auth),
          // An alert was tapped in the open app: the check runs by itself.
          if (widget.alerts?.checking ?? false) const CheckingPanel(),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([_look, ?_colour]),
    builder: (context, _) => _app(_look.value),
  );

  Widget _app(ThemeMode mode) {
    final accent = _colour?.colour ?? AppColors.defaultAccent;
    final features =
        WidgetsBinding.instance.platformDispatcher.accessibilityFeatures;
    // The change fades like any theme change; nothing moves when the phone
    // asks for less movement.
    final fade = features.disableAnimations || features.reduceMotion
        ? Duration.zero
        : const Duration(milliseconds: 200);
    final platform = widget.platform;
    final auth = this.auth;
    return MaterialApp(
      navigatorKey: _navigator,
      navigatorObservers: [_routes],
      builder: _cover,
      title: NalekoPeopleApp.name,
      themeMode: mode,
      debugShowCheckedModeBanner: false,
      themeAnimationDuration: fade,
      theme: buildAppTheme(
        brightness: Brightness.light,
        accent: accent,
        platform: platform,
      ),
      darkTheme: buildAppTheme(
        brightness: Brightness.dark,
        accent: accent,
        platform: platform,
      ),
      home: auth == null
          ? MissingConfigScreen(missing: widget.config.missing)
          : AuthGate(
              auth: auth,
              look: _look,
              config: widget.config,
              alerts: widget.alerts,
              onOpened: _colour?.opened,
              api: widget.onboardingApi,
              hrApi: widget.hrApi,
              detailsApi: widget.detailsApi,
              helpApi: widget.helpApi,
              batsiApi: widget.batsiApi,
              links: widget.links,
              camera: widget.camera,
              viewfinder: widget.viewfinder,
              files: widget.files,
              httpClient: widget.httpClient,
            ),
    );
  }
}

/// Keeps the screens, panels and dialogs that are open above the first one.
class _Routes extends NavigatorObserver {
  final _open = <Route<dynamic>>[];

  List<Route<dynamic>> get above => [
    for (final route in _open)
      if (!route.isFirst) route,
  ];

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) =>
      _open.add(route);

  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) =>
      _open.remove(route);

  @override
  void didRemove(Route<dynamic> route, Route<dynamic>? previousRoute) =>
      _open.remove(route);

  @override
  void didReplace({Route<dynamic>? newRoute, Route<dynamic>? oldRoute}) {
    _open.remove(oldRoute);
    if (newRoute != null) _open.add(newRoute);
  }
}

/// Chooses between the opening, sign-in and the home for the role.
class AuthGate extends StatefulWidget {
  const AuthGate({
    super.key,
    required this.auth,
    required this.config,
    required this.look,
    this.alerts,
    this.onOpened,
    this.api,
    this.hrApi,
    this.detailsApi,
    this.helpApi,
    this.batsiApi,
    this.links,
    this.camera,
    this.viewfinder,
    this.files,
    this.httpClient,
  });

  final AuthController auth;
  final AppConfig config;
  final LookController look;
  final AlertsController? alerts;

  /// Called once the opening circles have finished their movement.
  final VoidCallback? onOpened;
  final OnboardingApi? api;
  final HrDocumentsApi? hrApi;
  final MyDetailsApi? detailsApi;
  final HelpApi? helpApi;
  final BatsiApi? batsiApi;
  final LinkOpener? links;
  final Camera? camera;
  final Viewfinder? viewfinder;
  final FileChooser? files;
  final http.Client? httpClient;

  @override
  State<AuthGate> createState() => _AuthGateState();
}

class _AuthGateState extends State<AuthGate> {
  /// The opening is seen once in full, however quick the phone is.
  bool _played = false;

  @override
  void initState() {
    super.initState();
    widget.auth.restore();
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.auth,
      builder: (context, _) => AnimatedSwitcher(
        duration: Motion.of(context, const Duration(milliseconds: 250)),
        child: _screen(),
      ),
    );
  }

  Widget _screen() {
    if (!_played || widget.auth.status == AuthStatus.starting) {
      return SplashScreen(
        key: const ValueKey('opening'),
        onPlayed: () {
          setState(() => _played = true);
          widget.onOpened?.call();
          widget.alerts?.openingPlayed();
        },
      );
    }
    if (widget.auth.status == AuthStatus.locked) {
      return UnlockScreen(key: const ValueKey('locked'), auth: widget.auth);
    }
    if (widget.auth.status == AuthStatus.signedOut) {
      return SignInScreen(key: const ValueKey('signed-out'), auth: widget.auth);
    }
    final user = widget.auth.user!;
    return HomeScreen(
      // The person, the company and every right: any change starts afresh.
      key: ValueKey(('home', user.identity)),
      auth: widget.auth,
      user: user,
      look: widget.look,
      config: widget.config,
      alerts: widget.alerts,
      api: widget.api,
      hrApi: widget.hrApi,
      detailsApi: widget.detailsApi,
      helpApi: widget.helpApi,
      batsiApi: widget.batsiApi,
      links: widget.links,
      camera: widget.camera,
      viewfinder: widget.viewfinder,
      files: widget.files,
      httpClient: widget.httpClient,
    );
  }
}

class MissingConfigScreen extends StatelessWidget {
  const MissingConfigScreen({super.key, required this.missing});

  final List<String> missing;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Center(
            child: Text(
              '${appWords.missingConfig}\nMissing: ${missing.join(', ')}',
              key: const Key('missing-config'),
              textAlign: TextAlign.center,
            ),
          ),
        ),
      ),
    );
  }
}
