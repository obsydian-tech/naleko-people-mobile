import 'dart:async';

import 'package:flutter/foundation.dart';

import 'help_api.dart';
import 'words_count.dart';

enum SearchPhase { idle, waiting, loading, done, failed }

/// The help desk search as typed: two seconds after the last key, from three
/// characters, or at once on the keyboard's search key. The same words are not
/// sent twice in a row, and a late answer to older words is thrown away.
class SearchRunner extends ChangeNotifier {
  SearchRunner(this.api, {this.delay = const Duration(seconds: 2)});

  final HelpApi api;
  final Duration delay;

  SearchPhase phase = SearchPhase.idle;
  List<AnswerLine> results = const [];

  /// What is being shown is the answer to these words.
  String words = '';

  Timer? _timer;
  int _turn = 0;
  String? _sent;
  bool _closed = false;

  /// The trimmed first 100 characters, as they go.
  static String prepare(String typed) => firstCharacters(typed.trim(), 100);

  void typed(String raw) {
    _timer?.cancel();
    final next = prepare(raw);
    if (characters(next) < 3) {
      _turn++;
      _sent = null;
      words = '';
      _set(SearchPhase.idle, const []);
      return;
    }
    if (next == _sent) {
      // Back to the words already asked (or being asked): keep what shows.
      if (phase == SearchPhase.waiting) _set(SearchPhase.done, results);
      return;
    }
    // Other words: an answer still on its way to older ones is thrown away.
    _turn++;
    _sent = null;
    _set(SearchPhase.waiting, phase == SearchPhase.done ? results : const []);
    _timer = Timer(delay, () => _run(next));
  }

  void submit(String raw) {
    _timer?.cancel();
    final next = prepare(raw);
    if (next.isEmpty) return;
    if (next == _sent && phase != SearchPhase.failed) return;
    _run(next);
  }

  /// Nothing is waiting to go out, and nothing late is shown.
  void stop() {
    _timer?.cancel();
    _turn++;
    _sent = null;
    words = '';
    _set(SearchPhase.idle, const []);
  }

  Future<void> retry() => _run(words.isEmpty ? (_sent ?? '') : words);

  Future<void> _run(String next) async {
    if (next.isEmpty) return;
    final turn = ++_turn;
    _sent = next;
    words = next;
    _set(SearchPhase.loading, const []);
    try {
      final found = await api.search(next);
      if (_closed || turn != _turn) return;
      _set(SearchPhase.done, found);
    } catch (_) {
      if (_closed || turn != _turn) return;
      _sent = null;
      _set(SearchPhase.failed, const []);
    }
  }

  void _set(SearchPhase p, List<AnswerLine> r) {
    phase = p;
    results = r;
    if (!_closed) notifyListeners();
  }

  @override
  void dispose() {
    _closed = true;
    _timer?.cancel();
    super.dispose();
  }
}
