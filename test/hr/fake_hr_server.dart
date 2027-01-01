import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:people_mobile/api/api_client.dart';
import 'package:people_mobile/config/app_config.dart';
import 'package:people_mobile/device/pdf_preview.dart';
import 'package:people_mobile/hr/hr_documents_api.dart';

import '../onboarding/fake_server.dart';

/// HR's document routes on their own address, answered in memory.
class FakeHrServer {
  FakeHrServer() {
    waiting.addAll([
      {
        'document_id': 'doc-1',
        'employee_id': 'emp-1',
        'employee_name': 'Zodwa Ngcobo',
        'document_type': 'NATIONAL_ID',
        'check': 'MATCHES',
      },
      {
        'document_id': 'doc-2',
        'employee_id': 'emp-2',
        'employee_name': 'Sipho Dlamini',
        'document_type': 'BANK_CONFIRMATION',
        'check': 'NEEDS_A_LOOK',
      },
    ]);
  }

  final waiting = <Map<String, dynamic>>[];
  final calls = <String>[];
  final holdNext = <Completer<void>?>[];
  final headers = <String, Map<String, String>>{};
  final bodies = <String, Map<String, dynamic>>{};

  /// Path to a status and words to answer with instead.
  final fails = <String, (int, String)>{};
  String contentType = 'image/jpeg';

  /// Instead of a picture, when set.
  Uint8List? storageBody;

  /// Every request number sent with a decision.
  final keys = <String>[];
  List<Map<String, String>> comparisons = [
    {'field': 'SURNAME', 'result': 'AGREES'},
    {'field': 'ID_NUMBER', 'result': 'DIFFERS'},
  ];

  /// What storage was asked, so a test can see no token went with it.
  final storageHeaders = <Map<String, String>>[];

  /// Set before the first use of [api].
  PdfPreview pdf = const NoPdfPreview();

  late final HrDocumentsApi api = HrDocumentsApi(
    pdf: pdf,
    client: ApiClient(
      config: const AppConfig(
        apiBaseUrl: 'https://documents.test',
        cognitoRegion: 'r',
        cognitoUserPoolId: 'p',
        cognitoClientId: 'c',
      ),
      tokenProvider: () async => 'token',
      httpClient: MockClient(_answer),
    ),
    storage: MockClient((request) async {
      calls.add('GET storage');
      storageHeaders.add(request.headers);
      return http.Response.bytes(storageBody ?? testPhoto(width: 600), 200);
    }),
  );

  Future<http.Response> _answer(http.Request request) async {
    final path = request.url.path;
    final key = '${request.method} $path';
    calls.add(key);
    headers[key] = request.headers;
    if (request.method == 'PATCH') {
      keys.add(request.headers['Idempotency-Key'] ?? '');
    }
    if (request.body.isNotEmpty) {
      bodies[key] = jsonDecode(request.body) as Map<String, dynamic>;
    }
    if (path == '/v1/verifications' &&
        request.method == 'GET' &&
        holdNext.isNotEmpty) {
      final h = holdNext.removeAt(0);
      if (h != null) await h.future;
    }
    final fail = fails[path];
    if (fail != null) return _json(fail.$1, {'error': fail.$2});
    if (path == '/v1/verifications' && request.method == 'GET') {
      return _json(200, {'items': waiting, 'count': waiting.length});
    }
    if (path.endsWith('/review')) {
      final id = path.split('/')[3];
      waiting.removeWhere((w) => w['document_id'] == id);
      return _json(200, {'hr_decision': 'ACCEPTED'});
    }
    if (path.endsWith('/url')) {
      return _json(200, {
        'url': 'https://storage.test/file?signature=abc',
        'file_name': 'id.jpg',
        'content_type': contentType,
        'expires_in': 900,
      });
    }
    if (path.startsWith('/v1/verifications/')) {
      return _json(200, {'comparisons': comparisons});
    }
    return _json(404, {'error': 'Not found'});
  }

  static http.Response _json(int status, Map<String, dynamic> body) =>
      http.Response.bytes(utf8.encode(jsonEncode(body)), status);
}

/// A PDF drawn in memory, answered by the test. Counts what was asked so a
/// test can see the document is let go when the panel closes.
class FakePdfPreview implements PdfPreview {
  FakePdfPreview({
    this.pages = 2,
    this.opens = true,
    this.failPage,
    this.gate,
    this.garbage = false,
  });

  /// Page bytes that are not a picture, when set.
  final bool garbage;

  /// Pages wait for this, when set.
  final Completer<void>? gate;

  final int pages;
  final bool opens;

  /// The page (from 0) that cannot be drawn, when set.
  final int? failPage;

  final openedWith = <Uint8List>[];
  int closed = 0;
  final pagesAsked = <int>[];

  @override
  bool get available => true;

  @override
  Future<PdfPages?> open(Uint8List bytes) async {
    openedWith.add(Uint8List.fromList(bytes));
    return opens ? _FakePages(this) : null;
  }
}

class _FakePages implements PdfPages {
  _FakePages(this.owner);

  final FakePdfPreview owner;

  @override
  int get count => owner.pages;

  @override
  Future<Uint8List?> page(int index, {required int width}) async {
    owner.pagesAsked.add(index);
    await owner.gate?.future;
    if (owner.failPage == index) return null;
    if (owner.garbage) return Uint8List.fromList([1, 2, 3, 4, 5]);
    return testPhoto(width: 300);
  }

  @override
  Future<void> close() async => owner.closed++;
}
