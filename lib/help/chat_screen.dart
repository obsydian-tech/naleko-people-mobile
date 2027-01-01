import 'dart:async';

import 'package:flutter/scheduler.dart';
import 'package:material_ui/material_ui.dart';
import 'package:phone_parts/phone_parts.dart';

import '../device/links.dart';
import '../device/privacy_cover.dart';
import 'help_api.dart';
import 'help_errors.dart';
import 'help_store.dart';
import 'help_words.dart';
import 'readers_line.dart';
import 'words_count.dart';

/// One question as a chat: yours on the right, HR's on the left.
class ChatScreen extends StatefulWidget {
  const ChatScreen({
    super.key,
    required this.store,
    required this.links,
    required this.questionId,
    this.first,
    this.refreshEvery = const Duration(seconds: 30),
  });

  final HelpStore store;
  final LinkOpener links;
  final String questionId;

  /// What the send gave back, so the chat opens with it.
  final Question? first;
  final Duration refreshEvery;

  @override
  State<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends State<ChatScreen> with WidgetsBindingObserver {
  final _scroll = ScrollController();
  Question? _q;
  bool _failed = false;
  bool _sending = false;
  String? _error;
  bool _front = true;
  bool _gone = false;
  Timer? _timer;
  int _turn = 0;

  /// Messages there when the chat first opened: only later ones are read out.
  Set<String>? _first;

  HelpStore get _store => widget.store;
  ReplyDraft get _draft => _store.replyDraft(widget.questionId);

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _q = widget.first;
    _store.addListener(_storeChanged);
    _refresh();
    _timer = Timer.periodic(widget.refreshEvery, (_) {
      // Not in the background.
      if (_front && mounted) _refresh();
    });
  }

  void _storeChanged() {
    if (mounted && _store.open == false) {
      Navigator.of(context).popUntil((r) => r.isFirst);
    }
  }

  @override
  void dispose() {
    _store.removeListener(_storeChanged);
    WidgetsBinding.instance.removeObserver(this);
    _timer?.cancel();
    _scroll.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _front = state == AppLifecycleState.resumed;
    if (_front) _refresh();
  }

  bool get _atBottom =>
      !_scroll.hasClients ||
      _scroll.position.maxScrollExtent - _scroll.offset < 60;

  Future<void> _refresh() async {
    final turn = ++_turn;
    try {
      final q = await _store.api.question(widget.questionId);
      if (!mounted || _store.isClosed || turn != _turn) return;
      _take(q);
    } catch (e) {
      if (!mounted || turn != _turn) return;
      final f = classify(e);
      if (f == Failure.gone) return _leave();
      if (f == Failure.closed) {
        // Help may have been closed: ask, and the store sends us Home. If it
        // is still open and there is nothing to show yet, say so.
        await _store.checkOpen(force: true);
        if (mounted && _store.open != false && _q == null) {
          setState(() => _failed = true);
        }
        return;
      }
      if (_q == null) setState(() => _failed = true);
    }
  }

  void _take(Question q) {
    _first ??= {for (final m in q.messages) m.id};
    final follow = _q == null || _atBottom;
    setState(() {
      _q = q;
      _failed = false;
    });
    if (follow) _toEnd();
  }

  void _toEnd() => SchedulerBinding.instance.addPostFrameCallback((_) {
    if (_scroll.hasClients) {
      _scroll.jumpTo(_scroll.position.maxScrollExtent);
    }
  });

  void _leave() {
    if (_gone) return;
    _gone = true;
    _store.loadHome();
    Navigator.of(context).maybePop();
  }

  Future<void> _send(String raw) async {
    final q = _q;
    if (_sending || q == null) return;
    final words = raw.trim();
    if (words.isEmpty) {
      setState(() => _error = helpWords.required);
      return;
    }
    if (characters(words) > 4000) {
      setState(() => _error = helpWords.tooLong);
      return;
    }
    // A refresh already on its way must not take the new message off.
    _turn++;
    setState(() {
      _sending = true;
      _error = null;
    });
    try {
      final back = await _store.api.reply(
        questionId: q.id,
        requestId: _draft.requestIdFor(words),
        words: words,
        seen: q.seen,
      );
      if (_store.isClosed) return;
      // The box clears only now: the server has the message, and only if it
      // still holds what was sent.
      _draft.sentOk(words);
      _store.loadHome();
      if (!mounted) return;
      _take(back);
      _toEnd();
    } catch (e) {
      if (!mounted) return;
      final f = classify(e);
      switch (f) {
        case Failure.changed:
          await _refresh();
          if (mounted) setState(() => _error = helpWords.changed);
        case Failure.used:
          _draft.forgetId();
          setState(() => _error = helpWords.notSent);
        case Failure.gone:
          _leave();
        case Failure.closed:
          await _store.checkOpen(force: true);
          if (!mounted) return;
          // Closed: the store's listener takes the person to Home.
          if (_store.open != false) setState(() => _error = helpWords.notSent);
        default:
          setState(() => _error = failureWords(f));
      }
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final q = _q;
    return Scaffold(
      backgroundColor: context.colors.background,
      body: PrivacyCover(
        child: SafeArea(
          child: Column(
            children: [
              BackBar(title: helpWords.hr, backLabel: helpWords.back),
              Expanded(child: _body(q)),
              if (q != null)
                Padding(
                  padding: const EdgeInsets.fromLTRB(18, 0, 18, 12),
                  child: _Bounded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      spacing: 8,
                      children: [
                        for (final l in readersLines(q.readers))
                          Text(l, style: AppText.small(context)),
                        if (_error != null)
                          Semantics(
                            liveRegion: true,
                            child: Text(
                              _error!,
                              key: const Key('error'),
                              style: AppText.small(context)
                                  .copyWith(color: context.colors.warn),
                            ),
                          ),
                        MessageBox(
                          label: helpWords.message,
                          sendLabel: helpWords.sendToHr,
                          controller: _draft.controller,
                          onSend: _sending ? null : _send,
                        ),
                      ],
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _body(Question? q) {
    if (q == null) {
      if (_failed) {
        return Center(
          child: Padding(
            padding: const EdgeInsets.all(18),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              spacing: 10,
              children: [
                Text(helpWords.wrong, style: AppText.body(context)),
                BigButton(
                  label: helpWords.tryAgain,
                  style: BigButtonStyle.quiet,
                  onPressed: _refresh,
                ),
              ],
            ),
          ),
        );
      }
      return const Center(child: AppSpinner());
    }
    final items = <Widget>[];
    for (var i = 0; i < q.messages.length; i++) {
      final m = q.messages[i];
      items.add(
        _Said(
          m,
          announce: !m.mine && !(_first?.contains(m.id) ?? true),
          onFile: () => showComingSoon(context, helpWords.hr),
        ),
      );
      if (i == 0 && q.extra.isNotEmpty) {
        for (final e in q.extra) {
          items.add(
            Padding(
              padding: const EdgeInsets.only(right: 40),
              child: Text(
                '${e.label}: ${e.value}',
                textAlign: TextAlign.end,
                style: AppText.small(context),
              ),
            ),
          );
        }
      }
    }
    // The server's sentence for the wait that is now: under the newest
    // message, as quiet text with no name, so it does not look like a person.
    final wait = q.afterSend;
    if (wait != null) {
      items.add(
        Semantics(
          liveRegion: true,
          child: Align(
            alignment: Alignment.centerLeft,
            child: Padding(
              padding: const EdgeInsets.only(left: 6, right: 40),
              child: Text(
                wait,
                key: const Key('after-send'),
                style: AppText.small(context),
              ),
            ),
          ),
        ),
      );
    }
    return ListView.separated(
      controller: _scroll,
      padding: const EdgeInsets.fromLTRB(18, 8, 18, 12),
      itemCount: items.length,
      separatorBuilder: (_, _) => const SizedBox(height: 10),
      itemBuilder: (_, i) => items[i],
    );
  }
}

class _Said extends StatelessWidget {
  const _Said(this.m, {required this.onFile, required this.announce});

  final Message m;

  /// A new message from HR is read out by a screen reader.
  final bool announce;
  final VoidCallback onFile;

  @override
  Widget build(BuildContext context) {
    final hasWords = m.words.trim().isNotEmpty;
    return Semantics(
      liveRegion: announce,
      child: Column(
        crossAxisAlignment: m.mine
            ? CrossAxisAlignment.end
            : CrossAxisAlignment.start,
        spacing: 6,
        children: [
          // A message with files and no words shows only the rows.
          if (hasWords || m.files.isEmpty) ChatBubble(m.words, mine: m.mine),
          for (final f in m.files)
            Semantics(
              button: true,
              label: f,
              excludeSemantics: true,
              onTap: onFile,
              child: GestureDetector(
                onTap: onFile,
                child: ChatBubble(f, mine: m.mine, icon: AppIcons.paperclip),
              ),
            ),
          if (!m.mine)
            Padding(
              padding: const EdgeInsets.only(left: 6),
              child: Text(
                [m.name ?? helpWords.hr, ?_when(m.at)].join(' · '),
                style: AppText.small(context),
              ),
            ),
        ],
      ),
    );
  }
}

const _months = [
  'Jan',
  'Feb',
  'Mar',
  'Apr',
  'May',
  'Jun',
  'Jul',
  'Aug',
  'Sep',
  'Oct',
  'Nov',
  'Dec',
];

String? _when(String? at) {
  final t = at == null ? null : DateTime.tryParse(at)?.toLocal();
  if (t == null) return null;
  String two(int n) => n.toString().padLeft(2, '0');
  return '${t.day} ${_months[t.month - 1]}, ${two(t.hour)}:${two(t.minute)}';
}

/// The bottom block never takes more than two fifths of the screen: at the
/// largest text it scrolls instead of pushing the rest off.
class _Bounded extends StatelessWidget {
  const _Bounded({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => ConstrainedBox(
    constraints: BoxConstraints(
      maxHeight: MediaQuery.sizeOf(context).height * 0.4,
    ),
    child: SingleChildScrollView(child: child),
  );
}
