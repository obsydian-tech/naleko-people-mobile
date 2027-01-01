import 'package:flutter/foundation.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:phone_parts/phone_parts.dart';

import '../device/privacy_cover.dart';
import 'answer_blocks_view.dart';
import 'batsi_controller.dart';
import 'batsi_holder.dart';
import 'batsi_models.dart';
import 'batsi_words.dart';
import 'chat_groups.dart';

/// Opens Batsi full screen, with no bottom tabs (NH-547, 4.2).
Future<void> openBatsi(
  BuildContext context, {
  required BatsiHolder holder,
  required String firstName,
  required String fullName,
  String initials = '',
  ValueListenable<String?>? company,
}) => Navigator.of(context).push<void>(
  MaterialPageRoute<void>(
    builder: (_) => BatsiScreen(
      holder: holder,
      firstName: firstName,
      fullName: fullName,
      initials: initials,
      company: company,
    ),
  ),
);

/// HR's chat with Batsi: ask, think, answer, stop, copy, try again, history.
class BatsiScreen extends StatefulWidget {
  const BatsiScreen({
    super.key,
    required this.holder,
    required this.firstName,
    required this.fullName,
    this.initials = '',
    this.company,
  });

  /// The company's name, for the drawer's foot. Null until it is read.
  final ValueListenable<String?>? company;

  final BatsiHolder holder;
  final String firstName;
  final String fullName;
  final String initials;

  @override
  State<BatsiScreen> createState() => _BatsiScreenState();
}

class _BatsiScreenState extends State<BatsiScreen> {
  final _scroll = ScrollController();
  bool _follow = true;

  BatsiHolder get _holder => widget.holder;
  BatsiController get _chat => _holder.chat;

  @override
  void initState() {
    super.initState();
    _chat.addListener(_follows);
    _holder.refresh();
  }

  @override
  void dispose() {
    _chat.removeListener(_follows);
    _scroll.dispose();
    super.dispose();
  }

  void _follows() {
    if (_follow) _toEnd();
  }

  void _toEnd() => SchedulerBinding.instance.addPostFrameCallback((_) {
    if (mounted && _scroll.hasClients) {
      _scroll.jumpTo(_scroll.position.maxScrollExtent);
    }
  });

  bool _onScroll(ScrollNotification n) {
    if (n is UserScrollNotification || n is ScrollEndNotification) {
      // Scrolled up: the list stops following the words.
      _follow = n.metrics.maxScrollExtent - n.metrics.pixels < 60;
    }
    return false;
  }

  Future<void> _copy(BatsiMessage m) async {
    await Clipboard.setData(ClipboardData(text: m.copyText));
    if (mounted) showAppToast(context, batsiWords.copied);
  }

  void _openDrawer() {
    _chat.loadChats();
    showChatDrawer(
      context,
      closeLabel: batsiWords.closeChats,
      builder: (_) => PrivacyCover(
        child: _Drawer(
          chat: _chat,
          fullName: widget.fullName,
          initials: widget.initials,
          company: widget.company,
          onPick: (head) {
            Navigator.of(context).pop();
            _follow = true;
            _chat.openChat(head);
          },
          onNew: () {
            Navigator.of(context).pop();
            _chat.newChat();
          },
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return PrivacyCover(
      child: Scaffold(
        backgroundColor: c.background,
        body: SafeArea(
          child: Stack(
            children: [
              Positioned.fill(child: _screen(context)),
              // A swipe from the left edge opens the chats.
              Positioned(
                left: 0,
                top: 0,
                bottom: 0,
                width: 18,
                child: GestureDetector(
                  behavior: HitTestBehavior.translucent,
                  onHorizontalDragEnd: (d) {
                    if ((d.primaryVelocity ?? 0) > 300 &&
                        !_chat.off &&
                        _holder.access != BatsiAccess.off) {
                      _openDrawer();
                    }
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _screen(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([_holder, _chat]),
    builder: (context, _) {
      final off = _chat.off || _holder.access == BatsiAccess.off;
      return Column(
        children: [
          _TopBar(
            onBack: () => Navigator.of(context).maybePop(),
            onChats: off ? null : _openDrawer,
            onNew: off ? null : _chat.newChat,
          ),
          Expanded(
            child: off
                ? const _NotOn()
                : NotificationListener<ScrollNotification>(
                    onNotification: _onScroll,
                    child: _body(context),
                  ),
          ),
          _Composer(chat: _chat, disabled: off, firstName: widget.firstName),
        ],
      );
    },
  );

  Widget _body(BuildContext context) {
    final chat = _chat;
    if (chat.opening) {
      return const Center(child: AppSpinner());
    }
    if (chat.messages.isEmpty) {
      return _Empty(
        firstName: widget.firstName,
        cards: chat.cards(canRecruit: _holder.canRecruit),
        onAsk: chat.askCard,
        disabled: chat.busy,
      );
    }
    final messages = chat.messages;
    final lastAnswer = messages.lastIndexWhere(
      (m) => !m.mine && m.note == null,
    );
    return ListView(
      controller: _scroll,
      padding: const EdgeInsets.fromLTRB(18, 8, 18, 18),
      children: [
        for (var i = 0; i < messages.length; i++)
          Padding(
            padding: const EdgeInsets.only(bottom: 16),
            child: _Entry(
              message: messages[i],
              isLastAnswer: i == lastAnswer && i == messages.length - 1,
              chat: chat,
              onCopy: _copy,
              onProgress: _follows,
            ),
          ),
        if (chat.thinking)
          Padding(
            padding: const EdgeInsets.only(bottom: 16),
            child: ThinkingLine(batsiWords.working),
          ),
      ],
    );
  }
}

class _TopBar extends StatelessWidget {
  const _TopBar({
    required this.onBack,
    required this.onChats,
    required this.onNew,
  });

  final VoidCallback onBack;
  final VoidCallback? onChats;
  final VoidCallback? onNew;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(18, 10, 18, 8),
    child: Row(
      spacing: 8,
      children: [
        RoundButton(
          icon: AppIcons.chevronLeft,
          label: batsiWords.back,
          onTap: onBack,
        ),
        RoundButton(
          icon: AppIcons.history,
          label: batsiWords.chats,
          onTap: onChats,
        ),
        Expanded(
          child: Semantics(
            header: true,
            child: Text(
              batsiWords.title,
              textAlign: TextAlign.center,
              style: AppText.body(context)
                  .copyWith(fontSize: 16, fontWeight: FontWeight.w700),
            ),
          ),
        ),
        RoundButton(
          icon: AppIcons.write,
          label: batsiWords.newChat,
          onTap: onNew,
        ),
      ],
    ),
  );
}

class _NotOn extends StatelessWidget {
  const _NotOn();

  @override
  Widget build(BuildContext context) => Center(
    child: Padding(
      padding: const EdgeInsets.all(32),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        spacing: 10,
        children: [
          Icon(AppIcons.lock, size: 30, color: context.colors.subtle),
          Text(
            batsiWords.notOn,
            textAlign: TextAlign.center,
            style: AppText.strong(context),
          ),
          Text(
            batsiWords.notOnNext,
            textAlign: TextAlign.center,
            style: AppText.body(context).copyWith(color: context.colors.subtle),
          ),
        ],
      ),
    ),
  );
}

class _Empty extends StatelessWidget {
  const _Empty({
    required this.firstName,
    required this.cards,
    required this.onAsk,
    required this.disabled,
  });

  final String firstName;
  final List<String> cards;
  final ValueChanged<String> onAsk;
  final bool disabled;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) => SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(18, 8, 18, 16),
      child: ConstrainedBox(
        constraints: BoxConstraints(minHeight: box.maxHeight - 24),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const BrandMark(),
            const SizedBox(height: 14),
            Semantics(
              header: true,
              child: Text(
                batsiGreeting(firstName),
                style: AppText.title(context),
              ),
            ),
            for (final q in cards)
              Padding(
                padding: const EdgeInsets.only(top: 14),
                child: Pressable(
                  onTap: disabled ? null : () => onAsk(q),
                  radius: 18,
                  child: SizedBox(
                    width: double.infinity,
                    child: AppCard(
                      child: Text(q, style: AppText.body(context)),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    ),
  );
}

class _Entry extends StatelessWidget {
  const _Entry({
    required this.message,
    required this.isLastAnswer,
    required this.chat,
    required this.onCopy,
    required this.onProgress,
  });

  final BatsiMessage message;
  final bool isLastAnswer;
  final BatsiController chat;
  final ValueChanged<BatsiMessage> onCopy;
  final VoidCallback onProgress;

  @override
  Widget build(BuildContext context) {
    final m = message;
    if (m.mine) return ChatBubble(m.text, mine: true);
    if (m.note != null) return _NoteLine(m, chat);
    final done = m.typed || m.spoken.isEmpty;
    final extras = m.extras;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 12,
      children: [
        if (m.spoken.isNotEmpty)
          AnswerText(
            m.spoken,
            typing: !m.typed,
            onProgress: onProgress,
            onDone: chat.finishTyping,
          ),
        if (done && extras.isNotEmpty) AnswerExtras(extras),
        if (done)
          Row(
            spacing: 8,
            children: [
              RoundButton(
                icon: AppIcons.copy,
                label: batsiWords.copy,
                size: 40,
                onTap: () => onCopy(m),
              ),
              if (isLastAnswer && chat.canAskAgain)
                RoundButton(
                  icon: AppIcons.rotateCcw,
                  label: batsiWords.tryAgain,
                  size: 40,
                  onTap: chat.tryAgain,
                ),
            ],
          ),
      ],
    );
  }
}

class _NoteLine extends StatelessWidget {
  const _NoteLine(this.message, this.chat);

  final BatsiMessage message;
  final BatsiController chat;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    spacing: 8,
    children: [
      Semantics(
        liveRegion: true,
        child: Text(
          message.text,
          style: AppText.body(context).copyWith(color: context.colors.subtle),
        ),
      ),
      if (message.note == Note.retry && chat.canAskAgain)
        BigButton(
          label: batsiWords.tryAgain,
          small: true,
          style: BigButtonStyle.quiet,
          onPressed: chat.tryAgain,
        ),
      if (message.note == Note.openFailed)
        BigButton(
          label: batsiWords.newChat,
          small: true,
          style: BigButtonStyle.quiet,
          onPressed: chat.newChat,
        ),
    ],
  );
}

class _Composer extends StatelessWidget {
  const _Composer({
    required this.chat,
    required this.disabled,
    required this.firstName,
  });

  final BatsiController chat;
  final bool disabled;
  final String firstName;

  @override
  Widget build(BuildContext context) {
    final who = chat.looking;
    final hint = who == null
        ? batsiWords.placeholder
        : batsiAskAbout(who.name.split(' ').first);
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 6, 14, 10),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 6,
        children: [
          if (who != null && !chat.hasChat)
            Padding(
              padding: const EdgeInsets.only(left: 8),
              child: Text(
                batsiLooking(who.name),
                style: AppText.small(context),
              ),
            ),
          IgnorePointer(
            ignoring: disabled,
            child: Opacity(
              opacity: disabled ? 0.5 : 1,
              child: AskBox(
                label: hint,
                controller: chat.draft,
                addLabel: batsiWords.attach,
                sendLabel: batsiWords.send,
                stopLabel: batsiWords.stop,
                busy: chat.busy,
                onAdd: () =>
                    showAppToast(context, batsiWords.comingSoon, done: false),
                onSend: (t) => chat.send(t),
                onStop: chat.stop,
              ),
            ),
          ),
          Text(
            batsiWords.changesNothing,
            textAlign: TextAlign.center,
            style: AppText.small(context),
          ),
        ],
      ),
    );
  }
}

class _Drawer extends StatefulWidget {
  const _Drawer({
    this.initials = '',
    this.company,
    required this.chat,
    required this.fullName,
    required this.onPick,
    required this.onNew,
  });

  final BatsiController chat;
  final String fullName;
  final String initials;
  final ValueListenable<String?>? company;
  final ValueChanged<ChatHead> onPick;
  final VoidCallback onNew;

  @override
  State<_Drawer> createState() => _DrawerState();
}

class _DrawerState extends State<_Drawer> {
  final _search = TextEditingController();

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<void> _confirm({
    required String title,
    required String body,
    required String button,
    required Future<bool> Function() run,
  }) async {
    var failed = false;
    await showAppSheet<void>(
      context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, set) => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 12,
          children: [
            Semantics(
              header: true,
              child: Text(title, style: AppText.heading(ctx)),
            ),
            Text(body, style: AppText.body(ctx)),
            if (failed)
              Text(
                batsiWords.deleteFailed,
                style: AppText.body(ctx).copyWith(color: ctx.colors.warn),
              ),
            BigButton(
              label: button,
              onPressed: () async {
                final ok = await run();
                if (!ctx.mounted) return;
                if (ok) {
                  Navigator.of(ctx).pop();
                } else {
                  set(() => failed = true);
                }
              },
            ),
            BigButton(
              label: batsiWords.cancel,
              style: BigButtonStyle.quiet,
              onPressed: () => Navigator.of(ctx).pop(),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([widget.chat, _search]),
    builder: (context, _) {
      final chat = widget.chat;
      final words = _search.text.trim().toLowerCase();
      final shown = [
        for (final c in chat.chats)
          if (words.isEmpty || c.title.toLowerCase().contains(words)) c,
      ];
      final groups = groupChats(shown, DateTime.now());
      final failed = chat.listState == ListState.failed && chat.chats.isEmpty;
      final none = chat.listState == ListState.ok && chat.chats.isEmpty;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 12,
        children: [
          BigButton(
            label: batsiWords.newChat,
            icon: AppIcons.write,
            onPressed: widget.onNew,
          ),
          SearchBox(label: batsiWords.searchChats, controller: _search),
          Expanded(
            child: failed
                ? _DrawerMessage(
                    batsiWords.loadFailed,
                    action: batsiWords.tryAgain,
                    onAction: chat.loadChats,
                  )
                : none
                ? _DrawerMessage(batsiWords.noChats)
                : chat.listState == ListState.loading && chat.chats.isEmpty
                ? const Center(child: AppSpinner())
                : ListView(
                    padding: EdgeInsets.zero,
                    children: [
                      if (shown.isEmpty && words.isNotEmpty)
                        _DrawerMessage(batsiWords.noMatch),
                      for (final (heading, heads) in groups) ...[
                        Padding(
                          padding: const EdgeInsets.fromLTRB(10, 12, 10, 4),
                          child: Semantics(
                            header: true,
                            child: Text(heading, style: AppText.small(context)),
                          ),
                        ),
                        for (final head in heads)
                          _ChatRow(
                            head: head,
                            open: head.id == chat.chatId,
                            onTap: () => widget.onPick(head),
                            onHold: chat.busy
                                ? null
                                : () => _confirm(
                                    title: batsiWords.deleteOneTitle,
                                    body: batsiWords.deleteOneBody,
                                    button: batsiWords.deleteOneButton,
                                    run: () => chat.deleteChat(head),
                                  ),
                          ),
                      ],
                      if (!chat.busy && (chat.chats.isNotEmpty || failed))
                        Padding(
                          padding: const EdgeInsets.only(top: 16),
                          child: QuietLink(
                            label: batsiWords.deleteAllButton,
                            onTap: () => _confirm(
                              title: batsiWords.deleteAllTitle,
                              body: batsiWords.deleteAllBody,
                              button: batsiWords.deleteAllButton,
                              run: chat.deleteAll,
                            ),
                          ),
                        ),
                    ],
                  ),
          ),
          if (widget.fullName.isNotEmpty)
            // As the prototype's last row: 16 from the sides, 10 above and
            // below, a 44 picture, the company under the name.
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
              child: Row(
                spacing: 14,
                children: [
                  if (widget.initials.isNotEmpty)
                    ExcludeSemantics(child: Avatar(widget.initials)),
                  Expanded(
                    child: ValueListenableBuilder(
                      valueListenable:
                          widget.company ?? const AlwaysStoppedAnimation(null),
                      builder: (context, company, _) => Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            widget.fullName,
                            style: AppText.body(context)
                                .copyWith(fontWeight: FontWeight.w600),
                          ),
                          if (company != null)
                            Text(company, style: AppText.small(context)),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
        ],
      );
    },
  );
}

class _DrawerMessage extends StatelessWidget {
  const _DrawerMessage(this.text, {this.action, this.onAction});

  final String text;
  final String? action;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.all(16),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      spacing: 10,
      children: [
        Text(
          text,
          textAlign: TextAlign.center,
          style: AppText.body(context).copyWith(color: context.colors.subtle),
        ),
        if (action != null)
          BigButton(
            label: action!,
            small: true,
            style: BigButtonStyle.quiet,
            onPressed: onAction,
          ),
      ],
    ),
  );
}

class _ChatRow extends StatelessWidget {
  const _ChatRow({
    required this.head,
    required this.open,
    required this.onTap,
    required this.onHold,
  });

  final ChatHead head;
  final bool open;
  final VoidCallback onTap;
  final VoidCallback? onHold;

  @override
  Widget build(BuildContext context) => GestureDetector(
    onLongPress: onHold,
    child: Pressable(
      onTap: onTap,
      selected: open,
      haptic: false,
      radius: 12,
      child: Container(
        constraints: const BoxConstraints(minHeight: 46),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        alignment: Alignment.centerLeft,
        decoration: BoxDecoration(
          color: open ? context.colors.fill : null,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Text(
          head.title,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: AppText.body(context).copyWith(fontSize: 16),
        ),
      ),
    ),
  );
}
