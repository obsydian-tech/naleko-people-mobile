import 'package:flutter/scheduler.dart';
import 'package:material_ui/material_ui.dart';
import 'package:phone_parts/phone_parts.dart';

import '../device/links.dart';
import '../device/privacy_cover.dart';
import 'answer_sheet.dart';
import 'chat_screen.dart';
import 'help_errors.dart';
import 'help_store.dart';
import 'help_words.dart';
import 'private_sheet.dart';
import 'readers_line.dart';
import 'search_runner.dart';
import 'words_count.dart';

/// Opens "Ask HR". [afterSend] runs once the question is in, before the chat
/// opens: the Home door uses it to put Help under the chat.
Future<void> openCompose(
  BuildContext context, {
  required HelpStore store,
  required LinkOpener links,
  String? afterItem,
  VoidCallback? afterSend,
}) {
  // A plain question carries no answer from an earlier visit.
  store.afterItem = afterItem;
  return openScreen<void>(
    context,
    (_) => ComposeScreen(store: store, links: links, afterSend: afterSend),
  );
}

class ComposeScreen extends StatefulWidget {
  const ComposeScreen({
    super.key,
    required this.store,
    required this.links,
    this.afterSend,
  });

  final HelpStore store;
  final LinkOpener links;
  final VoidCallback? afterSend;

  @override
  State<ComposeScreen> createState() => _ComposeScreenState();
}

class _ComposeScreenState extends State<ComposeScreen> {
  late final SearchRunner _hint = SearchRunner(widget.store.api);
  bool _busy = false;
  bool _lineShown = false;
  String? _error;

  HelpStore get _store => widget.store;

  @override
  void initState() {
    super.initState();
    _store.compose.addListener(_typed);
    _store.addListener(_changed);
    _hint.addListener(_changed);
    // Read again each time: who reads it may have changed since.
    _readForm(opening: true);
    // Words kept from before give their hint again.
    if (_store.compose.text.trim().isNotEmpty) {
      _hint.typed(_store.compose.text);
    }
  }

  @override
  void dispose() {
    _store.compose.removeListener(_typed);
    _store.removeListener(_changed);
    _hint.dispose();
    super.dispose();
  }

  String _lastTyped = '';
  void _typed() {
    final now = _store.compose.text;
    if (now == _lastTyped) return;
    _lastTyped = now;
    _hint.typed(now);
    if (_error != null) setState(() => _error = null);
  }

  void _changed() {
    if (!mounted) return;
    // Help turned out closed while this is open: the person lands on Home.
    if (_store.open == false) {
      Navigator.of(context).popUntil((r) => r.isFirst);
      return;
    }
    setState(() {});
  }

  Future<bool> _readForm({bool opening = false}) async {
    try {
      final f = await _store.api.askForm();
      if (!mounted || _store.isClosed) return false;
      setState(() => _store.form = f);
      return true;
    } catch (e) {
      if (!mounted) return false;
      final f = classify(e);
      // Nothing was sent: on opening it is only that the read went wrong.
      if (opening && (f == Failure.notSent || f == Failure.used)) {
        setState(() => _error = helpWords.wrong);
      } else {
        _fail(f);
      }
      return false;
    }
  }

  void _fail(Failure f) {
    if (f == Failure.closed || f == Failure.gone) {
      _store.checkOpen(force: true).then((_) {
        if (!mounted) return;
        if (_store.open == false) {
          Navigator.of(context).pop();
        } else {
          setState(() => _error = helpWords.notSent);
        }
      });
      return;
    }
    setState(() => _error = failureWords(f));
  }

  Future<void> _send() async {
    if (_busy) return;
    final raw = _store.compose.text;
    final trimmed = raw.trim();
    if (trimmed.isEmpty) {
      setState(() => _error = helpWords.required);
      return;
    }
    if (characters(trimmed) > 4000) {
      setState(() => _error = helpWords.tooLong);
      return;
    }
    // One tap is one question: busy from this moment.
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      if (_store.form == null || !_lineShown) {
        // Nobody sends before the line about who reads it was on screen.
        if (_store.form == null) await _readForm();
        return;
      }
      final form = _store.form!;
      final q = await _store.api.ask(
        requestId: _store.requestIdFor(trimmed),
        words: trimmed,
        seen: form.seen,
        afterItem: _store.afterItem,
      );
      if (_store.isClosed) return;
      // Done with even if the person has gone back while it was sending.
      _store.sentOk(trimmed);
      _store.loadHome();
      if (!mounted) return;
      _hint.stop();
      widget.afterSend?.call();
      Navigator.of(context).pushReplacement(
        MaterialPageRoute<void>(
          builder: (_) => ChatScreen(
            store: _store,
            links: widget.links,
            questionId: q.id,
            first: q,
          ),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      final f = classify(e);
      if (f == Failure.changed) {
        // Nothing was saved. Show the new line, keep the words and the id.
        await _readForm();
        if (mounted) setState(() => _error = helpWords.changed);
      } else if (f == Failure.used) {
        _store.forgetId();
        _fail(f);
      } else {
        _fail(f);
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _private() {
    // While a question is going out, Private and the hint do nothing.
    if (_busy) return;
    _hint.stop();
    _store.wipeDraft();
    showPrivate(context, store: _store, links: widget.links);
  }

  @override
  Widget build(BuildContext context) {
    final form = _store.form;
    final lines = form == null ? const <String>[] : readersLines(form.readers);
    if (form != null && !_lineShown) {
      SchedulerBinding.instance.addPostFrameCallback((_) {
        if (mounted) _lineShown = true;
      });
    }
    final hint =
        _hint.phase == SearchPhase.done &&
            _hint.results.isNotEmpty &&
            characters(_store.compose.text.trim()) >= 3
        ? _hint.results.first
        : null;
    return Scaffold(
      backgroundColor: context.colors.background,
      body: PrivacyCover(
        child: SafeArea(
          child: Column(
            children: [
              BackBar(title: helpWords.askHr, backLabel: helpWords.back),
              Expanded(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(18, 8, 18, 12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    spacing: 12,
                    children: [
                      LongAnswer(
                        label: helpWords.typeQuestion,
                        controller: _store.compose,
                      ),
                      if (hint != null)
                        AppList(
                          children: [
                            AppListItem(
                              key: const Key('hint'),
                              title: hint.title,
                              subtitle: helpWords.answerReady,
                              icon: AppIcons.lifeBuoy,
                              onTap: _busy
                                  ? null
                                  : () => showAnswer(
                                      context,
                                      store: _store,
                                      links: widget.links,
                                      id: hint.id,
                                    ),
                            ),
                          ],
                        ),
                    ],
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(18, 0, 18, 12),
                child: _Bounded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    spacing: 8,
                    children: [
                      for (final l in lines)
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
                      ButtonPair(
                        mainWider: true,
                        second: BigButton(
                          label: helpWords.private,
                          icon: AppIcons.lock,
                          style: BigButtonStyle.quiet,
                          onPressed: _private,
                        ),
                        main: BigButton(
                          label: helpWords.sendToHr,
                          icon: AppIcons.send,
                          busy: _busy,
                          onPressed: _send,
                        ),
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
