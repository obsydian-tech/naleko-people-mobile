import 'batsi_words.dart';

/// Which of the two servers' doors answers (NH-547, 4.3).
enum Door { onboarding, recruitment }

/// One chat in the list: what `GET /v1/chats` gives. Nothing else is kept.
class ChatHead {
  const ChatHead({
    required this.id,
    required this.title,
    required this.updated,
    required this.door,
  });

  final String id;
  final String title;
  final DateTime? updated;
  final Door door;

  static ChatHead? fromJson(Object? json) {
    if (json is! Map) return null;
    final id = json['chatId'];
    final title = json['title'];
    if (id is! String || id.isEmpty) return null;
    final updated = json['updated'];
    return ChatHead(
      id: id,
      title: title is String ? title : '',
      updated: updated is String ? DateTime.tryParse(updated) : null,
      door: json['assistant'] == 'recruitment'
          ? Door.recruitment
          : Door.onboarding,
    );
  }
}

/// One line of a check list: "ID document" and "Matches".
class AnswerCheck {
  const AnswerCheck(this.label, this.result);

  final String label;
  final String result;

  static AnswerCheck? fromJson(Object? json) {
    if (json is! Map) return null;
    final label = json['label'];
    final result = json['result'];
    if (label is! String || label.isEmpty) return null;
    if (result is! String || result.isEmpty) return null;
    return AnswerCheck(label, result);
  }

  /// One of the web's five results, or something the phone does not know.
  CheckTone get tone => switch (result) {
    'Matches' => CheckTone.good,
    'Missing' => CheckTone.bad,
    'Needs a look' || "Doesn't match" => CheckTone.look,
    'Being checked' => CheckTone.waiting,
    _ => CheckTone.look,
  };
}

enum CheckTone { good, look, bad, waiting }

/// The kinds of block the server sends (lambda/shared/answer-blocks.mjs).
/// An unknown kind is never built, so the text around it still shows.
sealed class AnswerBlock {
  const AnswerBlock();

  static const maxBlocks = 8;

  static List<AnswerBlock> listFrom(Object? json) {
    if (json is! List) return const [];
    final out = <AnswerBlock>[];
    for (final item in json) {
      final block = _one(item);
      if (block != null) out.add(block);
      if (out.length >= maxBlocks) break;
    }
    return out;
  }

  static AnswerBlock? _one(Object? json) {
    if (json is! Map) return null;
    String text(Object? v) => v is String ? v : '';
    switch (json['kind']) {
      case 'text':
        final t = text(json['text']);
        return t.trim().isEmpty ? null : TextBlock(t);
      case 'list':
        final items = _strings(json['items']);
        return items.isEmpty
            ? null
            : ListBlock(items, ordered: json['ordered'] == true);
      case 'facts':
        final rows = <(String, String)>[];
        final raw = json['items'];
        if (raw is List) {
          for (final i in raw) {
            if (i is! Map) continue;
            final l = text(i['label']);
            final v = text(i['value']);
            if (l.isNotEmpty && v.isNotEmpty) rows.add((l, v));
          }
        }
        return rows.isEmpty
            ? null
            : FactsBlock(rows, title: text(json['title']));
      case 'checks':
        final rows = <AnswerCheck>[];
        final raw = json['items'];
        if (raw is List) {
          for (final i in raw) {
            final c = AnswerCheck.fromJson(i);
            if (c != null) rows.add(c);
          }
        }
        return rows.isEmpty ? null : ChecksBlock(rows);
      case 'table':
        return TableBlock.fromJson(json);
      case 'chart':
        if (json['type'] != 'bar') return null;
        final bars = <(String, int)>[];
        final raw = json['bars'];
        if (raw is List) {
          for (final b in raw) {
            if (b is! Map) continue;
            final v = b['value'];
            if (v is int && v >= 0) bars.add((text(b['label']), v));
          }
        }
        if (bars.length < 2 || bars.every((b) => b.$2 == 0)) return null;
        return ChartBlock(bars, title: text(json['title']));
      default:
        return null;
    }
  }

  static List<String> _strings(Object? raw) => raw is List
      ? [
          for (final i in raw)
            if (i is String && i.trim().isNotEmpty) i,
        ]
      : const [];

  /// The block as plain text, for Copy.
  String get plain;
}

class TextBlock extends AnswerBlock {
  const TextBlock(this.text);

  final String text;

  @override
  String get plain => text;
}

class ListBlock extends AnswerBlock {
  const ListBlock(this.items, {this.ordered = false});

  final List<String> items;
  final bool ordered;

  @override
  String get plain => [
    for (var i = 0; i < items.length; i++)
      ordered ? '${i + 1}. ${items[i]}' : '• ${items[i]}',
  ].join('\n');
}

class FactsBlock extends AnswerBlock {
  const FactsBlock(this.items, {this.title = ''});

  final List<(String, String)> items;
  final String title;

  @override
  String get plain => [
    if (title.isNotEmpty) title,
    for (final (l, v) in items) '$l: $v',
  ].join('\n');
}

class ChecksBlock extends AnswerBlock {
  const ChecksBlock(this.items);

  final List<AnswerCheck> items;

  @override
  String get plain => [
    batsiWords.checks,
    for (final c in items) '${c.label}: ${c.result}',
  ].join('\n');
}

class TableBlock extends AnswerBlock {
  const TableBlock({
    required this.columns,
    required this.rows,
    this.title = '',
    this.more = '',
  });

  /// Key, label, and whether it holds numbers.
  final List<(String, String, bool)> columns;
  final List<List<String>> rows;
  final String title;
  final String more;

  static const maxColumns = 5;
  static const maxRows = 25;

  static TableBlock? fromJson(Map json) {
    final cols = <(String, String, bool)>[];
    final rawCols = json['columns'];
    if (rawCols is List) {
      for (final c in rawCols) {
        if (c is! Map || c['key'] is! String) continue;
        cols.add((
          c['key'] as String,
          c['label'] is String ? c['label'] as String : '',
          c['num'] == true,
        ));
        if (cols.length >= maxColumns) break;
      }
    }
    if (cols.isEmpty) return null;
    final rows = <List<String>>[];
    final rawRows = json['rows'];
    if (rawRows is List) {
      for (final r in rawRows) {
        final cells = r is Map ? r['cells'] : null;
        rows.add([
          for (final c in cols)
            cells is Map && cells[c.$1] is String ? cells[c.$1] as String : '',
        ]);
        if (rows.length >= maxRows) break;
      }
    }
    if (rows.isEmpty) return null;
    return TableBlock(
      columns: cols,
      rows: rows,
      title: json['title'] is String ? json['title'] as String : '',
      more: json['more'] is String ? json['more'] as String : '',
    );
  }

  @override
  String get plain => [
    if (title.isNotEmpty) title,
    columns.map((c) => c.$2).join(' | '),
    for (final r in rows) r.join(' | '),
    if (more.isNotEmpty) more,
  ].join('\n');
}

class ChartBlock extends AnswerBlock {
  const ChartBlock(this.bars, {this.title = ''});

  final List<(String, int)> bars;
  final String title;

  @override
  String get plain => [
    if (title.isNotEmpty) title,
    for (final (l, v) in bars) '$l: $v',
  ].join('\n');
}

/// A line from the app itself, not Batsi's words: it is not copied.
enum Note {
  /// Said and done, such as "Stopped. Nothing was changed."
  plain,

  /// Could not answer: with Try again.
  retry,

  /// "We could not open this chat." with New chat.
  openFailed,
}

/// One message on the screen. Only what is drawn is kept: the words or
/// blocks, and the check rows. Raw look-up data and a register draft's
/// details are never held (NH-547, 4.4).
class BatsiMessage {
  const BatsiMessage({
    required this.mine,
    this.text = '',
    this.blocks = const [],
    this.checks = const [],
    this.note,
    this.typed = false,
  });

  final bool mine;
  final String text;
  final List<AnswerBlock> blocks;
  final List<AnswerCheck> checks;

  final Note? note;

  /// Already shown word by word; not typed again.
  final bool typed;

  BatsiMessage asTyped() => BatsiMessage(
    mine: mine,
    text: text,
    blocks: blocks,
    checks: checks,
    note: note,
    typed: true,
  );

  /// The words the answer is typed from: the text and list blocks in order,
  /// or the message itself when there are no blocks.
  String get spoken {
    if (blocks.isEmpty) return text;
    return blocks
        .where((b) => b is TextBlock || b is ListBlock)
        .map((b) => b.plain)
        .join('\n\n');
  }

  /// Everything but the typed words: facts, checks, tables and charts, in
  /// order. Check rows that sit outside the blocks come last, once.
  List<AnswerBlock> get extras {
    final out = blocks
        .where((b) => b is! TextBlock && b is! ListBlock)
        .toList();
    final hasChecks = out.any((b) => b is ChecksBlock);
    if (checks.isNotEmpty && !hasChecks) out.add(ChecksBlock(checks));
    return out;
  }

  /// For Copy: the answer's text and blocks as plain text, the same rule as
  /// what is drawn.
  String get copyText {
    final parts = <String>[
      if (blocks.isEmpty) text else ...blocks.map((b) => b.plain),
      if (checks.isNotEmpty && !blocks.any((b) => b is ChecksBlock))
        ChecksBlock(checks).plain,
    ];
    return parts.where((p) => p.trim().isNotEmpty).join('\n\n');
  }
}

/// What a question got back, cut down to what the phone draws.
class AnswerResult {
  const AnswerResult({
    required this.message,
    required this.chatId,
    required this.disabled,
  });

  final BatsiMessage message;

  /// Null when the server kept nothing (a robot's or an AI-off answer).
  final String? chatId;
  final bool disabled;

  static const registerTool = 'onboard_new_employee';

  static AnswerResult? fromJson(Map<String, dynamic> json, {Door? door}) {
    final status = json['status'];
    final said = json['message'];
    final disabled = status == 'AI_DISABLED';
    final chat = json['chatId'];
    final id = !disabled && chat is String && chat.isNotEmpty ? chat : null;
    // Only the onboarding door makes a register draft.
    if (status == 'PENDING_APPROVAL' && door == Door.onboarding) {
      // Nothing of the draft is drawn, kept or called (NH-547, 4.4).
      return AnswerResult(
        message: BatsiMessage(mine: false, text: batsiWords.registerDraft),
        chatId: id,
        disabled: false,
      );
    }
    if (said is! String && json['blocks'] is! List) return null;
    final data = json['structuredData'];
    final checks = <AnswerCheck>[];
    if (data is Map && data['checks'] is List) {
      for (final c in data['checks'] as List) {
        final row = AnswerCheck.fromJson(c);
        if (row != null) checks.add(row);
      }
    }
    return AnswerResult(
      message: BatsiMessage(
        mine: false,
        text: said is String ? said : '',
        blocks: AnswerBlock.listFrom(json['blocks']),
        checks: checks,
      ),
      chatId: id,
      disabled: disabled,
    );
  }
}

/// A saved chat, read back.
class SavedChat {
  const SavedChat({
    required this.id,
    required this.title,
    required this.messages,
  });

  final String id;
  final String title;
  final List<SavedMessage> messages;

  static SavedChat? fromJson(Map<String, dynamic> json) {
    final id = json['chatId'];
    final raw = json['messages'];
    if (id is! String || raw is! List) return null;
    final out = <SavedMessage>[];
    for (final m in raw) {
      if (m is! Map) continue;
      final mine = m['role'] != 'batsi';
      final text = m['text'] is String ? m['text'] as String : '';
      if (mine) {
        out.add(
          SavedMessage(BatsiMessage(mine: true, text: text, typed: true), text),
        );
        continue;
      }
      final tools = m['tools'];
      final draft = tools is List && tools.contains(AnswerResult.registerTool);
      final checks = <AnswerCheck>[];
      if (m['checks'] is List) {
        for (final c in m['checks'] as List) {
          final row = AnswerCheck.fromJson(c);
          if (row != null) checks.add(row);
        }
      }
      out.add(
        SavedMessage(
          draft
              ? BatsiMessage(
                  mine: false,
                  text: batsiWords.registerDraft,
                  typed: true,
                )
              : BatsiMessage(
                  mine: false,
                  text: text,
                  blocks: AnswerBlock.listFrom(m['blocks']),
                  checks: checks,
                  typed: true,
                ),
          text,
        ),
      );
    }
    return SavedChat(
      id: id,
      title: json['title'] is String ? json['title'] as String : '',
      messages: out,
    );
  }
}

/// A saved message as drawn, and the stored words of a person's, which the
/// phone compares with what it asked (after hiding numbers as the server does).
class SavedMessage {
  const SavedMessage(this.message, this.stored);

  final BatsiMessage message;
  final String stored;
}
