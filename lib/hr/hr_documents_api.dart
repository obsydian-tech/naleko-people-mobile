import 'dart:math';
import 'dart:typed_data';

import 'package:http/http.dart' as http;

import '../api/api_client.dart';
import '../device/pdf_preview.dart';
import '../onboarding/onboarding_api.dart';
import 'hr_words.dart';

/// A document waiting for HR's decision, as the server lists it.
class WaitingDocument {
  const WaitingDocument({
    required this.id,
    required this.employeeId,
    required this.employeeName,
    required this.type,
  });

  factory WaitingDocument.fromJson(Map<String, dynamic> json) =>
      WaitingDocument(
        id: json['document_id'] as String,
        employeeId: json['employee_id'] as String,
        employeeName: (json['employee_name'] as String?) ?? '',
        type: (json['document_type'] as String?) ?? '',
      );

  final String id;
  final String employeeId;
  final String employeeName;

  /// `NATIONAL_ID`, `BANK_CONFIRMATION`, and so on.
  final String type;

  /// The name HR sees, as on the web.
  String get typeName => switch (type) {
    'NATIONAL_ID' => 'National ID',
    'BANK_CONFIRMATION' => 'Bank confirmation',
    'MATRIC_CERTIFICATE' => 'Matric certificate',
    'TERTIARY_QUALIFICATION' => 'Tertiary qualification',
    _ => 'Document',
  };

  String get firstName => employeeName.trim().split(RegExp(r'\s+')).first;
}

/// One thing Batsi compared, and how it came out.
class Comparison {
  const Comparison(this.field, this.result);

  /// `SURNAME`, `ID_NUMBER` or `ACCOUNT_HOLDER`.
  final String field;

  /// `AGREES`, `DIFFERS`, `NOT_READ` or `NOT_ON_RECORD`.
  final String result;

  bool get agrees => result == 'AGREES';

  /// Could not be told either way: not read, or nothing on the record. The web
  /// shows these as unsure, not wrong.
  bool get unsure => result == 'NOT_READ' || result == 'NOT_ON_RECORD';

  /// The web's own words for it.
  String get words => _comparisonWords[field]?[result] ?? '';
}

const _comparisonWords = <String, Map<String, String>>{
  'SURNAME': {
    'AGREES': 'Surname matches the record',
    'DIFFERS': 'Surname is different from the record',
    'NOT_READ': 'Surname could not be read',
    'NOT_ON_RECORD': 'No surname on the record to compare',
  },
  'ID_NUMBER': {
    'AGREES': 'ID number ends in the same 4 digits as the record',
    'DIFFERS': 'ID number ends in different digits from the record',
    'NOT_READ': 'ID number could not be read',
    'NOT_ON_RECORD': 'No ID number on the record to compare',
  },
  'ACCOUNT_HOLDER': {
    'AGREES': 'Account holder includes the surname on the record',
    'DIFFERS': 'Account holder does not include the surname on the record',
    'NOT_READ': 'Account holder could not be read',
    'NOT_ON_RECORD': 'No surname on the record to compare',
  },
};

/// The file itself, held in memory only.
class OpenedFile {
  OpenedFile({required this.bytes, required this.pdf, required this.name});

  Uint8List bytes;
  final bool pdf;
  final String name;

  /// Lets go of the picture. Called when the panel closes.
  void forget() => bytes = Uint8List(0);
}

/// HR's document routes, on the second server address (NH-526). The same
/// routes the web uses; the server refuses anyone who is not HR staff.
class HrDocumentsApi {
  HrDocumentsApi({
    required this.client,
    http.Client? storage,
    this.timeout = const Duration(seconds: 30),
    this.fileTimeout = const Duration(minutes: 1),
    this.pdf = const NoPdfPreview(),
  }) : _storage = storage ?? http.Client();

  final ApiClient client;

  /// For the file, which comes from storage on a 15 minute link and never
  /// carries the sign-in token.
  final http.Client _storage;
  final Duration timeout;
  final Duration fileTimeout;

  /// Draws a PDF inside the app, in memory (NH-566).
  final PdfPreview pdf;

  /// Documents waiting for a decision, oldest first.
  Future<List<WaitingDocument>> waiting() async {
    final answer = await _call(
      () => client.getJson('/v1/verifications?waiting=true'),
    );
    return [
      for (final item in answer['items'] as List? ?? const [])
        WaitingDocument.fromJson(item as Map<String, dynamic>),
    ];
  }

  /// What Batsi compared on this document.
  Future<List<Comparison>> comparisons(WaitingDocument doc) async {
    final answer = await _call(
      () => client.getJson(
        '/v1/verifications/${Uri.encodeComponent(doc.id)}'
        '?employee_id=${Uri.encodeQueryComponent(doc.employeeId)}',
      ),
    );
    return [
      for (final c in answer['comparisons'] as List? ?? const [])
        Comparison('${c['field']}', '${c['result']}'),
    ];
  }

  /// Asks for the 15 minute link and fetches the file. Only called once the
  /// phone has checked face or fingerprint. Nothing is written to the phone.
  Future<OpenedFile> open(WaitingDocument doc) async {
    final link = await _call(
      () => client.getJson('/v1/documents/${Uri.encodeComponent(doc.id)}/url'),
    );
    final url = Uri.tryParse('${link['url']}');
    if (url == null || url.scheme != 'https') throw const NotReached();
    final http.Response answer;
    try {
      answer = await _storage.get(url).timeout(fileTimeout);
    } catch (_) {
      throw const NotReached();
    }
    if (answer.statusCode < 200 || answer.statusCode >= 300) {
      throw const NotReached();
    }
    final type = '${link['content_type'] ?? ''}';
    return OpenedFile(
      bytes: answer.bodyBytes,
      pdf: type == 'application/pdf',
      name: '${link['file_name'] ?? ''}',
    );
  }

  /// HR's decision. Asking for a new one always carries a reason. One call,
  /// with its own `Idempotency-Key`, as the web sends.
  Future<void> decide(
    WaitingDocument doc, {
    required bool accept,
    String reason = '',
    String? key,
  }) async {
    if (!accept && reason.trim().isEmpty) {
      throw ArgumentError('A new copy is never asked for without a reason.');
    }
    await _call(
      () => client.patchJson(
        '/v1/verifications/${Uri.encodeComponent(doc.id)}/review',
        {
          'decision': accept ? 'PASSED' : 'FAILED',
          'notes': accept ? '' : reason.trim(),
          'employee_id': doc.employeeId,
        },
        headers: {'Idempotency-Key': key ?? newKey()},
      ),
    );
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
    final words = e.words;
    switch (e.statusCode) {
      // Already decided, or Batsi is still reading it: the server's words.
      case 409:
        return Refused(
          words ?? 'This document was already decided or is still being read',
        );
      case 404:
        return Refused(hrWords.notThere);
      case 403:
        return words == 'Company paused'
            ? const Paused()
            : Refused(hrWords.notAllowed);
      case 400:
        return words == null ? const NotReached() : Refused(words);
    }
    return const NotReached();
  }

  /// A new request number. The same decision pressed again, after a lost
  /// answer, keeps its number so the server knows it is the same try.
  static String newKey() {
    final random = Random.secure();
    return List.generate(
      16,
      (_) => random.nextInt(256).toRadixString(16).padLeft(2, '0'),
    ).join();
  }
}
