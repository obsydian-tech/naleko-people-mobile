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

  /// "Is this private, or about someone in HR?": null until answered, true for
  /// Yes. Lives in this screen only: not in the store, storage, a log or a
  /// request (NH-565).
  bool? _private;

  /// The box's own lines and the question's line, each under its own part.
  String? _boxError;
  String? _askError;

  /// Up by one for each refused tap, so a screen reader reads the line again.
  int _refused = 0;

  /// Up by one when Yes is chosen: a read or an open check that began earlier
  /// is then too old to set a line (L-1).
  int _gen = 0;

  final _boxKey = GlobalKey();
  final _askKey = GlobalKey();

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
    if (_error != null || _boxError != null) {
      setState(() {
        _error = null;
        _boxError = null;
      });
    }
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

  /// While Yes is chosen no error line is stored.
  void _setError(String? e) {
    if (e != null && _private == true) return;
    _error = e;
  }

  Future<bool> _readForm({bool opening = false}) async {
    final gen = _gen;
    try {
      final f = await _store.api.askForm();
      if (!mounted || _store.isClosed) return false;
      setState(() => _store.form = f);
      return true;
    } catch (e) {
      if (!mounted) return false;
      final f = classify(e);
      if (gen != _gen || _private == true) {
        // No line now, but Help closed still takes the person to Home.
        if (f == Failure.closed || f == Failure.gone) {
          _store.checkOpen(force: true);
        }
        return false;
      }
      // Nothing was sent: on opening it is only that the read went wrong.
      if (opening && (f == Failure.notSent || f == Failure.used)) {
        setState(() => _setError(helpWords.wrong));
      } else {
        _fail(f);
      }
      return false;
    }
  }

  void _fail(Failure f) {
    final gen = _gen;
    if (f == Failure.closed || f == Failure.gone) {
      _store.checkOpen(force: true).then((_) {
        if (!mounted || gen != _gen) return;
        // Closed: the store's listener takes the person to Home.
        if (_store.open != false) {
          setState(() => _setError(helpWords.notSent));
        }
      });
      return;
    }
    setState(() => _setError(failureWords(f)));
  }

  void _choose(bool priv) {
    if (_busy) return;
    if (!priv) {
      setState(() {
        _private = false;
        _askError = null;
      });
      return;
    }
    // Yes: as the old "Private" button did, then the words are gone.
    _gen++;
    _hint.stop();
    _store.wipeDraft();
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() {
      _private = true;
      _error = null;
      _boxError = null;
      _askError = null;
    });
  }

  /// A refused Send: the keyboard closes first, then the first wrong part is
  /// scrolled to once the room is back.
  void _refuse(GlobalKey first) {
    FocusManager.instance.primaryFocus?.unfocus();
    var tries = 0;
    void again(Duration _) {
      if (!mounted) return;
      final inset = MediaQuery.viewInsetsOf(context).bottom;
      if (inset > 0 && tries++ < 30) {
        SchedulerBinding.instance.addPostFrameCallback(again);
        SchedulerBinding.instance.scheduleFrame();
        return;
      }
      final ctx = first.currentContext;
      if (ctx != null) {
        Scrollable.ensureVisible(ctx, duration: Duration.zero, alignment: 0);
      }
    }

    SchedulerBinding.instance.addPostFrameCallback(again);
    SchedulerBinding.instance.scheduleFrame();
  }

  Future<void> _send() async {
    if (_busy) return;
    final raw = _store.compose.text;
    final trimmed = raw.trim();
    // The answer comes first: with none, nothing is sent and nothing is read.
    final box = trimmed.isEmpty
        ? helpWords.required
        : characters(trimmed) > 4000
        ? helpWords.tooLong
        : null;
    if (_private != false || box != null) {
      setState(() {
        _refused++;
        _boxError = box;
        _askError = _private == null ? helpWords.required : null;
      });
      _refuse(box != null ? _boxKey : _askKey);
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

  void _openPrivate() {
    if (_busy) return;
    showPrivate(context, store: _store, links: widget.links);
  }

  @override
  Widget build(BuildContext context) {
    final form = _store.form;
    final lines = form == null || _private == true
        ? const <String>[]
        : readersLines(form.readers);
    final yes = _private == true;
    if (form != null && !_lineShown && !yes) {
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
                // What is left under the top bar, keyboard taken off: the
                // lines and the button together never take more than this.
                child: LayoutBuilder(
                  builder: (context, room) => Column(
                    children: [
                      Expanded(
                        child: SingleChildScrollView(
                          padding: const EdgeInsets.fromLTRB(18, 8, 18, 12),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            spacing: 12,
                            children: [
                              if (!yes) ...[
                                KeyedSubtree(
                                  key: _boxKey,
                                  child: LongAnswer(
                                    label: helpWords.typeQuestion,
                                    controller: _store.compose,
                                  ),
                                ),
                                if (_boxError != null)
                                  Semantics(
                                    key: ValueKey('box-error-$_refused'),
                                    liveRegion: true,
                                    child: Text(
                                      _boxError!,
                                      key: const Key('box-error'),
                                      style: AppText.small(context)
                                          .copyWith(color: context.colors.warn),
                                    ),
                                  ),
                              ],
                              if (!yes && hint != null)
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
                              KeyedSubtree(
                                key: _askKey,
                                child: AppChoices<bool>(
                                  label: helpWords.isPrivate,
                                  chosen: _private,
                                  onChanged: _busy ? null : _choose,
                                  choices: [
                                    AppChoice(
                                      value: false,
                                      title: helpWords.noSendIt,
                                    ),
                                    AppChoice(
                                      value: true,
                                      title: helpWords.yes,
                                      subtitle: helpWords.showWho,
                                    ),
                                  ],
                                  error: _askError,
                                  errorTurn: _refused,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      ConstrainedBox(
                        constraints: BoxConstraints(maxHeight: room.maxHeight),
                        child: Padding(
                          padding: const EdgeInsets.fromLTRB(18, 0, 18, 12),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            spacing: 8,
                            children: [
                              if (lines.isNotEmpty || _error != null)
                                _Bounded(
                                  room: room.maxHeight,
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.stretch,
                                    spacing: 8,
                                    children: [
                                      for (final l in lines)
                                        Text(l, style: AppText.small(context)),
                                      if (_error != null)
                                        Semantics(
                                          key: ValueKey('error-$_refused'),
                                          liveRegion: true,
                                          child: Text(
                                            _error!,
                                            key: const Key('error'),
                                            style: AppText.small(context)
                                                .copyWith(
                                                  color: context.colors.warn,
                                                ),
                                          ),
                                        ),
                                    ],
                                  ),
                                ),
                              if (yes)
                                BigButton(
                                  label: helpWords.somethingPrivate,
                                  icon: AppIcons.lock,
                                  onPressed: _openPrivate,
                                )
                              else
                                BigButton(
                                  label: helpWords.sendToHr,
                                  icon: AppIcons.send,
                                  busy: _busy,
                                  onPressed: _send,
                                ),
                            ],
                          ),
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

/// The lines above the button take at most a quarter of the room, or what is
/// left after the button, whichever is less: at the largest text they scroll.
class _Bounded extends StatelessWidget {
  const _Bounded({required this.room, required this.child});

  /// The height the screen has left, with the keyboard taken off.
  final double room;
  final Widget child;

  @override
  Widget build(BuildContext context) => Flexible(
    child: ConstrainedBox(
      constraints: BoxConstraints(maxHeight: room * 0.25),
      child: SingleChildScrollView(child: child),
    ),
  );
}
