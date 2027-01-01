import 'package:material_ui/material_ui.dart';
import 'package:phone_parts/phone_parts.dart';

import '../device/links.dart';
import '../device/privacy_cover.dart';
import 'answer_sheet.dart';
import 'chat_screen.dart';
import 'compose_screen.dart';
import 'help_api.dart';
import 'help_store.dart';
import 'help_words.dart';
import 'private_sheet.dart';
import 'search_runner.dart';

/// The Help tab, as the prototype draws it: "How can we help?", a search box,
/// the company's suggested answers, your questions, "Something private", and
/// "Ask HR a question" pinned at the bottom.
class HelpTab extends StatefulWidget {
  const HelpTab({
    super.key,
    required this.store,
    required this.links,
    required this.page,
    this.searchDelay = const Duration(seconds: 2),
  });

  final HelpStore store;
  final LinkOpener links;

  /// Puts blocks into the app's page frame, under the tab's title.
  final Widget Function(List<Widget> children) page;
  final Duration searchDelay;

  @override
  State<HelpTab> createState() => _HelpTabState();
}

class _HelpTabState extends State<HelpTab> with WidgetsBindingObserver {
  final _box = TextEditingController();
  late final SearchRunner _search = SearchRunner(
    widget.store.api,
    delay: widget.searchDelay,
  );

  HelpStore get _store => widget.store;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _search.addListener(_changed);
    _store.addListener(_changed);
    _store.loadHome();
    if (_store.open == null) _store.checkOpen();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _store.loadHome();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _store.removeListener(_changed);
    _search.dispose();
    _box.dispose();
    super.dispose();
  }

  void _changed() {
    if (mounted) setState(() {});
  }

  Future<void> _ask({String? afterItem}) async {
    await openCompose(
      context,
      store: _store,
      links: widget.links,
      afterItem: afterItem,
    );
    // Back from the chat or the compose screen: the list may have changed.
    if (mounted) _store.loadHome();
  }

  void _answer(String id) => showAnswer(
    context,
    store: _store,
    links: widget.links,
    id: id,
    onAsk: (item) => _ask(afterItem: item),
  );

  Future<void> _openChat(String id) async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) =>
            ChatScreen(store: _store, links: widget.links, questionId: id),
      ),
    );
    if (mounted) _store.loadHome();
  }

  void _private() {
    // Any look-up waiting to go is stopped and a kept draft is wiped.
    _search.stop();
    _store.wipeDraft();
    showPrivate(context, store: _store, links: widget.links);
  }

  String _status(QuestionLine q) => switch (q.status) {
    'sorted' => statusWords.sorted,
    'closed' => statusWords.closed,
    'replied' => statusWords.replied,
    'waiting' => statusWords.waiting,
    _ => statusWords.withHr,
  };

  Widget _trouble(VoidCallback retry) => AppCard(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 10,
      children: [
        Text(helpWords.wrong, style: AppText.body(context)),
        BigButton(
          label: helpWords.tryAgain,
          style: BigButtonStyle.quiet,
          onPressed: retry,
        ),
      ],
    ),
  );

  List<Widget> _results() {
    switch (_search.phase) {
      case SearchPhase.loading:
        return const [Center(child: AppSpinner())];
      case SearchPhase.failed:
        return [_trouble(_search.retry)];
      case SearchPhase.done:
        if (_search.results.isEmpty) {
          return [Text(helpWords.noAnswers, style: AppText.body(context))];
        }
        return [
          AppList(
            children: [
              for (final r in _search.results)
                AppListItem(
                  title: r.title,
                  icon: AppIcons.fileText,
                  onTap: () => _answer(r.id),
                ),
            ],
          ),
        ];
      case SearchPhase.idle:
      case SearchPhase.waiting:
        return const [];
    }
  }

  List<Widget> _home() {
    final often = _store.often;
    final list = _store.questions;
    return [
      if (often.isNotEmpty)
        ChoicePills(
          choices: [for (final o in often) o.title],
          onChosen: (_) {},
          // By place: two answers can have the same title.
          onChosenAt: (i) => _answer(often[i].id),
        ),
      if (_store.homeFailed || _store.listFailed) _trouble(_store.loadHome),
      AppList(
        children: [
          for (final q in list ?? const <QuestionLine>[])
            AppListItem(
              title: q.title,
              subtitle: _status(q),
              icon: AppIcons.messageCircle,
              onTap: () => _openChat(q.id),
            ),
          AppListItem(
            title: helpWords.somethingPrivate,
            subtitle: helpWords.talkSafely,
            icon: AppIcons.lock,
            onTap: _private,
          ),
        ],
      ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final typing = _box.text.trim().isNotEmpty;
    final bottom = MediaQuery.paddingOf(context).bottom;
    final content = widget.page([
      SearchBox(
        label: helpWords.search,
        controller: _box,
        onChanged: (t) {
          _search.typed(t);
          setState(() {});
        },
        onSubmitted: _search.submit,
      ),
      ...(typing ? _results() : _home()),
      // Room under the list for the button that stands over it.
      const SizedBox(height: 70),
    ]);
    // Question titles and statuses are not left in the phone's list of open
    // apps.
    return PrivacyCover(
      child: Stack(
        children: [
          Positioned.fill(
            child: RefreshIndicator(onRefresh: _store.loadHome, child: content),
          ),
          Positioned(
            left: 18,
            right: 18,
            // Over the iPhone's floating bar; just above Android's normal one.
            bottom: bottom + (context.isCupertinoLook ? 92 : 16),
            child: BigButton(
              label: helpWords.askQuestion,
              icon: AppIcons.send,
              onPressed: () => _ask(),
            ),
          ),
        ],
      ),
    );
  }
}
