import 'dart:async';
import 'dart:ui' show VoidCallback;

import 'package:people_mobile/api/api_client.dart';
import 'package:people_mobile/batsi/batsi_api.dart';
import 'package:people_mobile/batsi/batsi_models.dart';

/// One question the fake was asked. The test answers it when it likes.
class Ask {
  Ask(this.door, this.message, this.chatId, this.context);

  final Door door;
  final String message;
  final String? chatId;
  final Map<String, dynamic> context;
  final _done = Completer<AskOutcome>();

  void answer(AskOutcome outcome) => _done.complete(outcome);
  void fail(Object error) => _done.completeError(error);
  bool get answered => _done.isCompleted;
}

/// Batsi's server, in memory. No AI is called anywhere.
class FakeBatsiApi implements BatsiApi {
  BatsiModules? modulesAnswer = const BatsiModules(
    askBatsi: true,
    recruitment: false,
  );
  int moduleReads = 0;

  final asks = <Ask>[];

  /// Pages `listChats` gives, by token: null is the first page.
  var pages = <String?, ChatPage>{null: const ChatPage([], null)};
  Object? listError;
  int listReads = 0;
  final chats = <String, SavedChat>{};
  Object? chatError;
  int chatReads = 0;
  Object? deleteError;
  final deleted = <String>[];
  int deletedAll = 0;

  @override
  Future<BatsiModules?> modules() async {
    moduleReads++;
    return modulesAnswer;
  }

  @override
  Future<AskOutcome> ask({
    required Door door,
    required String message,
    required Map<String, dynamic> screenContext,
    String? chatId,
    VoidCallback? onSending,
  }) {
    onSending?.call();
    final a = Ask(door, message, chatId, screenContext);
    asks.add(a);
    return a._done.future;
  }

  @override
  Future<ChatPage> listChats({String? next}) async {
    listReads++;
    final e = listError;
    if (e != null) throw e;
    return pages[next] ?? const ChatPage([], null);
  }

  @override
  Future<SavedChat> getChat(String id) async {
    chatReads++;
    final e = chatError;
    if (e != null) throw e;
    final c = chats[id];
    if (c == null) throw ApiException(404, '{"error":"Not found"}');
    return c;
  }

  @override
  Future<void> deleteChat(String id) async {
    final e = deleteError;
    if (e != null) throw e;
    deleted.add(id);
    chats.remove(id);
  }

  @override
  Future<void> deleteAll() async {
    final e = deleteError;
    if (e != null) throw e;
    deletedAll++;
  }
}

ChatHead head(
  String id,
  String title, {
  DateTime? updated,
  Door door = Door.onboarding,
}) => ChatHead(id: id, title: title, updated: updated, door: door);

AnswerResult answerOf(
  String words, {
  String? chatId = 'chat_1',
  List<Map<String, dynamic>>? blocks,
  List<Map<String, String>>? checks,
  String status = 'COMPLETE',
}) => AnswerResult.fromJson({
  'message': words,
  'chatId': ?chatId,
  'status': status,
  'blocks': ?blocks,
  'structuredData': {'checks': ?checks, 'rows': 'raw look-up data'},
})!;

SavedChat saved(
  String id,
  String title,
  List<(bool, String)> messages, {
  List<String>? tools,
}) => SavedChat.fromJson({
  'chatId': id,
  'title': title,
  'messages': [
    for (final (mine, text) in messages)
      {
        'role': mine ? 'person' : 'batsi',
        'text': text,
        if (!mine && tools != null) 'tools': tools,
      },
  ],
})!;
