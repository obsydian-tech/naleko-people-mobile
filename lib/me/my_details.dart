import 'dart:async';
import 'dart:convert';

import '../api/api_client.dart';
import '../onboarding/onboarding_api.dart';

/// One emergency contact, as the record holds it.
class Contact {
  const Contact({this.name, this.relationship, this.phone});

  final String? name;
  final String? relationship;
  final String? phone;

  factory Contact.fromJson(Map<String, dynamic> json) => Contact(
    name: _text(json['name']),
    relationship: _text(json['relationship']),
    phone: _text(json['phone']),
  );

  /// "Sizwe, brother": first name, relationship with a small first letter.
  String get shortLine {
    final first = (name ?? '').trim().split(RegExp(r'\s+')).first;
    final rel = relationship;
    final lower = rel == null ? null : rel[0].toLowerCase() + rel.substring(1);
    return [first, lower].where((p) => p != null && p.isNotEmpty).join(', ');
  }

  /// "Brother · 083 555 0192": only the parts that are there.
  String get detailLine =>
      [relationship, phone].where((p) => p != null && p.isNotEmpty).join(' · ');
}

String? _text(Object? v) => v is String && v.trim().isNotEmpty ? v : null;

/// The last four digits of a number the record holds, never the number.
class Hidden {
  const Hidden({required this.held, this.last4});

  final bool held;
  final String? last4;

  static Hidden fromJson(Object? json) {
    if (json is! Map) return const Hidden(held: false);
    final l = json['last4'];
    return Hidden(held: json['held'] == true, last4: l is String ? l : null);
  }
}

/// What `GET /v1/me/details` sends. No full number is ever in it.
class MyDetails {
  const MyDetails({
    required this.version,
    required this.status,
    required this.firstName,
    required this.lastName,
    required this.preferredName,
    required this.jobTitle,
    required this.phone,
    required this.address,
    required this.contacts,
    required this.bank,
    required this.idNumber,
    required this.taxNumber,
  });

  factory MyDetails.fromJson(Map<String, dynamic> json) {
    final me = json['me'] as Map<String, dynamic>;
    final hidden = (json['hidden'] as Map?) ?? const {};
    return MyDetails(
      version: me['version'] is int ? me['version'] as int : 0,
      status: _text(me['status']),
      firstName: _text(me['first_name']),
      lastName: _text(me['last_name']),
      preferredName: _text(me['preferred_name']),
      jobTitle: _text(me['job_title']),
      phone: _text(me['phone']),
      address: _text(me['address']),
      contacts: [
        for (final c in (json['emergency_contacts'] as List? ?? const []))
          if (c is Map<String, dynamic>) Contact.fromJson(c),
      ],
      bank: Hidden.fromJson(hidden['bank_account']),
      idNumber: Hidden.fromJson(hidden['id_number']),
      taxNumber: Hidden.fromJson(hidden['tax_number']),
    );
  }

  final int version;
  final String? status;
  final String? firstName;
  final String? lastName;
  final String? preferredName;
  final String? jobTitle;
  final String? phone;
  final String? address;
  final List<Contact> contacts;
  final Hidden bank;
  final Hidden idNumber;
  final Hidden taxNumber;

  /// The web's name: preferred, or first, then last.
  String get displayName => [
    preferredName ?? firstName,
    lastName,
  ].where((p) => p != null && p.isNotEmpty).join(' ');

  /// Someone who has left cannot change anything (the web's `canEdit()`).
  bool get closed => status == 'LEFT' || status == 'WITHDRAWN';
}

/// What Me shows about documents. Null parts: the server did not say.
class DocumentsLine {
  const DocumentsLine(this.text);

  final String text;
}

/// Everything Me and the Bank panel draw from.
class MyPage {
  const MyPage({
    required this.details,
    required this.bankWaiting,
    this.documents,
  });

  final MyDetails details;

  /// A bank change waits with HR.
  final bool bankWaiting;

  /// The second line of the Documents row; null when it could not be read.
  final String? documents;
}

/// One shown number. Bank brings its bank, branch and type with it.
class Revealed {
  const Revealed(this.value, {this.parts = const []});

  final String value;
  final List<String> parts;
}

/// The server said the record holds no such number.
class NotOnRecord implements Exception {
  const NotOnRecord();
}

/// There is no record for this sign-in. Carries the server's own words.
class NoRecord implements Exception {
  const NoRecord(this.words);
  final String words;
}

/// The record changed under the person.
class Changed implements Exception {
  const Changed(this.latest);

  /// The newest record, or null when it went away.
  final MyDetails? latest;
}

/// Phone or address was refused; the server's words per field.
class Problems implements Exception {
  const Problems(this.byField);
  final Map<String, String> byField;
}

/// The person has left: nothing can be changed.
class RecordClosed implements Exception {
  const RecordClosed();
}

/// The employee's own details, on the same routes the web uses. Every error
/// becomes one of the small exceptions above or [NotReached]; the original is
/// never kept, printed or passed on, because it can hold the very text that
/// was being read (a `FormatException` carries it).
class MyDetailsApi {
  MyDetailsApi({
    required this.client,
    this.timeout = const Duration(seconds: 30),
  });

  final ApiClient client;
  final Duration timeout;

  Future<MyPage> load() async {
    final MyDetails details;
    try {
      details = MyDetails.fromJson(
        await client.getJson('/v1/me/details').timeout(timeout),
      );
    } on ApiException catch (e) {
      throw _noRecord(e) ?? const NotReached();
    } catch (_) {
      throw const NotReached();
    }
    final results = await Future.wait<Object?>([_requests(), _documents()]);
    return MyPage(
      details: details,
      bankWaiting: results[0] == true,
      documents: results[1] as String?,
    );
  }

  /// True when a bank change waits. A list that cannot be read shows nothing.
  Future<bool> _requests() async {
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

  Future<String?> _documents() async {
    try {
      final answer = await client.getJson('/v1/me/documents').timeout(timeout);
      final list = (answer['documents'] as List? ?? const [])
          .whereType<Map>()
          .toList();
      for (final d in list) {
        if (d['type'] == 'NATIONAL_ID' && d['state'] == 'SENT_BACK') {
          return 'ID needs a new photo';
        }
      }
      final required = list.where((d) => d['required'] == true).toList();
      if (required.isEmpty) return null;
      final done = required
          .where((d) => d['state'] == 'WITH_HR' || d['state'] == 'ACCEPTED')
          .length;
      return '$done of ${required.length} required';
    } catch (_) {
      return null;
    }
  }

  /// One full number. The server records the Show first.
  Future<Revealed> reveal(String field) async {
    try {
      final a = await client
          .postJson('/v1/me/details/reveal', {'field': field})
          .timeout(timeout);
      if (field == 'bank_account') {
        final number = a['account_number'];
        if (number is! String || number.isEmpty) throw const NotReached();
        return Revealed(
          number,
          parts: [
            for (final k in ['bank', 'branch', 'type'])
              if (a[k] is String && (a[k] as String).trim().isNotEmpty)
                (a[k] as String).trim(),
          ],
        );
      }
      final value = a['value'];
      if (value is! String || value.isEmpty) throw const NotReached();
      return Revealed(value);
    } on NotReached {
      rethrow;
    } on ApiException catch (e) {
      if (e.statusCode == 404) {
        if (e.words == 'Not on the record') throw const NotOnRecord();
        final words = e.words;
        if (words != null) throw NoRecord(words);
      }
      throw const NotReached();
    } catch (_) {
      throw const NotReached();
    }
  }

  /// Saves only what changed. Returns the whole record again.
  Future<MyDetails> save(int version, Map<String, String> changes) async {
    try {
      final answer = await client
          .patchJson('/v1/me/details', {'version': version, ...changes})
          .timeout(timeout);
      return MyDetails.fromJson(answer);
    } on ApiException catch (e) {
      throw _saveMeaning(e);
    } catch (_) {
      throw const NotReached();
    }
  }

  static NoRecord? _noRecord(ApiException e) {
    if (e.statusCode != 404) return null;
    final words = e.words;
    return words == null ? null : NoRecord(words);
  }

  static Exception _saveMeaning(ApiException e) {
    try {
      if (e.statusCode == 403 && e.words == 'Company paused') {
        return const Paused();
      }
      if (e.statusCode == 400) {
        final body = _map(e.body);
        final problems = body?['problems'];
        if (problems is Map) {
          return Problems({
            for (final p in problems.entries)
              if (p.value is String) '${p.key}': p.value as String,
          });
        }
      }
      if (e.statusCode == 409) {
        final body = _map(e.body);
        if (body?['error'] == 'RECORD_CLOSED') return const RecordClosed();
        if (body?['error'] == 'CHANGED') {
          final latest = body?['latest'];
          return Changed(
            latest is Map<String, dynamic> ? MyDetails.fromJson(latest) : null,
          );
        }
      }
    } catch (_) {
      // Fall through to "not reached"; the text is dropped.
    }
    return const NotReached();
  }

  static Map<String, dynamic>? _map(String body) {
    final decoded = jsonDecodeOrNull(body);
    return decoded is Map<String, dynamic> ? decoded : null;
  }
}

/// Reads JSON without ever letting the text out in an error.
Object? jsonDecodeOrNull(String text) {
  try {
    return jsonDecode(text);
  } catch (_) {
    return null;
  }
}
