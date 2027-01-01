import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:people_mobile/api/api_client.dart';
import 'package:people_mobile/batsi/batsi_api.dart';
import 'package:people_mobile/batsi/batsi_models.dart';
import 'package:people_mobile/config/app_config.dart';

const _config = AppConfig(
  apiBaseUrl: 'https://main.test',
  agentApiBaseUrl: 'https://agent.test',
  cognitoRegion: 'r',
  cognitoUserPoolId: 'p',
  cognitoClientId: 'c',
);

class _Seen {
  final requests = <http.Request>[];
}

HttpBatsiApi _api(
  _Seen seen,
  FutureOr<http.Response> Function(http.Request r, int n) answer, {
  Future<String?> Function()? renew,
  Duration limit = const Duration(seconds: 35),
}) {
  final client = MockClient((r) async {
    seen.requests.add(r);
    return answer(r, seen.requests.length);
  });
  ApiClient make(AppConfig c) => ApiClient(
    config: c,
    tokenProvider: () async => 'old',
    httpClient: client,
  );
  return HttpBatsiApi(
    main: make(_config),
    batsi: make(_config.forBatsi),
    renewToken: renew,
    answerLimit: limit,
  );
}

http.Response _json(int code, Object body, {Map<String, String>? headers}) =>
    http.Response(jsonEncode(body), code, headers: headers ?? const {});

Future<AskOutcome> _ask(HttpBatsiApi api, {Door door = Door.onboarding}) =>
    api.ask(door: door, message: 'Hi', screenContext: const {'view': 'today'});

void main() {
  test(
    'each door has its own address, and the body is what the web sends',
    () async {
      final seen = _Seen();
      final api = _api(
        seen,
        (r, n) => _json(200, {'message': 'Hello', 'chatId': 'c1'}),
      );
      await api.ask(
        door: Door.onboarding,
        message: 'Hi',
        chatId: 'c0',
        screenContext: const {'view': 'person', 'employeeId': 'e1'},
      );
      await _ask(api, door: Door.recruitment);
      expect(
        seen.requests[0].url.toString(),
        'https://agent.test/agent/v1/ai-chat',
      );
      expect(
        seen.requests[1].url.toString(),
        'https://agent.test/agent/v1/talentflow/chat',
      );
      final body = jsonDecode(seen.requests[0].body) as Map;
      expect(body, {
        'message': 'Hi',
        'chatId': 'c0',
        'screenContext': {'view': 'person', 'employeeId': 'e1'},
      });
      // No company, no request number (step B).
      expect(jsonDecode(seen.requests[1].body), isNot(contains('chatId')));
      expect(seen.requests[0].headers['Authorization'], 'Bearer old');
    },
  );

  test('every row of 4.6', () async {
    Future<AskOutcome> with_(http.Response r) async =>
        _ask(_api(_Seen(), (_, _) => r));
    expect(await with_(_json(403, {'error': 'Forbidden'})), isA<Refused>());
    expect(
      ((await with_(
        _json(403, {'error': 'Company paused'}),
      )) as Refused).paused,
      isTrue,
    );
    expect(await with_(_json(404, {'error': 'Not found'})), isA<ChatMissing>());
    expect(await with_(_json(500, {'error': 'x'})), isA<CouldNot>());
    expect(await with_(_json(502, {'error': 'x'})), isA<CouldNot>());
    expect(await with_(_json(503, {'error': 'x'})), isA<Lost>());
    expect(await with_(_json(504, {'error': 'x'})), isA<Lost>());
    expect(await with_(http.Response('not json', 200)), isA<CouldNot>());
  });

  test(
    '429 with retryAfter is seconds, rounded up to minutes, at least 1',
    () async {
      Future<AskOutcome> limit(Object? retry) => _ask(
        _api(
          _Seen(),
          (_, _) => _json(429, {'error': 'Rate limit', 'retryAfter': ?retry}),
        ),
      );
      expect(((await limit(61)) as HourlyLimit).minutes, 2);
      expect(((await limit(60)) as HourlyLimit).minutes, 1);
      expect(((await limit(1)) as HourlyLimit).minutes, 1);
      expect(((await limit(0)) as HourlyLimit).minutes, 1);
      expect(((await limit(1800)) as HourlyLimit).minutes, 30);
      // No retryAfter: the gateway is busy, not the person's limit.
      expect(await limit(null), isA<CouldNot>());
    },
  );

  test(
    'a 401 renews the sign-in once and asks again with the new one',
    () async {
      final seen = _Seen();
      var renewed = 0;
      final api = _api(
        seen,
        (r, n) => n == 1
            ? _json(401, {'error': 'Unauthorized'})
            : _json(200, {'message': 'Hello', 'chatId': 'c1'}),
        renew: () async {
          renewed++;
          return 'new';
        },
      );
      expect(await _ask(api), isA<Answered>());
      expect(renewed, 1);
      expect(seen.requests[1].headers['Authorization'], 'Bearer new');
    },
  );

  test('a second 401 ends in the plain error, no loop, no sign-out', () async {
    final seen = _Seen();
    var renewed = 0;
    final api = _api(
      seen,
      (r, n) => _json(401, {'error': 'Unauthorized'}),
      renew: () async {
        renewed++;
        return 'new';
      },
    );
    expect(await _ask(api), isA<SignInRefused>());
    expect(renewed, 1);
    expect(seen.requests, hasLength(2));
  });

  test('no answer in time is lost, not an error', () async {
    final api = _api(
      _Seen(),
      (_, _) => Completer<http.Response>().future,
      limit: const Duration(milliseconds: 20),
    );
    expect(await _ask(api), isA<Lost>());
  });

  test('offline only when the connection certainly never opened', () async {
    Future<AskOutcome> boom(Object e) => _ask(_api(_Seen(), (_, _) => throw e));
    expect(
      await boom(const SocketException('Failed host lookup: agent.test')),
      isA<Offline>(),
    );
    expect(
      await boom(const SocketException('Connection reset by peer')),
      isA<Lost>(),
    );
    expect(await boom(http.ClientException('cut off')), isA<Lost>());
  });

  test('the list, a chat, and deletes use the chats routes', () async {
    final seen = _Seen();
    final api = _api(seen, (r, n) {
      if (r.method == 'DELETE') return _json(200, {'deleted': true});
      if (r.url.path == '/v1/chats') {
        return _json(200, {
          'chats': [
            {
              'chatId': 'c1',
              'title': 'Who is late?',
              'updated': '2027-01-01T10:00:00.000Z',
              'assistant': 'recruitment',
            },
          ],
          'nextToken': 'abc def',
        });
      }
      return _json(200, {
        'chatId': 'c1',
        'title': 'T',
        'messages': [
          {'role': 'person', 'text': 'Hi'},
          {'role': 'batsi', 'text': 'Hello'},
        ],
      });
    });
    final page = await api.listChats(next: 'x y');
    expect(page.chats.single.door, Door.recruitment);
    expect(page.next, 'abc def');
    expect(seen.requests.last.url.query, 'nextToken=x+y');
    expect((await api.getChat('c1')).messages, hasLength(2));
    await api.deleteChat('c1');
    await api.deleteAll();
    expect(seen.requests.map((r) => '${r.method} ${r.url.path}').toList(), [
      'GET /v1/chats',
      'GET /v1/chats/c1',
      'DELETE /v1/chats/c1',
      'DELETE /v1/chats',
    ]);
  });

  test('modules come from the company address, and failure is null', () async {
    final seen = _Seen();
    final api = _api(
      seen,
      (_, _) => _json(200, {
        'modules': ['onboarding', 'ask_batsi'],
      }),
    );
    final m = (await api.modules())!;
    expect(m.askBatsi, isTrue);
    expect(m.recruitment, isFalse);
    expect(seen.requests.single.url.host, 'main.test');
    expect(await _api(_Seen(), (_, _) => _json(500, {})).modules(), isNull);
    expect(
      await _api(_Seen(), (_, _) => _json(200, {'modules': 'no'})).modules(),
      isNull,
    );
  });
}
