import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:image/image.dart' as img;
import 'package:material_ui/material_ui.dart';
import 'package:people_mobile/api/api_client.dart';
import 'package:people_mobile/config/app_config.dart';
import 'package:people_mobile/device/camera.dart';
import 'package:people_mobile/device/files.dart';
import 'package:people_mobile/device/viewfinder.dart';
import 'package:people_mobile/onboarding/onboarding_api.dart';

/// The new-starter routes, answered in memory. Nothing leaves the test.
class FakeServer {
  bool consented = false;
  String idState = 'NOT_UPLOADED';

  /// Whether the server lists the ID as required (NH-541 S-3).
  bool idRequired = true;
  final idFiles = <Map<String, dynamic>>[];

  /// The server lists a sent file a little later, once it starts reading it.
  void catchUp([String state = 'WITH_HR']) {
    idState = state;
    idFiles.add({'state': state});
  }

  String version = '2026-11-1';

  /// The date the documents are due, and HR's reason on a sent-back ID.
  String? documentsDue;

  /// Another required document the person still owes.
  bool bankOwed = true;

  /// The bank letter's own state, when a test needs one the flag cannot say,
  /// and the files the server lists for it.
  String? bankState;
  final bankFiles = <Map<String, dynamic>>[];

  /// Extra documents the server lists after the ID and the bank letter, and
  /// whether a bank change is with HR.
  final otherDocs = <Map<String, dynamic>>[];
  bool bankChangeWaiting = false;

  /// Path to a status and error words to answer with instead.
  final fails = <String, (int, String)>{};
  bool offline = false;
  bool storageFails = false;

  /// NH-541 part 2: every link asked for, in order, and every file stored.
  final linksAsked = <Map<String, dynamic>>[];
  final storedAll = <Uint8List>[];

  /// The next N files that go to storage are answered with a fault.
  int storageFaults = 0;

  /// The next N links are not answered at all (no connection).
  int linkFaults = 0;

  /// A file that fails to be answered but still arrives: the server lists it.
  bool arriveOnFault = false;

  /// Held until the test lets them go: the first link, the first file.
  final holdLink = <Completer<void>>[];
  final holdStorage = <Completer<void>>[];
  int _putting = 0;

  /// Most files that were on their way to storage at once.
  int mostAtOnce = 0;

  final calls = <String>[];
  final holdNext = <Completer<void>?>[];
  Map<String, dynamic>? linkAsked;
  Uint8List? stored;
  Map<String, String>? storedHeaders;

  late final OnboardingApi api = OnboardingApi(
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
    storage: MockClient(_store),
  );

  Future<http.Response> _store(http.Request request) async {
    calls.add('PUT storage');
    _putting++;
    if (_putting > mostAtOnce) mostAtOnce = _putting;
    try {
      if (holdStorage.isNotEmpty) await holdStorage.removeAt(0).future;
      if (offline || storageFails) return http.Response('no', 403);
      if (storageFaults > 0) {
        storageFaults--;
        if (arriveOnFault) {
          final type = linksAsked.last['documentType'];
          if (type == 'BANK_CONFIRMATION') bankFiles.add({'state': 'WITH_HR'});
          if (type == 'NATIONAL_ID') idFiles.add({'state': 'WITH_HR'});
        }
        return http.Response('no', 500);
      }
      stored = request.bodyBytes;
      storedAll.add(request.bodyBytes);
      storedHeaders = request.headers;
      return http.Response('', 200);
    } finally {
      _putting--;
    }
  }

  Future<http.Response> _answer(http.Request request) async {
    final path = request.url.path;
    calls.add('${request.method} $path');
    if (path == '/v1/me/documents' && holdNext.isNotEmpty) {
      final h = holdNext.removeAt(0);
      if (h != null) await h.future;
    }
    if (offline) throw http.ClientException('offline');
    final fail = fails[path];
    if (fail != null) return _json(fail.$1, {'error': fail.$2});
    switch (path) {
      case '/v1/me':
        return _json(200, {
          'firstName': 'Thandi',
          'documentsDue': ?documentsDue,
          'notice': {
            'version': version,
            'title': 'Declaration and consent',
            'intro': 'Before you upload your documents, read and accept the following.',
            'terms': [
              {
                'icon': 'x',
                'term': 'Your documents',
                'text': 'Everything you upload is real and belongs to you.',
              },
            ],
            'full': [
              {
                'heading': 'Who is responsible',
                'text': 'Sunbird Bakery is responsible.',
              },
            ],
          },
          'consent': consented ? {'version': version} : null,
        });
      case '/v1/me/consent':
        if (jsonDecode(request.body)['version'] != version) {
          return _json(409, {
            'error': 'The notice has changed. Read it again.',
          });
        }
        consented = true;
        return _json(201, {'version': version});
      case '/v1/me/documents':
        return _json(200, {
          'documents': [
            {
              'type': 'NATIONAL_ID',
              'required': idRequired,
              'state': idState,
              'files': idFiles,
            },
            {
              'type': 'BANK_CONFIRMATION',
              'required': true,
              'state': bankState ?? (bankOwed ? 'NOT_UPLOADED' : 'ACCEPTED'),
              'files': bankFiles,
            },
            ...otherDocs,
          ],
        });
      case '/v1/me/requests':
        return _json(200, {
          'requests': [
            if (bankChangeWaiting)
              {
                'request_id': 'r1',
                'request_type': 'bank_account',
                'status': 'waiting',
              },
          ],
        });
      case '/v1/me/documents/upload-url':
        if (holdLink.isNotEmpty) await holdLink.removeAt(0).future;
        if (linkFaults > 0) {
          linkFaults--;
          throw http.ClientException('no signal');
        }
        linkAsked = jsonDecode(request.body) as Map<String, dynamic>;
        linksAsked.add(linkAsked!);
        return _json(200, {
          'url': 'https://storage.test/put',
          'headers': {'Content-Type': linkAsked!['contentType']},
        });
    }
    return _json(404, {'error': 'Not found'});
  }

  static http.Response _json(int status, Map<String, dynamic> body) =>
      http.Response.bytes(utf8.encode(jsonEncode(body)), status);
}

/// A made-up card with lines of "writing": sharp unless blurred or dimmed.
Uint8List testPhoto({int blur = 0, double light = 1, int width = 1200}) {
  final height = width * 3 ~/ 4;
  var p = img.Image(width: width, height: height);
  img.fill(p, color: img.ColorRgb8(120, 100, 80));
  img.fillRect(
    p,
    x1: width ~/ 6,
    y1: height ~/ 5,
    x2: width * 5 ~/ 6,
    y2: height * 4 ~/ 5,
    color: img.ColorRgb8(235, 235, 228),
  );
  for (var y = height ~/ 4; y < height * 3 ~/ 4; y += 28) {
    for (var x = width ~/ 5; x < width * 4 ~/ 5; x += 14) {
      img.fillRect(
        p,
        x1: x,
        y1: y,
        x2: x + 5,
        y2: y + 12,
        color: img.ColorRgb8(30, 30, 40),
      );
    }
  }
  if (blur > 0) p = img.gaussianBlur(p, radius: blur);
  if (light != 1) {
    for (final px in p) {
      px
        ..r = px.r * light
        ..g = px.g * light
        ..b = px.b * light;
    }
  }
  return img.encodeJpg(p, quality: 92);
}

class FakePhotos implements Camera {
  Uint8List? next;
  int swept = 0;

  @override
  Future<Uint8List?> takePhoto() async => next;

  @override
  Future<Uint8List?> choosePhoto() async => next;

  @override
  Future<void> sweep() async => swept++;
}

/// The live camera: the shutter gives [next].
class FakeShots implements Viewfinder {
  Uint8List? next;
  bool refused = false;

  /// What the last start asked for.
  bool? highest;

  @override
  Future<void> start({bool highest = false}) async {
    this.highest = highest;
    if (refused) throw CameraRefused();
  }

  @override
  Widget preview() => const SizedBox.shrink();

  @override
  Future<Uint8List> shoot() async => next!;

  @override
  Future<void> stop() async {}
}

class FakeChooser implements FileChooser {
  ChosenFile? next;

  @override
  Future<ChosenFile?> chooseFile() async => next;
}
