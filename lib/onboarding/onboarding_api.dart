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

/// Where one of the person's own documents stands, as the person sees it. A
/// file still being read counts as sent.
enum DocState { notUploaded, sentBack, withHr, accepted }

/// One of the four documents: the real type, whether it is required, where it
/// stands, and for a sent-back one HR's reason and name (never an email).
class MyDocument {
  const MyDocument({
    required this.type,
    required this.required,
    required this.state,
    this.reason,
    this.returnedBy,
    this.files = 0,
  });

  final String type;
  final bool required;
  final DocState state;

  /// How many files the server lists for it. It lists a new one only once it
  /// has started reading it, a little after it arrived.
  final int files;

  /// Required, and the person's to send (not sent yet, or sent back).
  bool get owed =>
      required && (state == DocState.notUploaded || state == DocState.sentBack);
  final String? reason;
  final String? returnedBy;

  /// In: sent, or already accepted.
  bool get isIn => state == DocState.withHr || state == DocState.accepted;

  MyDocument withState(DocState state) => MyDocument(
    type: type,
    required: required,
    state: state,
    reason: reason,
    returnedBy: returnedBy,
    files: files,
  );
}

/// The type of the ID, and the other three, as the server names them.
const idType = 'NATIONAL_ID';
const bankType = 'BANK_CONFIRMATION';
const matricType = 'MATRIC_CERTIFICATE';
const qualificationType = 'TERTIARY_QUALIFICATION';

/// A letter or a certificate is an upright page; only the ID is a card.
bool isPage(String type) => type != idType;

/// What a file of each type is called when it goes to the server: one place.
String fileNameFor(String type, {bool pdf = false}) {
  final base = switch (type) {
    idType => 'national-id',
    bankType => 'bank-letter',
    matricType => 'matric-certificate',
    _ => 'qualification',
  };
  return '$base.${pdf ? 'pdf' : 'jpg'}';
}

class MyOnboarding {
  const MyOnboarding({
    required this.notice,
    required this.consented,
    required this.id,
    this.idFiles = 0,
    this.due,
    this.reason,
    this.othersOwed = false,
    this.documents = const [],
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

  /// The four documents, in the server's order.
  final List<MyDocument> documents;

  /// How many of the required documents are in, and how many are required.
  ({int done, int of}) get required => (
    done: documents.where((d) => d.required && d.isIn).length,
    of: documents.where((d) => d.required).length,
  );

  /// The required documents still to send, in the server's order.
  List<MyDocument> get owed => [
    for (final d in documents)
      if (d.owed) d,
  ];

  /// One document, or null when the server does not list it.
  MyDocument? of(String type) {
    for (final d in documents) {
      if (d.type == type) return d;
    }
    return null;
  }

  /// [type] shown as with HR, as soon as it is sent.
  MyOnboarding withHr(String type) => MyOnboarding(
    notice: notice,
    consented: consented,
    id: type == idType ? IdState.withHr : id,
    idFiles: idFiles,
    due: due,
    reason: reason,
    othersOwed: documents.any(
      (d) => d.type != idType && d.type != type && d.owed,
    ),
    documents: [
      for (final d in documents)
        if (d.type == type) d.withState(DocState.withHr) else d,
    ],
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

/// The file itself got no answer: it may have arrived all the same. Reading
/// the list again tells (NH-541, 4.3).
class FileNotConfirmed extends NotReached {
  const FileNotConfirmed();
}

/// The person or company changed, or signed out, between the link and the
/// file: the file is not sent (NH-541, AC-10).
class Dropped implements Exception {
  const Dropped();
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
      documents: [for (final d in list) _document(d as Map)],
      othersOwed: list.any(
        (d) =>
            d['type'] != 'NATIONAL_ID' &&
            d['required'] == true &&
            (d['state'] == 'NOT_UPLOADED' || d['state'] == 'SENT_BACK'),
      ),
    );
  }

  /// Whether a bank change the person sent is still with HR. A route that
  /// does not answer, or a person with no record there, means no row. Home
  /// does not wait for this: the row comes when it comes.
  Future<bool> bankChangeWaiting() async {
    try {
      final answer = await client.getJson('/v1/me/requests').timeout(timeout);
      return (answer['requests'] as List? ?? const []).any(
        (r) =>
            r is Map &&
            r['request_type'] == 'bank_account' &&
            r['status'] == 'waiting',
      );
    } catch (_) {
      return false;
    }
  }

  static MyDocument _document(Map d) {
    final state = switch (d['state']) {
      'WITH_HR' => DocState.withHr,
      'ACCEPTED' => DocState.accepted,
      'SENT_BACK' => DocState.sentBack,
      _ => DocState.notUploaded,
    };
    final newest = (d['files'] as List?)?.firstOrNull;
    final back = state == DocState.sentBack && newest is Map;
    return MyDocument(
      type: '${d['type']}',
      required: d['required'] == true,
      state: state,
      reason: back ? _words(newest['reason']) : null,
      returnedBy: back ? _name(newest['returnedBy']) : null,
      files: (d['files'] as List?)?.length ?? 0,
    );
  }

  /// HR's own words, as written.
  static String? _words(Object? v) {
    final t = v is String ? v.trim() : '';
    return t.isEmpty ? null : t;
  }

  /// HR's name: one that is an email address is never shown.
  static String? _name(Object? v) {
    final t = _words(v);
    return t == null || t.contains('@') ? null : t;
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
  /// new try asks for a new link. [documentType] is the server's name for
  /// it; the ID unless another is given.
  ///
  /// [proceed] is asked after the link came and before the file goes: false
  /// (signed out, another person) ends it with [Dropped] and nothing is sent.
  Future<void> sendDocument(
    Uint8List bytes, {
    String documentType = idType,
    bool pdf = false,
    bool Function()? proceed,
  }) async {
    final type = pdf ? 'application/pdf' : 'image/jpeg';
    final link = await _call(
      () => client.postJson('/v1/me/documents/upload-url', {
        'documentType': documentType,
        'fileName': fileNameFor(documentType, pdf: pdf),
        'contentType': type,
        'fileSize': bytes.length,
      }),
    );
    final url = Uri.tryParse('${link['url']}');
    if (url == null || url.scheme != 'https') throw const NotReached();
    if (proceed != null && !proceed()) throw const Dropped();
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
      throw const FileNotConfirmed();
    }
    if (answer.statusCode < 200 || answer.statusCode >= 300) {
      throw const FileNotConfirmed();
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
