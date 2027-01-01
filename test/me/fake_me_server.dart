import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:people_mobile/api/api_client.dart';
import 'package:people_mobile/config/app_config.dart';
import 'package:people_mobile/me/my_details.dart';

/// Made-up numbers. Each is unique so a test can look for it anywhere.
const bankNumber = '7000 111 222 33';
const idNumber = '8801015800084';
const taxNumber = '9876543210';

/// The employee's own routes, answered in memory. Nothing leaves the test.
class FakeMeServer {
  Map<String, dynamic> me = {
    'first_name': 'Zodwa',
    'last_name': 'Ngcobo',
    'preferred_name': null,
    'status': 'ACTIVE',
    'job_title': 'Dispatch Lead',
    'phone': '082 555 0147',
    'address': '14 Bree Street, Cape Town',
    'version': 3,
  };
  List<Map<String, dynamic>> contacts = [
    {
      'name': 'Sizwe Mokoena',
      'relationship': 'Brother',
      'phone': '083 555 0192',
    },
  ];
  Map<String, dynamic> hidden = {
    'bank_account': {'held': true, 'last4': '2233'},
    'id_number': {'held': true, 'last4': '0084'},
    'tax_number': {'held': true, 'last4': '3210'},
  };
  List<Map<String, dynamic>> requests = [];
  List<Map<String, dynamic>> documents = [
    {'type': 'NATIONAL_ID', 'required': true, 'state': 'ACCEPTED'},
    {'type': 'BANK_CONFIRMATION', 'required': true, 'state': 'WITH_HR'},
  ];

  /// What a reveal answers, by field. Null: the made-up number above.
  Map<String, Object?> revealAnswers = {};

  /// "METHOD path" to a status and the raw body to answer with instead.
  final fails = <String, (int, String)>{};
  bool offline = false;

  /// Held until completed: the answer waits.
  Completer<void>? gate;
  Completer<void>? detailsGate;
  Completer<void>? patchGate;

  final calls = <String>[];
  final reveals = <String>[];
  final patches = <Map<String, dynamic>>[];

  /// Decides a save instead of the default (apply and bump the version).
  http.Response Function(Map<String, dynamic> body)? onPatch;

  late final MyDetailsApi api = MyDetailsApi(
    client: ApiClient(
      config: const AppConfig(
        apiBaseUrl: 'https://api.test',
        cognitoRegion: 'r',
        cognitoUserPoolId: 'p',
        cognitoClientId: 'c',
      ),
      tokenProvider: () async => 'token',
      httpClient: MockClient(answer),
    ),
  );

  Map<String, dynamic> record() => {
    'me': me,
    'emergency_contacts': contacts,
    'hidden': hidden,
  };

  http.Response json(int status, Object body) => http.Response.bytes(
    utf8.encode(jsonEncode(body)),
    status,
    headers: {'content-type': 'application/json'},
  );

  /// Also used by other test servers that hand the employee's routes on.
  Future<http.Response> answer(http.Request request) async {
    final key = '${request.method} ${request.url.path}';
    calls.add(key);
    if (offline) throw http.ClientException('offline');
    final fail = fails[key];
    if (fail != null) return http.Response(fail.$2, fail.$1);
    switch (key) {
      case 'GET /v1/me/details':
        if (detailsGate != null) await detailsGate!.future;
        return json(200, record());
      case 'GET /v1/me/requests':
        return json(200, {'requests': requests});
      case 'GET /v1/me/documents':
        return json(200, {'documents': documents});
      case 'POST /v1/me/details/reveal':
        final field = (jsonDecode(request.body) as Map)['field'] as String;
        reveals.add(field);
        if (gate != null) await gate!.future;
        if (revealAnswers.containsKey(field)) {
          return json(200, revealAnswers[field]!);
        }
        return json(200, switch (field) {
          'bank_account' => {
            'field': field,
            'bank': 'Nedbank',
            'branch': '198765',
            'type': 'Cheque',
            'account_number': bankNumber,
          },
          'id_number' => {'field': field, 'value': idNumber},
          _ => {'field': field, 'value': taxNumber},
        });
      case 'PATCH /v1/me/details':
        final body = jsonDecode(request.body) as Map<String, dynamic>;
        patches.add(body);
        if (patchGate != null) await patchGate!.future;
        if (onPatch != null) return onPatch!(body);
        if (body['version'] != me['version']) {
          return json(409, {'error': 'CHANGED', 'latest': record()});
        }
        me = {
          ...me,
          for (final k in ['phone', 'address'])
            if (body.containsKey(k)) k: body[k],
          'version': (me['version'] as int) + 1,
        };
        return json(200, record());
    }
    return http.Response('', 404);
  }
}
