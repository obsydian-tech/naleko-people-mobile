import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:people_mobile/alerts/alert_phone.dart';
import 'package:people_mobile/alerts/alerts_controller.dart';
import 'package:people_mobile/alerts/phones_api.dart';
import 'package:people_mobile/api/api_client.dart';
import 'package:people_mobile/auth/auth_controller.dart';
import 'package:people_mobile/auth/session_store.dart';
import 'package:people_mobile/config/app_config.dart';

import '../auth/fakes.dart';

const testConfig = AppConfig(
  apiBaseUrl: 'https://api.test',
  cognitoRegion: 'r',
  cognitoUserPoolId: 'p',
  cognitoClientId: 'c',
);

extension TestConfig on AppConfig {
  AppConfig copyWithDocuments(String url) => AppConfig(
    apiBaseUrl: apiBaseUrl,
    cognitoRegion: cognitoRegion,
    cognitoUserPoolId: cognitoUserPoolId,
    cognitoClientId: cognitoClientId,
    documentApiBaseUrl: url,
  );
}

/// A made-up phone: nothing here reaches Apple.
class FakeAlertPhone implements AlertPhone {
  FakeAlertPhone({this.permission = AlertPermission.on});

  @override
  bool supported = true;

  AlertPermission permission;

  /// What asking gives.
  AlertPermission answer = AlertPermission.on;
  PhoneToken? next = const PhoneToken('tok-1', 'live');

  /// Set to make the phone's code wait.
  Completer<PhoneToken?>? tokenHold;

  int asked = 0;
  int tokensAsked = 0;
  int stopped = 0;
  int cleared = 0;
  int settingsOpened = 0;
  final early = <AlertResponse>[];

  final _taps = StreamController<AlertResponse>.broadcast();
  final _newTokens = StreamController<void>.broadcast();
  final _arrived = StreamController<void>.broadcast();

  void tap(AlertResponse r) => _taps.add(r);
  void giveNewToken() => _newTokens.add(null);
  void arrive() => _arrived.add(null);

  @override
  Future<AlertPermission> status() async => permission;

  @override
  Future<AlertPermission> ask() async {
    asked++;
    permission = answer;
    return answer;
  }

  @override
  Future<PhoneToken?> token() {
    tokensAsked++;
    return tokenHold?.future ?? Future.value(next);
  }

  @override
  Future<void> stop() async => stopped++;

  @override
  Future<void> clearShown() async => cleared++;

  @override
  Future<void> openSettings() async => settingsOpened++;

  @override
  Future<List<AlertResponse>> takeTaps() async {
    final got = [...early];
    early.clear();
    return got;
  }

  @override
  Stream<AlertResponse> get taps => _taps.stream;
  @override
  Stream<void> get newTokens => _newTokens.stream;
  @override
  Stream<void> get arrived => _arrived.stream;
}

/// One request the phone routes saw.
class PhoneCall {
  PhoneCall(this.method, this.path, this.token, this.body);

  final String method;
  final String path;

  /// The bearer token that went with it.
  final String? token;
  final Map<String, dynamic> body;
}

/// The two phone routes, answered in memory.
class FakePhonesServer {
  final calls = <PhoneCall>[];

  /// Path to the status it answers with.
  final answers = <String, int>{};

  /// Set to make a path wait.
  final holds = <String, Completer<void>>{};
  bool offline = false;

  late final http.Client client = MockClient((request) async {
    final path = request.url.path;
    calls.add(
      PhoneCall(
        request.method,
        path,
        request.headers['Authorization']?.replaceFirst('Bearer ', ''),
        request.body.isEmpty
            ? const {}
            : jsonDecode(request.body) as Map<String, dynamic>,
      ),
    );
    if (offline) throw http.ClientException('offline');
    final hold = holds[path];
    if (hold != null) await hold.future;
    final status = answers[path] ?? 200;
    return http.Response(
      jsonEncode(status == 200 ? {'registered': true} : {'error': 'no'}),
      status,
    );
  });

  PhonesApi apiFor(TokenProvider token) => PhonesApi(
    ApiClient(config: testConfig, tokenProvider: token, httpClient: client),
  );

  Iterable<PhoneCall> get puts => calls.where((c) => c.method == 'PUT');
  Iterable<PhoneCall> get removes =>
      calls.where((c) => c.path == '/v1/me/phones/remove');
}

/// Everything a test of the alerts needs, made once.
class Rig {
  Rig({
    String email = 'test@example.com',
    List<String> groups = const ['employee'],
    AlertPermission permission = AlertPermission.on,
    FakeLock? appLock,
    DateTime Function()? clock,
    Duration? expiresIn,
  }) : now = clock ?? DateTime.now {
    phone = FakeAlertPhone(permission: permission);
    lock = appLock ?? FakeLock();
    gateway = FakeGateway(
      fakeIdToken(
        email: email,
        groups: groups,
        expires: now().add(expiresIn ?? const Duration(hours: 1)),
      ),
    );
    store = MemorySessionStore();
    auth = AuthController(
      gateway: gateway,
      store: store,
      lock: lock,
      clock: now,
    );
    alerts = AlertsController(
      auth: auth,
      phone: phone,
      apiFor: server.apiFor,
      clock: now,
    );
  }

  final DateTime Function() now;
  late final FakeAlertPhone phone;
  late final FakeLock lock;
  late final FakeGateway gateway;
  late final MemorySessionStore store;
  late final AuthController auth;
  late final AlertsController alerts;
  final server = FakePhonesServer();
}

AlertResponse tapOf(
  String kind, {
  String? id = 'doc-1',
  String alertId = 'alert-1',
  String action = 'default',
  Map<String, Object?> extra = const {},
}) => AlertResponse(
  alertId: alertId,
  action: action,
  data: {'kind': kind, 'document_id': ?id, ...extra},
);
