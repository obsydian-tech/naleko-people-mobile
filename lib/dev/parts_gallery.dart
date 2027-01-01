import 'package:material_ui/material_ui.dart';
import 'package:phone_parts/phone_parts.dart';

/// Every part, for developers: `flutter run -t lib/dev/gallery.dart`. The app
/// no longer opens it (the phone test block went with NH-529). All names and
/// words here are made up.
class PartsGallery extends StatelessWidget {
  const PartsGallery({super.key});

  static const _pages = {
    'parts': 'Cards, rows and buttons',
    'inputs': 'Fields and choices',
    'hr': 'HR rows and progress',
    'chat': 'Messages',
    'batsi': 'Batsi',
    'hello': 'Opening',
    'camera': 'Camera',
    'check': 'Photo check',
    'sending': 'Sending',
    'sent': 'Sent',
  };

  @override
  Widget build(BuildContext context) => _Screen(
    title: 'Parts',
    children: [
      AppList(
        children: [
          for (final MapEntry(:key, :value) in _pages.entries)
            AppListItem(
              title: value,
              onTap: () => openScreen<void>(context, (_) => PartsPage(key)),
            ),
        ],
      ),
    ],
  );
}

class _Screen extends StatelessWidget {
  const _Screen({required this.title, required this.children, this.foot});

  final String title;
  final List<Widget> children;
  final Widget? foot;

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: context.colors.background,
    body: SafeArea(
      child: Column(
        children: [
          BackBar(title: title, backLabel: 'Back'),
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(18, 6, 18, 18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: 14,
                children: children,
              ),
            ),
          ),
          if (foot != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 8, 14, 14),
              child: foot,
            ),
        ],
      ),
    ),
  );
}

class PartsPage extends StatefulWidget {
  const PartsPage(this.page, {super.key});

  final String page;

  @override
  State<PartsPage> createState() => _PartsPageState();
}

class _PartsPageState extends State<PartsPage> {
  final _email = TextEditingController();
  final _search = TextEditingController();
  final _bank = TextEditingController(text: 'Harbour Bank');
  final _long = TextEditingController();
  final _message = TextEditingController();
  bool _ticked = true;
  int _look = 0;
  bool? _private;
  String? _reason = 'Too dark';
  int? _score = 4;
  bool _leaving = false;
  bool _gone = false;
  bool _busy = false;
  bool _secret = false;
  final _said = <String>[];

  @override
  void dispose() {
    for (final c in [_email, _search, _bank, _long, _message]) {
      c.dispose();
    }
    super.dispose();
  }

  void _back() => Navigator.of(context).maybePop();

  @override
  Widget build(BuildContext context) => switch (widget.page) {
    'inputs' => _inputs(),
    'hr' => _hr(),
    'chat' => _chat(),
    'batsi' => _batsi(),
    'hello' => Scaffold(
      body: GestureDetector(
        onTap: _back,
        child: SplashScreen(onPlayed: () {}),
      ),
    ),
    'camera' => Scaffold(
      body: CameraLayout(
        title: 'ID card',
        hint: 'Fit all four corners',
        chooseLabel: 'Choose a file',
        shutterLabel: 'Take photo',
        closeLabel: 'Close',
        onClose: _back,
        onChoose: () {},
        onShoot: () {},
      ),
    ),
    'check' => const _Screen(
      title: 'ID card',
      children: [
        CheckList(
          rows: [
            CheckRow('Light enough', ok: true),
            CheckRow('Blurred', ok: false),
          ],
        ),
      ],
    ),
    'sending' => Scaffold(
      body: GestureDetector(
        onTap: _back,
        child: const SendingView(label: 'Sending'),
      ),
    ),
    'sent' => Scaffold(
      body: SentView(
        title: 'Sent',
        line: 'HR will check it.',
        buttonLabel: 'Done',
        onDone: _back,
      ),
    ),
    _ => _parts(),
  };

  Widget _parts() => _Screen(
    title: 'Cards, rows and buttons',
    children: [
      NowCard(
        title: 'New ID photo needed',
        detail: 'The last one was too dark.',
        icon: AppIcons.idCard,
        chip: 'Due in 22 days',
        chipIcon: AppIcons.clock,
        buttonLabel: 'Take photo',
        buttonIcon: AppIcons.camera,
        pulse: true,
        onPressed: () {},
      ),
      ProgressCard(
        done: 1,
        of: 2,
        title: '1 of 2 required',
        detail: 'Before your first day',
        onTap: () {},
      ),
      Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (final (icon, name) in const [
            (AppIcons.fileText, 'Documents'),
            (AppIcons.landmark, 'Bank'),
            (AppIcons.send, 'Ask HR'),
            (AppIcons.phone, 'My info'),
          ])
            Expanded(
              child: IconTile(icon: icon, label: name, onTap: () {}),
            ),
        ],
      ),
      AppList(
        children: [
          AppListItem(
            title: 'Bank',
            subtitle: '•••• 4417',
            icon: AppIcons.landmark,
            onTap: () {},
          ),
          const AppListItem(
            title: 'Bank letter',
            icon: AppIcons.fileText,
            trailing: StatusChip('With HR'),
          ),
        ],
      ),
      AppList(
        children: [
          SecretRow(
            label: 'Account',
            hidden: '•••• 4417',
            readOut: 'hidden, last four digits 4 4 1 7',
            showWord: 'Show',
            hideWord: 'Hide',
            shown: _secret ? '1000 000 4417' : null,
            lines: _secret ? const ['Made-up Bank', 'Cheque'] : const [],
            onTap: () => setState(() => _secret = !_secret),
          ),
        ],
      ),
      BigButton(
        label: 'Show a notice',
        onPressed: () => showAppToast(context, 'Reply sent'),
      ),
      BigButton(
        label: 'Open a panel',
        style: BigButtonStyle.quiet,
        onPressed: () => showComingSoon(context, 'Panel'),
      ),
      const BigButton(label: 'Off', onPressed: null),
      QuietLink(label: 'Forgot password?', onTap: () {}),
      const Center(child: BrandMark()),
    ],
  );

  Widget _inputs() => _Screen(
    title: 'Fields and choices',
    children: [
      SearchBox(label: 'Search', controller: _search),
      ChoicePills(
        choices: const ['Too dark', 'Cut off', 'Wrong document'],
        chosen: _reason,
        onChosen: (v) => setState(() => _reason = v),
      ),
      AppField(label: 'Email', controller: _email),
      LabelledField(label: 'Bank', controller: _bank),
      LongAnswer(label: 'Type your question', controller: _long),
      AppCheckbox(
        label: 'I have read and agree to the declaration above',
        value: _ticked,
        onChanged: (v) => setState(() => _ticked = v),
      ),
      AppSegments(
        choices: const {0: 'Auto', 1: 'Light', 2: 'Dark'},
        chosen: _look,
        onChanged: (v) => setState(() => _look = v),
      ),
      ScoreButtons(
        score: _score,
        readOut: (n) => '$n out of 5',
        onScore: (n) => setState(() => _score = n),
      ),
      AppChoices<bool>(
        label: 'Is this private, or about someone in HR?',
        chosen: _private,
        onChanged: (v) => setState(() => _private = v),
        choices: const [
          AppChoice(value: false, title: 'No, send it to HR'),
          AppChoice(
            value: true,
            title: 'Yes',
            subtitle: 'We show you who to speak to instead',
          ),
        ],
      ),
      BigButton(label: 'Send to HR', icon: AppIcons.send, onPressed: () {}),
    ],
  );

  Widget _hr() => _Screen(
    title: 'HR rows and progress',
    children: [
      const ProgressDashes(step: 1, of: 3, label: 'Step 1 of 3'),
      if (!_gone)
        ActionRow(
          key: const Key('letter'),
          icon: AppIcons.inbox,
          title: 'Sipho Dlamini',
          detail: 'A letter for my bank. Due today.\nHR desk',
          buttonLabel: 'Reply',
          leaving: _leaving,
          onPressed: () => setState(() => _leaving = true),
          onGone: () {
            setState(() => _gone = true);
            showAppToast(context, 'Reply sent');
          },
        ),
      ActionRow(
        key: const Key('offer'),
        icon: AppIcons.briefcase,
        title: 'Lerato Nkosi',
        detail: 'Offer open for six days.\nRecruitment',
        buttonLabel: 'Record answer',
        onPressed: () => setState(() => _leaving = _gone = false),
      ),
      ButtonPair(
        second: BigButton(
          label: 'Cancel',
          style: BigButtonStyle.quiet,
          onPressed: () {},
        ),
        main: BigButton(label: 'Accept document', onPressed: () {}),
      ),
    ],
  );

  Widget _chat() => _Screen(
    title: 'HR',
    foot: MessageBox(
      label: 'Message',
      sendLabel: 'Send',
      controller: _message,
      onSend: (text) => setState(() {
        _said.add(text);
        _message.clear();
      }),
    ),
    children: [
      const ChatBubble(
        'I need a letter for my bank that says I work here.',
        mine: true,
      ),
      const ChatBubble('I have attached it.'),
      for (final text in _said) ChatBubble(text, mine: true),
      const TypingBubble(label: 'HR is writing'),
    ],
  );

  Widget _batsi() => _Screen(
    title: 'Batsi',
    foot: AskBox(
      label: 'Ask Batsi',
      controller: _message,
      addLabel: 'Add a document',
      sendLabel: 'Send',
      stopLabel: 'Stop',
      busy: _busy,
      onAdd: () {},
      onSend: (_) => setState(() => _busy = true),
      onStop: () => setState(() => _busy = false),
    ),
    children: [
      Align(
        alignment: Alignment.centerLeft,
        child: RoundButton(
          icon: AppIcons.history,
          label: 'Chats',
          onTap: _openChats,
        ),
      ),
      const ChatBubble('Is Zodwa ready to start on Monday?', mine: true),
      const ThinkingLine('Checking her documents'),
      const AnswerText(
        'Two of three checks are complete for Zodwa.',
        typing: true,
      ),
      SuggestionCard(
        chip: 'Suggested by Batsi',
        title: 'Ask Zodwa for her UIF reference number?',
        detail:
            '“Hi Zodwa, please add your UIF reference number in your portal '
            'so we can finish your onboarding.”',
        approveLabel: 'Approve',
        declineLabel: 'Decline',
        onApprove: () {},
        onDecline: () {},
      ),
    ],
  );

  void _openChats() => showChatDrawer(
    context,
    closeLabel: 'Close',
    builder: (context) {
      void close() => Navigator.of(context).pop();
      return ChatDrawer(
        newLabel: 'New chat',
        onNew: close,
        search: SearchBox(label: 'Search chats', controller: _search),
        groups: [
          ChatGroup('Yesterday', [
            ChatEntry(
              'Who hasn’t sent their documents?',
              onOpen: close,
              open: true,
            ),
          ]),
          ChatGroup('Previous 7 days', [
            ChatEntry('Which candidates are at risk?', onOpen: close),
          ]),
        ],
        foot: const AppListItem(
          leading: Avatar('NB'),
          title: 'Nandi Buthelezi',
          subtitle: 'Kestrel Freight',
        ),
      );
    },
  );
}
