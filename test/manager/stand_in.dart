import 'dart:async';
import 'dart:convert';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:people_mobile/auth/auth_controller.dart';
import 'package:people_mobile/auth/session_store.dart';
import 'package:people_mobile/config/app_config.dart';
import 'package:people_mobile/hr/hr_documents_api.dart';
import 'package:people_mobile/main.dart';

import '../auth/fakes.dart';
import '../me/fake_me_server.dart';
import '../onboarding/fake_server.dart';

const apiHost = 'api.test';
const talentHost = 'talent.test';

/// The server, in memory: every call that leaves the phone is written down,
/// with the host it went to. Made-up names only.
class StandIn {
  /// "host METHOD /path?query", in the order they were made.
  final calls = <String>[];

  /// What GET /v1/company/modules says. Null: the read fails (500).
  List<String>? modules = ['recruitment'];

  /// GET /v1/feedback-due.
  List<Map<String, dynamic>> feedback = [];
  bool feedbackMore = false;

  /// One list per page of /v1/candidates, /v1/offers and /v1/people/requests.
  List<List<Map<String, dynamic>>> candidatePages = [[]];
  List<List<Map<String, dynamic>>> offerPages = [[]];
  List<List<Map<String, dynamic>>> requestPages = [[]];

  /// Path prefix -> status the server answers instead.
  final status = <String, int>{};

  /// Path prefixes answered with something that is not JSON.
  final garbage = <String>{};

  /// Path prefixes that never answer.
  final hang = <String>{};

  /// The employee's own details routes, when a test needs them.
  FakeMeServer? me;

  /// What the help desk's "today" says: 200 open, 403 closed.
  int helpStatus = 200;

  late final http.Client client = MockClient((request) async {
    final where =
        '${request.url.host} ${request.method} '
        '${request.url.path}${request.url.hasQuery ? '?${request.url.query}' : ''}';
    calls.add(where);
    final path = request.url.path;
    bool hit(Iterable<String> set) => set.any(path.startsWith);
    if (hit(hang)) return Completer<http.Response>().future;
    if (hit(garbage)) return http.Response('not json', 200);
    for (final e in status.entries) {
      if (path.startsWith(e.key)) {
        return http.Response(jsonEncode({'error': 'no'}), e.value);
      }
    }
    http.Response ok(Object body) => http.Response(
      jsonEncode(body),
      200,
      headers: {'content-type': 'application/json'},
    );
    if (me != null &&
        (path == '/v1/me/details' ||
            path.startsWith('/v1/me/details/') ||
            path == '/v1/me/requests' ||
            path == '/v1/me/documents')) {
      return me!.answer(request);
    }
    if (path == '/v1/company') return ok({});
    if (path == '/v1/company/modules') {
      final m = modules;
      return m == null ? http.Response('{}', 500) : ok({'modules': m});
    }
    if (path == '/v1/help-desk/today') {
      return helpStatus == 200
          ? ok({})
          : http.Response(jsonEncode({'error': 'NO_RECORD'}), helpStatus);
    }
    if (path.startsWith('/v1/help-desk')) return ok({'often': [], 'items': []});
    if (path == '/v1/feedback-due') {
      return ok({'items': feedback, 'more': feedbackMore});
    }
    if (path == '/v1/candidates') {
      return _page(request, candidatePages, 'candidates', 'nextToken', ok);
    }
    if (path == '/v1/offers') {
      return _page(request, offerPages, 'offers', 'nextToken', ok);
    }
    if (path == '/v1/people/requests') {
      return _page(request, requestPages, 'requests', 'next', ok);
    }
    return http.Response(jsonEncode({'error': 'none'}), 404);
  });

  http.Response _page(
    http.Request request,
    List<List<Map<String, dynamic>>> pages,
    String rows,
    String token,
    http.Response Function(Object) ok,
  ) {
    final at = int.tryParse(request.url.queryParameters[token] ?? '0') ?? 0;
    return ok({rows: pages[at], if (at + 1 < pages.length) token: '${at + 1}'});
  }

  /// Calls that reached a path starting with [prefix].
  List<String> to(String prefix) => [
    for (final c in calls)
      if (c.split(' ')[2].startsWith(prefix)) c,
  ];
}

Map<String, dynamic> candidate(
  String id,
  String name, {
  String? due,
  String? since,
}) => {
  'id': id,
  'name': name,
  'stage': 'INTERVIEW',
  'due_at': due,
  'stage_entered_at': since,
};

Map<String, dynamic> offer(String id, String name, {bool mine = false}) => {
  'offer_id': id,
  'candidate_name': name,
  'state': 'WAITING_APPROVAL',
  'drafted_by_me': mine,
};

Map<String, dynamic> request(
  String id,
  String name,
  String type, {
  String at = '2027-01-01T08:00:00Z',
}) => {
  'person_id': 'p-$id',
  'request_id': id,
  'request_type': type,
  'display_name': name,
  'created_at': at,
};

Map<String, dynamic> feedbackRow(
  String id,
  String first,
  String last, {
  String? due,
}) => {
  'interview_id': id,
  'candidate_first': first,
  'candidate_last': last,
  'due_at': due,
};

/// A signed-in app over the stand-in server.
class Harness {
  Harness(this.tester, this.server);

  final WidgetTester tester;
  final StandIn server;
  late AuthController auth;
  late FakeGateway gateway;
  DateTime now = DateTime.now();

  static const config = AppConfig(
    apiBaseUrl: 'https://$apiHost',
    cognitoRegion: 'r',
    cognitoUserPoolId: 'p',
    cognitoClientId: 'c',
    talentFlowApiBaseUrl: 'https://$talentHost',
  );

  String tokenFor(
    List<String> groups, {
    String email = 'person@example.com',
    String? tenant = 'ten_aaaaaaaaaaaaaaaaaaaaaaaaaa',
    String? first = 'Ayanda',
    bool paused = false,
  }) => fakeIdToken(
    email: email,
    groups: groups,
    tenantId: tenant,
    firstName: first,
    lastName: 'Test',
    paused: paused,
    expires: now.add(const Duration(hours: 1)),
  );

  Future<void> start(
    List<String> groups, {
    AppConfig? withConfig,
    FakeServer? mine,
    Size size = const Size(1170, 2532),
    String? tenant = 'ten_aaaaaaaaaaaaaaaaaaaaaaaaaa',
    HrDocumentsApi? hrApi,
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    tester.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
    gateway = FakeGateway(tokenFor(groups, tenant: tenant));
    auth = AuthController(
      gateway: gateway,
      store: MemorySessionStore(),
      lock: FakeLock(),
      clock: () => now,
    );
    await tester.pumpWidget(
      NalekoPeopleApp(
        config: withConfig ?? config,
        auth: auth,
        httpClient: server.client,
        onboardingApi: mine?.api,
        hrApi: hrApi,
      ),
    );
    await tester.pumpAndSettle();
    await auth.signIn('person@example.com', 'pw');
    await tester.pumpAndSettle();
  }

  /// The person's rights change at the next renewal: time passes, the sign-in
  /// service answers with a new token, and the app renews on its next call.
  Future<void> renewWith(String newToken) async {
    gateway.idToken = newToken;
    now = now.add(const Duration(hours: 2));
    await auth.idToken();
    await tester.pumpAndSettle();
  }

  bool shows(String text) => find.text(text).evaluate().isNotEmpty;
  Finder text(String t) => find.text(t);
}
