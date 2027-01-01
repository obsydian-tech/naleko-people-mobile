import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:people_mobile/api/api_client.dart';
import 'package:people_mobile/config/app_config.dart';
import 'package:people_mobile/device/links.dart';
import 'package:people_mobile/help/help_api.dart';

/// The help desk routes for an employee, answered in memory. Nothing leaves
/// the test, and no AI is called anywhere.
class FakeHelpServer {
  /// Status for `/today`: 200, 403, 500.
  int today = 200;
  String todayError = 'NOT_OPEN';

  var often = <Map<String, String>>[
    {'id': 'i1', 'title': 'How do I book leave?'},
    {'id': 'i2', 'title': 'Where is my payslip?'},
  ];

  /// Question lines the list gives.
  var questions = <Map<String, dynamic>>[];

  /// What search gives for any words.
  var found = <Map<String, dynamic>>[];
  final items = <String, Map<String, dynamic>>{
    'i1': {
      'id': 'i1',
      'kind': 'question',
      'title': 'How do I book leave?',
      'words': 'Ask your manager, then tell HR.',
    },
    'i2': {
      'id': 'i2',
      'kind': 'article',
      'title': 'Where is my payslip?',
      'words': 'On the first working day.',
    },
  };

  String seen = 'seen-1';
  bool hrReads = true;
  var names = <String>[];

  var people = <Map<String, dynamic>>[
    {
      'name': 'Lindiwe Mokoena',
      'job_title': 'HR lead',
      'phone': '0115550101',
      'email': 'lindiwe@example.test',
      'in_hr': true,
    },
  ];
  bool ccma = true;

  /// Full questions by id.
  final full = <String, Map<String, dynamic>>{};

  bool offline = false;

  /// Path (with method) to a status and the error code to answer with.
  final fails = <String, (int, String)>{};

  /// Set to hold a call open until it is completed.
  final holds = <String, Completer<void>>{};

  /// Every call made, "GET /v1/help-desk/today".
  final calls = <String>[];

  /// Bodies sent with POST, in order.
  final posted = <Map<String, dynamic>>[];

  /// Set when a send is saved but its answer is lost.
  bool loseNextAnswer = false;

  int asked = 0;

  late final HelpApi api = HelpApi(
    client: ApiClient(
      config: const AppConfig(
        apiBaseUrl: 'https://api.test',
        cognitoRegion: 'r',
        cognitoUserPoolId: 'p',
        cognitoClientId: 'c',
      ),
      tokenProvider: () async => 'token',
      httpClient: MockClient(_answer),
    ),
  );

  int count(String start) => calls.where((c) => c.startsWith(start)).length;

  http.Response _json(int status, Object body) => http.Response(
    jsonEncode(body),
    status,
    headers: {'content-type': 'application/json'},
  );

  Map<String, dynamic> readers() => {'hr': hrReads, 'names': names};

  Map<String, dynamic> line(String id, {String? hrLast, String? state}) => {
    'id': id,
    'title': 'Question $id',
    'topic': null,
    'state': state ?? 'WAITING',
    'hr_last': hrLast,
    'closed_by': null,
    'asked_at': null,
    'changed_at': null,
  };

  Map<String, dynamic> question(
    String id, {
    List<Map<String, dynamic>> messages = const [],
    String? afterSend,
    String? hrLast,
    String? state,
  }) => {
    ...line(id, hrLast: hrLast, state: state),
    'extra': <Object>[],
    'reply_by': null,
    'reply_days': null,
    'version': 1,
    'readers': readers(),
    'seen': seen,
    'after_send': afterSend,
    'messages': messages,
  };

  Future<http.Response> _answer(http.Request request) async {
    final path = request.url.path;
    final key = '${request.method} $path';
    calls.add(request.url.hasQuery ? '$key?${request.url.query}' : key);
    if (request.method == 'POST') {
      posted.add(jsonDecode(request.body) as Map<String, dynamic>);
    }
    final hold = holds[key];
    if (hold != null) await hold.future;
    if (offline) throw http.ClientException('offline');
    final fail = fails[key];
    if (fail != null) return _json(fail.$1, {'error': fail.$2});
    final p = path.replaceFirst('/v1/help-desk', '');
    switch ((request.method, p)) {
      case ('GET', '/today'):
        if (today == 403) return _json(403, {'error': todayError});
        if (today != 200) return _json(today, {'error': 'x'});
        return _json(200, {'answers': <Object>[]});
      case ('GET', '/home'):
        return _json(200, {
          'welcome': '',
          'topics': <Object>[],
          'often': often,
        });
      case ('GET', '/search'):
        return _json(200, {'total': found.length, 'items': found});
      case ('GET', '/ask-form'):
        return _json(200, {
          'topics': <Object>[],
          'none': {'readers': readers(), 'seen': seen},
        });
      case ('GET', '/private-contacts'):
        return _json(200, {
          'people': people,
          'outside': ccma ? {'kind': 'ccma'} : null,
        });
      case ('GET', '/questions'):
        return _json(200, {'questions': questions, 'more': false});
      case ('POST', '/questions'):
        final body = posted.last;
        final rid = body['request_id'] as String;
        final repeat = _sent[rid];
        // A repeat is found before `seen` is looked at, as on the server.
        if (repeat == null && body['seen'] != seen) {
          return _json(409, {'error': 'FORM_CHANGED'});
        }
        final id = repeat ?? 'q${++asked}';
        final q =
            full[id] ??
            question(
              id,
              messages: [
                {
                  'id': 'm1',
                  'side': 'asker',
                  'name': 'Me',
                  'at': '2027-01-02T08:00:00Z',
                  'words': body['words'],
                },
              ],
              afterSend: 'HR replies within two working days.',
            );
        full[id] = q;
        _sent[rid] = id;
        if (loseNextAnswer) {
          loseNextAnswer = false;
          throw http.ClientException('lost');
        }
        return _json(repeat == null ? 201 : 200, q);
    }
    final item = RegExp(r'^/items/([^/]+)(/file|/helped)?$').firstMatch(p);
    if (item != null) {
      final id = item.group(1)!;
      if (request.method == 'GET' && item.group(2) == null) {
        final row = items[id];
        return row == null ? _json(404, {'error': 'x'}) : _json(200, row);
      }
      if (item.group(2) == '/file') {
        return _json(200, {
          'url': 'https://files.test/$id.pdf',
          'expires_in': 300,
        });
      }
      return _json(200, {
        'topics': <Object>[],
        'none': {'readers': readers(), 'seen': seen},
      });
    }
    final q = RegExp(r'^/questions/([^/]+)(/reply)?$').firstMatch(p);
    if (q != null) {
      final id = q.group(1)!;
      final row = full[id];
      if (row == null) return _json(404, {'error': 'x'});
      if (q.group(2) == '/reply') {
        final body = posted.last;
        final said = (row['messages'] as List).cast<Map<String, dynamic>>();
        if (!said.any((m) => m['request_id'] == body['request_id'])) {
          said.add({
            'id': 'm${said.length + 1}',
            'side': 'asker',
            'name': 'Me',
            'at': '2027-01-02T09:00:00Z',
            'words': body['words'],
            'request_id': body['request_id'],
          });
        }
        row['after_send'] = 'HR replies within two working days.';
      }
      return _json(200, row);
    }
    return _json(404, {'error': 'x'});
  }

  final _sent = <String, String>{};

  /// HR writes in a question.
  void hrSays(String id, String words, {String kind = 'reply'}) {
    final row = full[id]!;
    (row['messages'] as List).add({
      'id': 'h${(row['messages'] as List).length}',
      'side': 'hr',
      'name': 'Lindiwe',
      'at': '2027-01-02T10:00:00Z',
      'words': words,
    });
    row['hr_last'] = kind;
    row['after_send'] = null;
  }
}

class FakeLinks implements LinkOpener {
  final opened = <Uri>[];
  bool takes = true;

  @override
  Future<bool> open(Uri address) async {
    opened.add(address);
    return takes;
  }
}
