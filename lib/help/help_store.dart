import 'package:flutter/widgets.dart';

import '../api/api_client.dart';
import 'help_api.dart';

/// What the help screens know for one sign-in. It lives in memory only: the
/// questions, answers, drafts and contacts go when the person signs out or
/// another signs in (the screen that holds it is then gone), and an answer
/// that arrives after that is dropped. Nothing here is written to storage or a
/// log.
class HelpStore extends ChangeNotifier {
  HelpStore({required this.api, DateTime Function()? clock})
    : _clock = clock ?? DateTime.now;

  final HelpApi api;
  final DateTime Function() _clock;

  bool _closed = false;

  /// Counts every [forget], so an answer that comes after it is dropped.
  int _epoch = 0;

  // ---- Is Help open to this person? -----------------------------------

  /// Null: not known yet, or the check failed. The tab stays.
  bool? open;
  DateTime? _askedAt;
  bool _asking = false;

  /// Ask `/today`. After a 403 it asks again at most once a minute.
  Future<void> checkOpen({bool force = false}) async {
    if (_asking) return;
    final now = _clock();
    if (!force &&
        open == false &&
        _askedAt != null &&
        now.difference(_askedAt!) < const Duration(minutes: 1)) {
      return;
    }
    _asking = true;
    _askedAt = now;
    final epoch = _epoch;
    try {
      final result = await api.isOpen();
      if (_closed || epoch != _epoch) return;
      if (open != result) {
        open = result;
        notifyListeners();
      }
    } catch (_) {
      // No signal never looks like closed. Keep what was known.
    } finally {
      _asking = false;
    }
  }

  /// Help turned out closed while a screen of it was open.
  void closedNow() {
    if (open == false) return;
    open = false;
    _askedAt = _clock();
    if (!_closed) notifyListeners();
  }

  // ---- The Help tab ----------------------------------------------------

  List<AnswerLine> often = const [];
  List<QuestionLine>? questions;
  bool homeFailed = false;
  bool listFailed = false;
  bool loadingHome = false;
  int _homeTurn = 0;

  Future<void> loadHome() async {
    final turn = ++_homeTurn;
    loadingHome = true;
    var refused = false;
    Future<T?> read<T>(
      Future<T> Function() call,
      void Function() failed,
    ) async {
      try {
        return await call();
      } on ApiException catch (e) {
        if (e.statusCode == 403) refused = true;
        failed();
      } catch (_) {
        failed();
      }
      return null;
    }

    var oftenFailed = false;
    var listBad = false;
    final results = await Future.wait([
      read(api.often, () => oftenFailed = true),
      read(api.questions, () => listBad = true),
    ]);
    if (_closed || turn != _homeTurn) return;
    loadingHome = false;
    homeFailed = oftenFailed;
    listFailed = listBad;
    final o = results[0] as List<AnswerLine>?;
    final q = results[1] as List<QuestionLine>?;
    if (o != null) often = o;
    if (q != null) questions = q;
    if (refused) {
      open = false;
      _askedAt = _clock();
    }
    notifyListeners();
  }

  // ---- Asking ------------------------------------------------------------

  /// Where the question is typed. It lives here, not in the tab: the shell
  /// throws a tab away on each switch.
  final compose = TextEditingController();

  String? _idWords;
  String? _idValue;

  /// Set when the question is asked from an answer.
  String? afterItem;

  /// Who will read it, when it has been read.
  AskForm? form;

  /// The id belongs to the trimmed words alone: kept until a send succeeds or
  /// the words change. A new `seen` or another `after_item` keeps it, because
  /// the server looks for a repeat before it looks at either.
  String requestIdFor(String trimmed) {
    if (_idWords != trimmed || _idValue == null) {
      _idWords = trimmed;
      _idValue = newRequestId();
    }
    return _idValue!;
  }

  /// A send went through: the words and their id are done with. The box is
  /// cleared only if it still holds the words that were sent; words typed
  /// while it was sending stay.
  void sentOk(String sent) {
    if (compose.text.trim() == sent) compose.clear();
    _idWords = null;
    _idValue = null;
    afterItem = null;
    notifyListeners();
  }

  /// The next send gets a new id (the server says this one is used).
  void forgetId() {
    _idValue = null;
  }

  /// Choosing "Yes" on "Is this private, or about someone in HR?" (and
  /// "Something private" on the Help tab): the typed words and their id are
  /// wiped so they cannot be sent by mistake later.
  void wipeDraft() {
    compose.clear();
    _idWords = null;
    _idValue = null;
    afterItem = null;
    notifyListeners();
  }

  // ---- Writing back, one draft for each question ------------------------

  final _replies = <String, ReplyDraft>{};

  ReplyDraft replyDraft(String questionId) =>
      _replies.putIfAbsent(questionId, ReplyDraft.new);

  void forgetReply(String questionId) => _replies.remove(questionId)?.dispose();

  // ---- Private contacts ---------------------------------------------------

  Contacts? contacts;

  bool get isClosed => _closed;

  /// The person, the company or a right changed (NH-554, A-19): nothing kept
  /// stays, at once, even though the old screen is still fading out. The text
  /// boxes are emptied, not disposed, because that screen still holds them.
  void forget() {
    _epoch++;
    _homeTurn++;
    often = const [];
    questions = null;
    contacts = null;
    form = null;
    afterItem = null;
    homeFailed = false;
    listFailed = false;
    loadingHome = false;
    open = null;
    _askedAt = null;
    _asking = false;
    compose.clear();
    _idWords = null;
    _idValue = null;
    for (final d in _replies.values) {
      d.controller.clear();
      d.forgetId();
    }
    notifyListeners();
  }

  @override
  void notifyListeners() {
    if (!_closed) super.notifyListeners();
  }

  @override
  void dispose() {
    _closed = true;
    compose.dispose();
    for (final d in _replies.values) {
      d.dispose();
    }
    _replies.clear();
    questions = null;
    contacts = null;
    form = null;
    super.dispose();
  }
}

/// The words being written back on one question, and the id that goes with
/// them.
class ReplyDraft {
  final controller = TextEditingController();
  String? _words;
  String? _id;

  String requestIdFor(String trimmed) {
    if (_words != trimmed || _id == null) {
      _words = trimmed;
      _id = newRequestId();
    }
    return _id!;
  }

  void sentOk(String sent) {
    if (controller.text.trim() == sent) controller.clear();
    _words = null;
    _id = null;
  }

  /// The server says this id is used: the next send gets a new one.
  void forgetId() => _id = null;

  void dispose() => controller.dispose();
}
