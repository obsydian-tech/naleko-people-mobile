import 'dart:async';

import '../api/api_client.dart';
import 'manager_words.dart';
import 'needs_item.dart';

/// What one part of a manager's or admin's Home came back with. [missing] is
/// true when the part failed, was refused, timed out, was not understood, said
/// there is more, or hit the page limit: Home then never says "nothing".
class PartAnswer {
  const PartAnswer(this.items, {this.missing = false});

  const PartAnswer.failed() : items = const [], missing = true;

  final List<NeedItem> items;
  final bool missing;
}

/// The reads behind a manager's or admin's Home, one small reader per part
/// (NH-554, A-13, R-4). Only the routes R-4 lists for the person are ever
/// called; the caller decides which. Fields the phone does not draw are
/// dropped here and never kept (S-2).
class NeedsReads {
  NeedsReads({
    required this.main,
    this.recruitment,
    this.timeout = const Duration(seconds: 30),
    this.pageLimit = 10,
  });

  /// The company's own server address.
  final ApiClient main;

  /// The recruitment server address. Null when the build has none.
  final ApiClient? recruitment;
  final Duration timeout;
  final int pageLimit;

  Future<Map<String, dynamic>> _get(ApiClient client, String path) =>
      client.getJson(path).timeout(timeout);

  /// Whether the company has Recruitment on. Null when the read failed, or
  /// the answer could not be understood.
  Future<bool?> recruitmentOn() async {
    try {
      final answer = await _get(main, '/v1/company/modules');
      final list = answer['modules'];
      if (list is! List || !list.every((m) => m is String)) return null;
      return list.contains('recruitment');
    } catch (_) {
      return null;
    }
  }

  /// Interview feedback the person owes. No pages, only `more`.
  Future<PartAnswer> feedback() async {
    final client = recruitment;
    if (client == null) return const PartAnswer.failed();
    try {
      final answer = await _get(client, '/v1/feedback-due');
      final rows = answer['items'];
      if (rows is! List) return const PartAnswer.failed();
      var missing = answer['more'] != false;
      final items = <NeedItem>[];
      for (final row in rows) {
        if (row is! Map) {
          missing = true;
          continue;
        }
        final id = _text(row['interview_id']);
        if (id == null) {
          missing = true;
          continue;
        }
        items.add(
          NeedItem(
            kind: NeedKind.feedback,
            id: id,
            title: _name(row['candidate_first'], row['candidate_last']),
            detail: managerWords.feedbackOwed,
            due: _date(row['due_at']),
          ),
        );
      }
      return PartAnswer(items, missing: missing);
    } catch (_) {
      return const PartAnswer.failed();
    }
  }

  /// The person's own candidates waiting for their decision.
  Future<PartAnswer> decisions() => _paged(
    client: recruitment,
    path: '/v1/candidates?mine=true&awaiting_decision=true',
    token: 'nextToken',
    rows: 'candidates',
    row: (row) {
      final id = _need(row['id']);
      return NeedItem(
        kind: NeedKind.decision,
        id: id,
        title: _text(row['name']) ?? '',
        detail: managerWords.waitingForDecision,
        due: _date(row['due_at']),
        since: _date(row['stage_entered_at']),
      );
    },
  );

  /// Offers waiting for this person's approval. An offer the person drafted
  /// is left out.
  Future<PartAnswer> offers() => _paged(
    client: recruitment,
    path: '/v1/offers?state=WAITING_APPROVAL',
    token: 'nextToken',
    rows: 'offers',
    row: (row) {
      final id = _need(row['offer_id']);
      // One the person drafted is not theirs to approve. Anything but a plain
      // "false" is left out as well.
      if (row['drafted_by_me'] != false) return null;
      final name = _text(row['candidate_name']) ?? '';
      return NeedItem(
        kind: NeedKind.offer,
        id: id,
        title: name.isEmpty
            ? managerWords.offerFor
            : '${managerWords.offerFor} $name',
        detail: managerWords.waitingForApproval,
      );
    },
  );

  /// The employees' change requests waiting for a check. The answer does not
  /// say which are the person's own; the server refuses deciding your own.
  Future<PartAnswer> requests() => _paged(
    client: main,
    path: '/v1/people/requests',
    token: 'next',
    rows: 'requests',
    row: (row) {
      final id = _need(row['request_id']);
      final type = _text(row['request_type']);
      final detail = requestDetails[type];
      return NeedItem(
        kind: NeedKind.request,
        id: '${_text(row['person_id']) ?? ''}/$id',
        title: _text(row['display_name']) ?? '',
        detail: type == 'bank_account'
            ? managerWords.newBankAccount
            : detail == null
            ? throw const FormatException('unknown request type')
            : '${managerWords.askedToChange} $detail',
        since: _date(row['created_at']),
      );
    },
  );

  Future<PartAnswer> _paged({
    required ApiClient? client,
    required String path,
    required String token,
    required String rows,
    required NeedItem? Function(Map<String, dynamic> row) row,
  }) async {
    if (client == null) return const PartAnswer.failed();
    final items = <NeedItem>[];
    var missing = false;
    try {
      String? next;
      var pages = 0;
      do {
        final join = path.contains('?') ? '&' : '?';
        final answer = await _get(
          client,
          next == null
              ? path
              : '$path$join$token=${Uri.encodeQueryComponent(next)}',
        );
        final list = answer[rows];
        if (list is! List) return const PartAnswer.failed();
        for (final r in list) {
          if (r is! Map<String, dynamic>) {
            missing = true;
            continue;
          }
          try {
            final item = row(r);
            if (item != null) items.add(item);
          } on FormatException {
            // One row that could not be read: the others still show.
            missing = true;
          }
        }
        final more = answer[token];
        next = more is String && more.isNotEmpty ? more : null;
        pages++;
        if (next != null && pages >= pageLimit) {
          missing = true;
          next = null;
        }
      } while (next != null);
      return PartAnswer(items, missing: missing);
    } catch (_) {
      return const PartAnswer.failed();
    }
  }

  static String _need(Object? v) =>
      _text(v) ?? (throw const FormatException('no id'));

  static String? _text(Object? v) =>
      v is String && v.trim().isNotEmpty ? v.trim() : null;

  static DateTime? _date(Object? v) =>
      v is String ? DateTime.tryParse(v) : null;

  static String _name(Object? first, Object? last) =>
      [_text(first), _text(last)].whereType<String>().join(' ');
}
