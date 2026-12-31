import 'dart:async';
import 'dart:typed_data';

import 'package:http/http.dart' as http;

import '../api/api_client.dart';

/// The privacy notice exactly as the server sends it.
class Notice {
  const Notice({
    required this.version,
    required this.title,
    required this.intro,
    required this.terms,
    required this.full,
  });

  factory Notice.fromJson(Map<String, dynamic> json) => Notice(
    version: json['version'] as String,
    title: json['title'] as String,
    intro: json['intro'] as String,
    terms: [
      for (final t in json['terms'] as List)
        (term: t['term'] as String, text: t['text'] as String),
    ],
    full: [
      for (final s in json['full'] as List)
        (heading: s['heading'] as String, text: s['text'] as String),
    ],
  );

  final String version;
  final String title;
  final String intro;
  final List<({String term, String text})> terms;
  final List<({String heading, String text})> full;
}

/// Where the person's own ID document stands.
enum IdState { notNeeded, notUploaded, sentBack, withHr, accepted }

class MyOnboarding {
  const MyOnboarding({
    required this.notice,
    required this.consented,
    required this.id,
    this.idFiles = 0,
    this.due,
    this.reason,
    this.othersOwed = false,
  });

  final Notice notice;
  final bool consented;

  final IdState id;

  /// When the required documents are due, YYYY-MM-DD.
  final String? due;

  /// Why HR sent the newest ID back, in HR's words.
  final String? reason;

  /// Another required document is still the person's to send.
  final bool othersOwed;

  /// How many ID files the server lists. It lists a new one only once it has
  /// started reading it, a little after it arrived.
  final int idFiles;

  MyOnboarding withId(IdState id) => MyOnboarding(
    notice: notice,
    consented: consented,
    id: id,
    idFiles: idFiles,
    due: due,
    reason: reason,
    othersOwed: othersOwed,
  );
}

/// The server said no, in words meant for the person.
class Refused implements Exception {
  const Refused(this.words);
  final String words;
}

/// The company is paused: nothing can be changed.
class Paused implements Exception {
  const Paused();
}

/// No answer, a server fault, or a session that could not be renewed. Trying
/// again can help.
class NotReached implements Exception {
  const NotReached();
}

/// The notice changed since it was shown.
class NoticeChanged implements Exception {
  const NoticeChanged();
}

/// The person's own new-starter routes, the same the web uses.
class OnboardingApi {
  OnboardingApi({
    required this.client,
    http.Client? storage,
    this.timeout = const Duration(seconds: 30),
    this.uploadTimeout = const Duration(minutes: 2),
  }) : _storage = storage ?? http.Client();

  final ApiClient client;

  /// For the file itself, which goes straight to storage on a signed link and
  /// never carries the sign-in token.
  final http.Client _storage;
  final Duration timeout;
  final Duration uploadTimeout;

  Future<MyOnboarding> load() async {
    final me = await _call(() => client.getJson('/v1/me'));
    final notice = Notice.fromJson(me['notice'] as Map<String, dynamic>);
    final documents = await _call(() => client.getJson('/v1/me/documents'));
    final list = documents['documents'] as List;
    return MyOnboarding(
      notice: notice,
      consented: me['consent'] != null,
      id: _idState(list),
      idFiles: _idFiles(list),
      due: me['documentsDue'] as String?,
      reason: _reason(list),
      othersOwed: list.any(
        (d) =>
            d['type'] != 'NATIONAL_ID' &&
            d['required'] == true &&
            (d['state'] == 'NOT_UPLOADED' || d['state'] == 'SENT_BACK'),
      ),
    );
  }

  Future<void> accept(String version) async {
    try {
      await client
          .postJson('/v1/me/consent', {'version': version})
          .timeout(timeout);
    } on ApiException catch (e) {
      if (e.statusCode == 409) throw const NoticeChanged();
      throw _meaning(e);
    } catch (_) {
      throw const NotReached();
    }
  }

  /// Asks for a 15 minute link and puts the file to it: a JPEG, or a PDF. A
  /// new try asks for a new link.
  Future<void> sendId(Uint8List bytes, {bool pdf = false}) async {
    final type = pdf ? 'application/pdf' : 'image/jpeg';
    final link = await _call(
      () => client.postJson('/v1/me/documents/upload-url', {
        'documentType': 'NATIONAL_ID',
        'fileName': pdf ? 'national-id.pdf' : 'national-id.jpg',
        'contentType': type,
        'fileSize': bytes.length,
      }),
    );
    final url = Uri.tryParse('${link['url']}');
    if (url == null || url.scheme != 'https') throw const NotReached();
    final headers = <String, String>{
      for (final h
          in (link['headers'] as Map? ?? {'Content-Type': type}).entries)
        '${h.key}': '${h.value}',
    };
    final http.Response answer;
    try {
      answer = await _storage
          .put(url, headers: headers, body: bytes)
          .timeout(uploadTimeout);
    } catch (_) {
      throw const NotReached();
    }
    if (answer.statusCode < 200 || answer.statusCode >= 300) {
      throw const NotReached();
    }
  }

  Future<Map<String, dynamic>> _call(
    Future<Map<String, dynamic>> Function() request,
  ) async {
    try {
      return await request().timeout(timeout);
    } on ApiException catch (e) {
      throw _meaning(e);
    } catch (_) {
      throw const NotReached();
    }
  }

  static Exception _meaning(ApiException e) {
    if (![400, 403, 404].contains(e.statusCode)) return const NotReached();
    final words = e.words;
    if (e.statusCode == 403 && words == 'Company paused') return const Paused();
    return words == null ? const NotReached() : Refused(words);
  }

  static int _idFiles(List documents) {
    for (final d in documents) {
      if (d['type'] == 'NATIONAL_ID') return (d['files'] as List?)?.length ?? 0;
    }
    return 0;
  }

  /// The newest sent-back ID's reason. The server lists the newest first.
  static String? _reason(List documents) {
    for (final d in documents) {
      if (d['type'] != 'NATIONAL_ID') continue;
      for (final f in d['files'] as List? ?? const []) {
        if (f['state'] == 'SENT_BACK') return f['reason'] as String?;
      }
    }
    return null;
  }

  static IdState _idState(List documents) {
    for (final d in documents) {
      if (d['type'] != 'NATIONAL_ID') continue;
      return switch (d['state']) {
        'WITH_HR' => IdState.withHr,
        'ACCEPTED' => IdState.accepted,
        'SENT_BACK' => IdState.sentBack,
        _ => d['required'] == true ? IdState.notUploaded : IdState.notNeeded,
      };
    }
    return IdState.notNeeded;
  }
}
