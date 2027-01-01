import 'dart:async';
import 'dart:convert';
import 'dart:io' show SocketException;
import 'dart:ui' show VoidCallback;

import '../api/api_client.dart';
import '../auth/auth_controller.dart' show SignInChanged;
import 'batsi_models.dart';

/// What a question asked of Batsi came to, in the ways the chat tells apart
/// (NH-547, 4.6). Nothing else leaves this file.
sealed class AskOutcome {
  const AskOutcome();
}

class Answered extends AskOutcome {
  const Answered(this.result);

  final AnswerResult result;
}

/// 403: this door is closed for the person (switched off, or paused).
class Refused extends AskOutcome {
  const Refused({this.paused = false});

  final bool paused;
}

/// 404 on an open chat.
class ChatMissing extends AskOutcome {
  const ChatMissing();
}

/// 429 with the server's own `retryAfter` seconds: the person's hourly limit.
class HourlyLimit extends AskOutcome {
  const HourlyLimit(this.seconds);

  final int seconds;

  int get minutes => seconds <= 0 ? 1 : (seconds + 59) ~/ 60;
}

/// 429 without `retryAfter`, 500, 502, a body nobody can read, a second 401.
class CouldNot extends AskOutcome {
  const CouldNot();
}

/// The connection certainly never opened. Nothing was sent.
class Offline extends AskOutcome {
  const Offline();
}

/// Cut off, 503, 504 or no answer in time: the answer may have been finished
/// and kept all the same, so the app looks before it asks again.
class Lost extends AskOutcome {
  const Lost();
}

/// 401 that no renewing cured.
class SignInRefused extends AskOutcome {
  const SignInRefused();
}

class BatsiModules {
  const BatsiModules({required this.askBatsi, required this.recruitment});

  final bool askBatsi;
  final bool recruitment;
}

class ChatPage {
  const ChatPage(this.chats, this.next);

  final List<ChatHead> chats;
  final String? next;
}

/// The one way the Batsi screens talk to the servers. Tests replace it.
abstract class BatsiApi {
  /// The company's modules. Null when the read failed or could not be
  /// understood.
  Future<BatsiModules?> modules();

  Future<AskOutcome> ask({
    required Door door,
    required String message,
    required Map<String, dynamic> screenContext,
    String? chatId,
    VoidCallback? onSending,
  });

  /// Throws [ApiException] for a refusal and anything else for no answer.
  Future<ChatPage> listChats({String? next});
  Future<SavedChat> getChat(String id);
  Future<void> deleteChat(String id);
  Future<void> deleteAll();
}

/// The real one: the company's own address for the modules, Batsi's address
/// for everything else.
class HttpBatsiApi implements BatsiApi {
  HttpBatsiApi({
    required this.main,
    required this.batsi,
    this.renewToken,
    this.answerLimit = const Duration(seconds: 35),
    this.readLimit = const Duration(seconds: 30),
  });

  final ApiClient main;
  final ApiClient batsi;

  /// Gives a renewed sign-in token for the one retry after a 401. Null: no
  /// renewing, a 401 is final.
  final Future<String?> Function()? renewToken;
  final Duration answerLimit;
  final Duration readLimit;

  @override
  Future<BatsiModules?> modules() async {
    try {
      final answer = await main.getJson(
        '/v1/company/modules',
        timeout: readLimit,
      );
      final list = answer['modules'];
      if (list is! List || !list.every((m) => m is String)) return null;
      return BatsiModules(
        askBatsi: list.contains('ask_batsi'),
        recruitment: list.contains('recruitment'),
      );
    } catch (_) {
      return null;
    }
  }

  static String _path(Door door) => door == Door.recruitment
      ? '/agent/v1/talentflow/chat'
      : '/agent/v1/ai-chat';

  @override
  Future<AskOutcome> ask({
    required Door door,
    required String message,
    required Map<String, dynamic> screenContext,
    String? chatId,
    VoidCallback? onSending,
  }) async {
    final body = {
      'message': message,
      'chatId': ?chatId,
      'screenContext': screenContext,
    };
    var renewed = false;
    Future<String?> Function()? override;
    while (true) {
      try {
        // The count of 65 seconds starts here, and again after a renewal.
        onSending?.call();
        final json = await batsi.postJson(
          _path(door),
          body,
          timeout: answerLimit,
          tokenOverride: override,
        );
        final result = AnswerResult.fromJson(json, door: door);
        return result == null ? const CouldNot() : Answered(result);
      } on ApiException catch (e) {
        switch (e.statusCode) {
          case 401:
            final renew = renewToken;
            if (renewed || renew == null) return const SignInRefused();
            renewed = true;
            final fresh = await renew();
            if (fresh == null) return const SignInRefused();
            override = () async => fresh;
            continue;
          case 403:
            return Refused(paused: e.words == 'Company paused');
          case 404:
            return const ChatMissing();
          case 429:
            final seconds = _retryAfter(e.body);
            return seconds == null ? const CouldNot() : HourlyLimit(seconds);
          case 503 || 504:
            return const Lost();
          default:
            return const CouldNot();
        }
      } on TimeoutException {
        return const Lost();
      } on FormatException {
        return const CouldNot();
      } on SignInChanged {
        rethrow;
      } catch (e) {
        return connectionNeverOpened(e) ? const Offline() : const Lost();
      }
    }
  }

  static int? _retryAfter(String body) {
    try {
      final decoded = jsonDecode(body);
      final v = decoded is Map ? decoded['retryAfter'] : null;
      if (v is num && v >= 0) return v.ceil();
    } on FormatException {
      return null;
    }
    return null;
  }

  @override
  Future<ChatPage> listChats({String? next}) async {
    final q = next == null
        ? ''
        : '?nextToken=${Uri.encodeQueryComponent(next)}';
    final json = await batsi.getJson('/v1/chats$q', timeout: readLimit);
    final raw = json['chats'];
    if (raw is! List) throw const FormatException('chats');
    final chats = <ChatHead>[];
    for (final c in raw) {
      final head = ChatHead.fromJson(c);
      if (head != null) chats.add(head);
    }
    final token = json['nextToken'];
    return ChatPage(chats, token is String && token.isNotEmpty ? token : null);
  }

  @override
  Future<SavedChat> getChat(String id) async {
    final json = await batsi.getJson(
      '/v1/chats/${Uri.encodeComponent(id)}',
      timeout: readLimit,
    );
    final chat = SavedChat.fromJson(json);
    if (chat == null) throw const FormatException('chat');
    return chat;
  }

  @override
  Future<void> deleteChat(String id) async {
    await batsi.deleteJson(
      '/v1/chats/${Uri.encodeComponent(id)}',
      timeout: readLimit,
    );
  }

  @override
  Future<void> deleteAll() async {
    await batsi.deleteJson('/v1/chats', timeout: readLimit);
  }
}

/// True only when the phone can tell that nothing left it: the address could
/// not be found or the network was not there. Anything unclear is a lost
/// answer, never "offline" (NH-547, 4.6).
bool connectionNeverOpened(Object error) {
  if (error is! SocketException) return false;
  // Only the system's words for "never got a line": a line that broke while
  // reading or writing opened first ("Read failed", "Write failed").
  final said = error.message.toLowerCase();
  return said.contains('failed host lookup') ||
      said.contains('connection failed') ||
      said.contains('connection refused');
}
