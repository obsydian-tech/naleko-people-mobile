import 'dart:async';

import 'package:flutter/widgets.dart';

import '../api/api_client.dart';
import '../auth/auth_controller.dart' show SignInChanged;
import '../onboarding/words.dart';
import 'batsi_api.dart';
import 'batsi_models.dart';
import 'batsi_words.dart';
import 'redact.dart';

enum ListState { idle, loading, ok, failed }

/// A real new starter with a future start date, for the second question card.
class Starter {
  const Starter(this.name, this.day);

  final String name;
  final String day;
}

/// One chat with Batsi, for one sign-in (NH-547). Everything here lives in
/// memory and is emptied by [forget]: nothing is written to storage or logs.
class BatsiController extends ChangeNotifier {
  BatsiController({
    required this.api,
    this.isLocked = _never,
    this.onClosed,
    this.onChatsChanged,
    this.tick = const Duration(seconds: 1),
    this.starter,
  });

  static bool _never() => false;

  final BatsiApi api;

  /// True while the app is covered by the face or fingerprint check: no read
  /// starts, and an answer that arrives waits.
  final bool Function() isLocked;

  /// A door said 403 and the chat list said 403 too: Batsi is off.
  final VoidCallback? onClosed;
  final VoidCallback? onChatsChanged;
  final Duration tick;

  /// A real new starter, when there is one. Null: no such question card.
  final Starter? Function()? starter;

  // ------------------------------------------------------------------ state

  final draft = TextEditingController();
  final _messages = <BatsiMessage>[];
  List<BatsiMessage> get messages => List.unmodifiable(_messages);

  String? chatId;
  String title = '';
  Door door = Door.onboarding;

  /// "Looking at {name}": set when Batsi is opened from a person's record.
  ({String id, String name})? looking;

  bool _thinking = false;
  bool get thinking => _thinking;

  /// True while the last answer is still being typed in.
  bool get typing => _messages.isNotEmpty && _isUntyped(_messages.last);

  bool get busy => _thinking || typing;

  /// The company's switch was found off: the box is disabled everywhere.
  bool off = false;

  /// "We could not open this chat." is showing.
  bool openFailed = false;
  bool opening = false;

  String _retryText = '';
  Door _retryDoor = Door.onboarding;
  int _serverCount = 0;

  int _turn = 0;
  bool _alive = true;

  /// A second tap right after Send must not become a Stop: Stop is only
  /// listened to a moment after the question left.
  bool _stopArmed = false;
  Timer? _arm;
  int _secs = 0;

  /// The second, on the phone's own count, when the question last left.
  int _sentAt = 0;
  Timer? _ticker;

  // The list of chats.
  final _chats = <ChatHead>[];
  List<ChatHead> get chats => List.unmodifiable(_chats);
  ListState listState = ListState.idle;
  bool listComplete = false;
  static const maxPages = 20;
  int _listTurn = 0;

  bool get hasChat => chatId != null || _messages.isNotEmpty;

  static bool _isUntyped(BatsiMessage m) =>
      !m.mine && m.note == null && !m.typed && m.spoken.isNotEmpty;

  // ------------------------------------------------------------- the box

  /// Who asked what, for the three cards.
  List<String> cards({required bool canRecruit}) {
    final s = starter?.call();
    return [
      batsiAskDocuments,
      if (s != null) batsiAskReady(s.name, s.day),
      if (canRecruit) batsiAskAtRisk,
    ];
  }

  /// A question card was tapped: one tap asks. The recruitment card goes to
  /// the recruitment door.
  void askCard(String text) =>
      send(text, door: text == batsiAskAtRisk ? Door.recruitment : null);

  Map<String, dynamic> _context(Door d) {
    if (d == Door.recruitment) return {'view': 'recruitment'};
    final who = looking;
    if (who != null) return {'view': 'person', 'employeeId': who.id};
    return {'view': 'today'};
  }

  // ------------------------------------------------------------ asking

  /// Asks one question. Only one runs at a time: a second tap does nothing.
  Future<void> send(String raw, {Door? door, bool again = false}) async {
    final text = raw.trim();
    if (text.isEmpty || busy || off || opening || !_alive) return;
    _thinking = true;
    final turn = ++_turn;
    final existing = chatId;
    final useDoor = existing != null ? this.door : (door ?? Door.onboarding);
    if (again) {
      if (_messages.isNotEmpty && _messages.last.note != null) {
        _messages.removeLast();
      }
    } else {
      _messages.add(BatsiMessage(mine: true, text: text, typed: true));
    }
    openFailed = false;
    if (!again) draft.clear();
    _retryText = text;
    _retryDoor = useDoor;
    _secs = 0;
    _sentAt = 0;
    _ticker?.cancel();
    _ticker = Timer.periodic(tick, (_) => _secs++);
    _stopArmed = false;
    _arm?.cancel();
    _arm = Timer(const Duration(milliseconds: 350), () => _stopArmed = true);
    notifyListeners();

    // Before the first question of a new chat: the newest page of chats, so a
    // lost answer can be told from the chats that were there already.
    // The unlock is waited for first, then the list is read, then the
    // question goes.
    Set<String>? baseline;
    final countBefore = _serverCount;
    await _waitWhileLocked(turn);
    if (!_current(turn)) return;
    if (existing == null) {
      baseline = await _newestIds();
      if (!_current(turn)) return;
      await _waitWhileLocked(turn);
      if (!_current(turn)) return;
    }

    final AskOutcome outcome;
    try {
      outcome = await api.ask(
        door: useDoor,
        message: text,
        chatId: existing,
        screenContext: _context(useDoor),
        onSending: () => _sentAt = _secs,
      );
    } on SignInChanged {
      _stop();
      return;
    }
    if (!_current(turn)) return;
    await _waitWhileLocked(turn);
    if (!_current(turn)) return;

    switch (outcome) {
      case Answered(:final result):
        _answered(result, text, useDoor, existing);
      case Refused(:final paused):
        await _refused(turn, paused);
      case ChatMissing():
        // Nothing was sent that matters: the question goes back in the box.
        _messages.removeLast();
        draft.text = text;
        _endAsk();
        openFailed = true;
        _messages.add(
          BatsiMessage(
            mine: false,
            text: batsiWords.openFailed,
            note: Note.openFailed,
          ),
        );
        notifyListeners();
      case HourlyLimit(:final minutes):
        _note(batsiLimit(minutes), Note.plain);
      case Offline():
        _messages.removeLast();
        draft.text = text;
        _note(batsiWords.offline, Note.plain);
      case CouldNot() || SignInRefused():
        _note(batsiWords.error, Note.retry);
      case Lost():
        await _recover(turn, text, useDoor, existing, countBefore, baseline);
    }
  }

  bool _current(int turn) => _alive && turn == _turn;

  void _endAsk() {
    _thinking = false;
    _ticker?.cancel();
    _ticker = null;
    _arm?.cancel();
    _arm = null;
  }

  void _note(String words, Note kind) {
    _endAsk();
    _messages.add(BatsiMessage(mine: false, text: words, note: kind));
    notifyListeners();
  }

  void _answered(AnswerResult r, String text, Door used, String? before) {
    _endAsk();
    _messages.add(r.message);
    final id = r.chatId;
    if (id != null) {
      if (before == null) {
        chatId = id;
        door = used;
        title = chatTitleOf(text);
        _serverCount = 2;
        _chats.insert(
          0,
          ChatHead(id: id, title: title, updated: DateTime.now(), door: used),
        );
        onChatsChanged?.call();
      } else {
        _serverCount += 2;
      }
    }
    notifyListeners();
  }

  Future<void> _refused(int turn, bool paused) async {
    if (paused) {
      _note(onboardingWords.paused, Note.plain);
      return;
    }
    // This chat only. The list says whether Batsi is off altogether.
    try {
      await api.listChats();
    } on ApiException catch (e) {
      if (!_current(turn)) return;
      if (e.statusCode == 403) {
        _endAsk();
        off = true;
        notifyListeners();
        onClosed?.call();
        return;
      }
    } catch (_) {
      if (!_current(turn)) return;
    }
    if (!_current(turn)) return;
    _note(batsiWords.error, Note.plain);
  }

  // --------------------------------------------------- a lost answer

  /// The program may work for 60 seconds but the line to the phone is cut at
  /// 30: the answer can be finished, paid for and kept all the same. So the
  /// app looks before it asks again: after 5, 15 and 30 seconds, and once
  /// more no earlier than 65 seconds after the question was sent. Only that
  /// last look may say "not found". It never sends the question again.
  Future<void> _recover(
    int turn,
    String text,
    Door used,
    String? before,
    int countBefore,
    Set<String>? baseline,
  ) async {
    final lostAt = _secs;
    final looks = [lostAt + 5, lostAt + 15, lostAt + 30];
    // No earlier than 65 seconds after the question left.
    final last = lostAt + 31 > _sentAt + 65 ? lostAt + 31 : _sentAt + 65;
    Future<bool> waitFor(int at) async {
      while (_secs < at) {
        await Future<void>.delayed(tick);
        if (!_current(turn)) return false;
      }
      await _waitWhileLocked(turn);
      return _current(turn);
    }

    for (final at in [...looks, last]) {
      if (!await waitFor(at)) return;
      final look = await _look(text, used, before, countBefore, baseline);
      if (!_current(turn)) return;
      if (look.found != null) {
        _found(look.found!, look.answerAt, used, text);
        return;
      }
      if (at == last && !look.read) {
        // A failed read is not a look: keep looking, about every 15 seconds,
        // until one read works. Stop stays available.
        var again = _secs;
        while (true) {
          again += 15;
          if (!await waitFor(again)) return;
          final next = await _look(text, used, before, countBefore, baseline);
          if (!_current(turn)) return;
          if (next.found != null) {
            _found(next.found!, next.answerAt, used, text);
            return;
          }
          if (next.read) break;
        }
      }
    }
    _note(batsiWords.error, Note.retry);
  }

  /// One look. [read] is false when the read itself failed: that is not a
  /// look, so it never says "not found".
  Future<({SavedChat? found, int answerAt, bool read})> _look(
    String text,
    Door used,
    String? before,
    int countBefore,
    Set<String>? baseline,
  ) async {
    const none = (found: null, answerAt: -1, read: true);
    try {
      if (before != null) {
        final chat = await api.getChat(before);
        // Every message from the count on: an earlier question that was
        // stopped may have been kept too. The last pair that fits wins.
        final want = storedTextOf(text);
        for (var i = chat.messages.length - 2; i >= countBefore; i--) {
          if (chat.messages[i].message.mine &&
              chat.messages[i].stored == want &&
              !chat.messages[i + 1].message.mine) {
            return (found: chat, answerAt: i + 1, read: true);
          }
        }
        return none;
      }
      if (baseline == null) return none;
      final page = await api.listChats();
      final title = chatTitleOf(text);
      final fit = [
        for (final c in page.chats)
          if (!baseline.contains(c.id) && c.title == title) c,
      ];
      if (fit.length != 1) return none;
      final chat = await api.getChat(fit.single.id);
      final first = chat.messages.isEmpty ? null : chat.messages.first;
      if (first == null ||
          !first.message.mine ||
          first.stored != storedTextOf(text) ||
          chat.messages.length < 2) {
        return none;
      }
      return (found: chat, answerAt: 1, read: true);
    } on ApiException catch (e) {
      // The server answered and refused (deleted on the web, Batsi off):
      // that is a read, and it says not found.
      final refused = e.statusCode >= 400 && e.statusCode < 500;
      return (found: null, answerAt: -1, read: refused);
    } catch (_) {
      return (found: null, answerAt: -1, read: false);
    }
  }

  void _found(SavedChat chat, int answerAt, Door used, String text) {
    _endAsk();
    final answer = chat.messages[answerAt].message;
    // What came back is new to this screen: it types in.
    _messages.add(
      BatsiMessage(
        mine: false,
        text: answer.text,
        blocks: answer.blocks,
        checks: answer.checks,
      ),
    );
    final wasNew = chatId == null;
    chatId = chat.id;
    door = used;
    if (wasNew) {
      title = chatTitleOf(text);
      _chats.insert(
        0,
        ChatHead(
          id: chat.id,
          title: title,
          updated: DateTime.now(),
          door: used,
        ),
      );
      onChatsChanged?.call();
    }
    _serverCount = chat.messages.length;
    notifyListeners();
  }

  Future<Set<String>?> _newestIds() async {
    try {
      final page = await api.listChats();
      return {for (final c in page.chats) c.id};
    } catch (_) {
      return null;
    }
  }

  Future<void> _waitWhileLocked(int turn) async {
    while (isLocked() && _current(turn)) {
      await Future<void>.delayed(tick);
    }
  }

  // --------------------------------------------------------- stop, again

  /// Stop while thinking: a late answer is never drawn. The server finishes
  /// anyway. Stop while typing: the rest shows at once.
  void stop() {
    if (_thinking) {
      if (!_stopArmed) return;
      _turn++;
      _endAsk();
      _messages.add(
        BatsiMessage(mine: false, text: batsiWords.stopped, note: Note.plain),
      );
      notifyListeners();
    } else if (typing) {
      finishTyping();
    }
  }

  void _stop() {
    _turn++;
    _endAsk();
    notifyListeners();
  }

  /// The last answer is all there (typed in, or shown at once).
  void finishTyping() {
    if (!typing) return;
    _messages[_messages.length - 1] = _messages.last.asTyped();
    notifyListeners();
  }

  /// Try again: the last question once more, in the same chat. A new paid
  /// question, so only on a tap.
  Future<void> tryAgain() {
    var text = _retryText;
    if (text.isEmpty) {
      for (final m in _messages.reversed) {
        if (m.mine) {
          text = m.text;
          break;
        }
      }
    }
    return send(text, door: chatId == null ? _retryDoor : door, again: true);
  }

  /// There is a question to ask again.
  bool get canAskAgain =>
      !busy &&
      !off &&
      (chatId != null ? _messages.any((m) => m.mine) : _retryText.isNotEmpty);

  // ------------------------------------------------------- chats, opened

  /// A later read says Batsi is on: the chat opens again.
  void clearOff() {
    if (!off) return;
    off = false;
    notifyListeners();
  }

  /// A new chat: the screen is empty, the person's record line goes.
  void newChat({bool keepLooking = false}) {
    _turn++;
    _endAsk();
    _messages.clear();
    chatId = null;
    title = '';
    door = Door.onboarding;
    _serverCount = 0;
    _retryText = '';
    _retryDoor = Door.onboarding;
    openFailed = false;
    opening = false;
    if (!keepLooking) looking = null;
    notifyListeners();
  }

  /// Opens a saved chat, read again from the server every time.
  Future<void> openChat(ChatHead head) async {
    if (_thinking) stop();
    final turn = ++_turn;
    _endAsk();
    opening = true;
    openFailed = false;
    _retryText = '';
    _retryDoor = head.door;
    chatId = null;
    _messages.clear();
    title = head.title;
    notifyListeners();
    await _waitWhileLocked(turn);
    if (!_current(turn)) return;
    try {
      final chat = await api.getChat(head.id);
      if (!_current(turn)) return;
      _messages
        ..clear()
        ..addAll(chat.messages.map((m) => m.message));
      chatId = chat.id;
      title = chat.title.isEmpty ? head.title : chat.title;
      door = head.door;
      _serverCount = chat.messages.length;
      opening = false;
    } on SignInChanged {
      return;
    } catch (_) {
      if (!_current(turn)) return;
      opening = false;
      openFailed = true;
      _messages.add(
        BatsiMessage(
          mine: false,
          text: batsiWords.openFailed,
          note: Note.openFailed,
        ),
      );
    }
    notifyListeners();
  }

  // --------------------------------------------------------- the list

  /// Reads the person's chats, a page after another, at most 20 pages.
  Future<void> loadChats() async {
    if (!_alive || off || isLocked()) return;
    final turn = ++_listTurn;
    listState = ListState.loading;
    listComplete = false;
    notifyListeners();
    final got = <ChatHead>[];
    String? next;
    var pages = 0;
    try {
      do {
        final page = await api.listChats(next: next);
        if (!_alive || turn != _listTurn) return;
        got.addAll(page.chats);
        next = page.next;
        pages++;
        // Search covers what is there and fills in as pages come.
        _chats
          ..clear()
          ..addAll(got);
        notifyListeners();
      } while (next != null && pages < maxPages);
      listComplete = next == null;
      listState = ListState.ok;
    } on ApiException catch (e) {
      if (!_alive || turn != _listTurn) return;
      listState = ListState.failed;
      if (e.statusCode == 403) {
        off = true;
        onClosed?.call();
      }
    } catch (_) {
      if (!_alive || turn != _listTurn) return;
      listState = ListState.failed;
    }
    notifyListeners();
  }

  /// Gone from the screen only after the server says so.
  Future<bool> deleteChat(ChatHead head) async {
    if (busy) return false;
    try {
      await api.deleteChat(head.id);
    } catch (_) {
      return false;
    }
    if (!_alive) return true;
    _chats.removeWhere((c) => c.id == head.id);
    if (chatId == head.id) newChat(keepLooking: true);
    notifyListeners();
    return true;
  }

  Future<bool> deleteAll() async {
    if (busy) return false;
    try {
      await api.deleteAll();
    } catch (_) {
      return false;
    }
    if (!_alive) return true;
    _chats.clear();
    listState = ListState.ok;
    listComplete = true;
    newChat(keepLooking: true);
    return true;
  }

  // ------------------------------------------------------------ leaving

  /// Sign-out, or another person, company or rights: everything goes, and a
  /// late answer is dropped.
  void forget() {
    _turn++;
    _listTurn++;
    _ticker?.cancel();
    _ticker = null;
    _arm?.cancel();
    _arm = null;
    _thinking = false;
    _messages.clear();
    _chats.clear();
    chatId = null;
    title = '';
    looking = null;
    draft.clear();
    listState = ListState.idle;
    off = false;
    openFailed = false;
    opening = false;
    _serverCount = 0;
    _retryText = '';
    notifyListeners();
  }

  @override
  void dispose() {
    _alive = false;
    _ticker?.cancel();
    _arm?.cancel();
    draft.dispose();
    super.dispose();
  }
}
