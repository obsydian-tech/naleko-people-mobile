import 'dart:math';

import '../api/api_client.dart';

/// One answer the company wrote, as search gives it.
class AnswerLine {
  const AnswerLine({required this.id, required this.kind, required this.title});

  final String id;
  final String kind;
  final String title;
}

class Answer {
  const Answer({
    required this.id,
    required this.kind,
    required this.title,
    this.words = '',
    this.summary = '',
    this.url = '',
  });

  final String id;

  /// question, article, link or document.
  final String kind;
  final String title;
  final String words;
  final String summary;
  final String url;
}

/// Who will read a question with no topic.
class Readers {
  const Readers({required this.hr, required this.names});

  final bool hr;
  final List<String> names;
}

class AskForm {
  const AskForm({required this.readers, required this.seen});

  final Readers readers;
  final String seen;
}

class Person {
  const Person({
    required this.name,
    required this.jobTitle,
    required this.phone,
    required this.email,
    required this.inHr,
  });

  final String name;
  final String? jobTitle;
  final String? phone;
  final String? email;
  final bool inHr;
}

class Contacts {
  const Contacts({required this.people, required this.ccma});

  final List<Person> people;
  final bool ccma;
}

class QuestionLine {
  const QuestionLine({
    required this.id,
    required this.title,
    required this.state,
    required this.hrLast,
    required this.closedBy,
  });

  final String id;
  final String title;
  final String? state;
  final String? hrLast;
  final String? closedBy;

  /// The words beside the question in the list, first match wins.
  String get status {
    if (state == 'CLOSED' && closedBy == 'asker') return 'sorted';
    if (state == 'CLOSED') return 'closed';
    if (hrLast == 'reply') return 'replied';
    if (hrLast == 'ask') return 'waiting';
    return 'withHr';
  }
}

class Message {
  const Message({
    required this.id,
    required this.mine,
    required this.name,
    required this.at,
    required this.words,
    required this.files,
  });

  final String id;
  final bool mine;
  final String? name;
  final String? at;
  final String words;

  /// Names of files HR attached.
  final List<String> files;
}

class ExtraAnswer {
  const ExtraAnswer(this.label, this.value);

  final String label;
  final String value;
}

class Question {
  const Question({
    required this.line,
    required this.messages,
    required this.extra,
    required this.readers,
    required this.seen,
    required this.afterSend,
  });

  final QuestionLine line;
  final List<Message> messages;
  final List<ExtraAnswer> extra;
  final Readers readers;
  final String seen;
  final String? afterSend;

  String get id => line.id;
}

/// The answer was not the shape the phone expects. Carries no text: what it
/// read may be somebody's words.
class BadAnswer implements Exception {
  const BadAnswer();
  @override
  String toString() => 'BadAnswer';
}

/// The help desk routes for an employee. Nothing typed is ever logged.
class HelpApi {
  HelpApi({required this.client});

  final ApiClient client;
  static const _base = '/v1/help-desk';

  /// True when Help is open to this person; false on a 403. Other failures
  /// throw.
  Future<bool> isOpen() async {
    try {
      await client.getJson('$_base/today');
      return true;
    } on ApiException catch (e) {
      if (e.statusCode == 403) return false;
      if (e.statusCode == 501) return true;
      rethrow;
    }
  }

  Future<List<AnswerLine>> often() async {
    final json = await client.getJson('$_base/home');
    return _guard(
      () => [
        for (final o in (json['often'] as List? ?? []))
          AnswerLine(id: _s(o['id']), kind: 'question', title: _s(o['title'])),
      ],
    );
  }

  Future<List<AnswerLine>> search(String words) async {
    final json = await client.getJson(
      '$_base/search?q=${Uri.encodeQueryComponent(words)}',
    );
    return _guard(
      () => [
        for (final o in (json['items'] as List? ?? []))
          AnswerLine(
            id: _s(o['id']),
            kind: _s(o['kind']),
            title: _s(o['title']),
          ),
      ],
    );
  }

  Future<Answer> item(String id) async {
    final json = await client.getJson(
      '$_base/items/${Uri.encodeComponent(id)}',
    );
    return _guard(
      () => Answer(
        id: _s(json['id']),
        kind: _s(json['kind']),
        title: _s(json['title']),
        words: _s(json['words']),
        summary: _s(json['summary']),
        url: _s(json['url']),
      ),
    );
  }

  /// The five-minute link to a document's file.
  Future<String> fileLink(String id) async {
    final json = await client.getJson(
      '$_base/items/${Uri.encodeComponent(id)}/file',
    );
    return _guard(() => _s(json['url']));
  }

  Future<void> helped(String id) async {
    await client.postJson(
      '$_base/items/${Uri.encodeComponent(id)}/helped',
      const {},
    );
  }

  Future<AskForm> askForm() async {
    final json = await client.getJson('$_base/ask-form');
    return _guard(() {
      final none = json['none'] as Map;
      return AskForm(
        readers: _readers(none['readers']),
        seen: _s(none['seen']),
      );
    });
  }

  Future<Contacts> contacts() async {
    final json = await client.getJson('$_base/private-contacts');
    return _guard(
      () => Contacts(
        people: [
          for (final p in (json['people'] as List? ?? []))
            Person(
              name: _s(p['name']),
              jobTitle: _n(p['job_title']),
              phone: _n(p['phone']),
              email: _n(p['email']),
              inHr: p['in_hr'] == true,
            ),
        ],
        ccma: json['outside'] is Map,
      ),
    );
  }

  Future<List<QuestionLine>> questions() async {
    final json = await client.getJson('$_base/questions');
    return _guard(
      () => [
        for (final q in (json['questions'] as List? ?? [])) _line(q as Map),
      ],
    );
  }

  Future<Question> question(String id) async {
    final json = await client.getJson(
      '$_base/questions/${Uri.encodeComponent(id)}',
    );
    return _guard(() => _question(json));
  }

  /// No topic: the phone's questions carry none, so all of HR reads them.
  Future<Question> ask({
    required String requestId,
    required String words,
    required String seen,
    String? afterItem,
  }) async {
    final json = await client.postJson('$_base/questions', {
      'request_id': requestId,
      'words': words,
      'topic_id': '',
      'seen': seen,
      'after_item': ?afterItem,
    });
    return _guard(() => _question(json));
  }

  Future<Question> reply({
    required String questionId,
    required String requestId,
    required String words,
    required String seen,
  }) async {
    final json = await client.postJson(
      '$_base/questions/${Uri.encodeComponent(questionId)}/reply',
      {'request_id': requestId, 'words': words, 'seen': seen},
    );
    return _guard(() => _question(json));
  }

  static T _guard<T>(T Function() read) {
    try {
      return read();
    } catch (_) {
      // A cast error carries what it read: drop it.
      throw const BadAnswer();
    }
  }

  static String _s(Object? v) => v is String ? v : '';
  static String? _n(Object? v) => v is String && v.isNotEmpty ? v : null;

  static Readers _readers(Object? r) {
    final m = r as Map;
    return Readers(
      hr: m['hr'] == true,
      names: [for (final n in (m['names'] as List? ?? [])) _s(n)],
    );
  }

  static QuestionLine _line(Map q) => QuestionLine(
    id: _s(q['id']),
    title: _s(q['title']),
    state: _n(q['state']),
    hrLast: _n(q['hr_last']),
    closedBy: _n(q['closed_by']),
  );

  static Question _question(Map<String, dynamic> q) => Question(
    line: _line(q),
    readers: _readers(q['readers']),
    seen: _s(q['seen']),
    afterSend: _n(q['after_send']),
    extra: [
      for (final e in (q['extra'] as List? ?? []))
        ExtraAnswer(_s(e['label']), '${e['value'] ?? ''}'),
    ],
    messages: [
      for (final m in (q['messages'] as List? ?? []))
        Message(
          id: _s(m['id']),
          mine: m['side'] == 'asker',
          name: _n(m['name']),
          at: _n(m['at']),
          words: _s(m['words']),
          files: [
            for (final f in (m['files'] as List? ?? []))
              if (f is Map) _s(f['name']) else _s(f),
          ],
        ),
    ],
  );
}

/// A fresh id for one send. Eight or more characters, as the server asks.
String newRequestId() {
  final r = Random.secure();
  return List.generate(24, (_) => r.nextInt(16).toRadixString(16)).join();
}
