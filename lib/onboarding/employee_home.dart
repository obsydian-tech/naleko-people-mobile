import 'package:material_ui/material_ui.dart';
import 'package:phone_parts/phone_parts.dart';

import '../auth/auth_controller.dart';
import '../auth/auth_words.dart';
import '../device/camera.dart';
import '../device/files.dart';
import '../device/viewfinder.dart';
import '../screens/camera_screen.dart';
import '../screens/home_screen.dart' show HomeRefresh;
import 'consent_screen.dart';
import 'documents_panel.dart';
import 'id_check_screen.dart';
import 'onboarding_api.dart';
import 'words.dart';

/// The employee's Home: the one thing needed now.
class EmployeeHome extends StatefulWidget {
  const EmployeeHome({
    super.key,
    required this.auth,
    required this.api,
    required this.camera,
    this.openMe,
    this.refresh,
    this.viewfinder,
    this.files,
    this.paused = false,
  });

  final AuthController auth;
  final OnboardingApi api;
  final Camera camera;

  /// The "My info" tile: opens the Me tab.
  final VoidCallback? openMe;

  /// Where pulling the page down finds this Home's reload.
  final HomeRefresh? refresh;

  /// Only tests set these: the live camera and the phone's Files.
  final Viewfinder? viewfinder;
  final FileChooser? files;

  /// The token says the company is paused.
  final bool paused;

  @override
  State<EmployeeHome> createState() => _EmployeeHomeState();
}

/// A sent ID the server does not list yet, per signed-in person: the number of
/// ID files it listed before. Kept outside the screen, which is rebuilt when
/// the person changes tabs. As on the web, it shows as With HR at once, so
/// nobody is asked to send it twice.
final _justSent = Expando<Map<String, int>>();

class _EmployeeHomeState extends State<EmployeeHome>
    with WidgetsBindingObserver {
  MyOnboarding? _mine;
  Exception? _failed;
  bool _loading = true;
  int _asked = 0;
  bool _opening = false;
  late bool _paused = widget.paused;
  bool _bankChange = false;

  /// What an open Documents panel draws from; it follows every reload.
  final _panel = ValueNotifier<MyOnboarding?>(null);

  @override
  void initState() {
    super.initState();
    // A photo left by an app that was closed in the middle goes now.
    widget.camera.sweep();
    WidgetsBinding.instance.addObserver(this);
    widget.refresh?.run = _load;
    _load();
  }

  @override
  void dispose() {
    if (widget.refresh?.run == _load) widget.refresh?.run = null;
    WidgetsBinding.instance.removeObserver(this);
    _panel.dispose();
    super.dispose();
  }

  /// Back in the app: HR may have decided since.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && !_opening && _mine != null) {
      _load();
    }
  }

  Future<void> _load() async {
    final ask = ++_asked;
    setState(() {
      _loading = _mine == null;
      _failed = null;
    });
    MyOnboarding? mine;
    Exception? failed;
    try {
      mine = await widget.api.load();
    } on Exception catch (e) {
      failed = e;
    } catch (_) {
      // An answer the app cannot read.
      failed = const NotReached();
    }
    if (!mounted || ask != _asked) return;
    setState(() {
      _loading = false;
      _mine = mine == null ? _mine : _withSent(mine);
      // A refresh with no answer keeps what was on screen.
      _failed = _mine == null ? failed : null;
    });
    _panel.value = _mine;
    if (mine != null) _askBankChange(ask);
  }

  /// The bank change row comes when it comes; Home never waits for it.
  Future<void> _askBankChange(int ask) async {
    final waiting = await widget.api.bankChangeWaiting();
    if (!mounted || ask != _asked || waiting == _bankChange) return;
    setState(() => _bankChange = waiting);
  }

  Map<String, int> get _sent => _justSent[widget.auth] ??= {};

  String get _person => widget.auth.user?.email ?? '';

  /// The server's answer, with a just sent ID shown until the server has it.
  MyOnboarding _withSent(MyOnboarding mine) {
    final before = _sent[_person];
    if (before == null) return mine;
    if (mine.idFiles > before) {
      _sent.remove(_person);
      return mine;
    }
    return mine.withId(IdState.withHr);
  }

  Future<ChosenFile?> _camera() => openCamera(
    context,
    title: onboardingWords.idCard,
    viewfinder: widget.viewfinder ?? PhoneViewfinder(files: widget.camera),
    photos: widget.camera,
    files: widget.files ?? PhoneFiles(),
  );

  Future<T?> _push<T>(Widget screen) => Navigator.of(
    context,
    rootNavigator: true,
  ).push<T>(MaterialPageRoute(builder: (_) => screen));

  /// "Take photo": the privacy notice if it is still to be accepted, the
  /// camera, then the check and the sending.
  Future<void> _takePhoto() async {
    if (_opening) return;
    _opening = true;
    try {
      final mine = _mine!;
      if (!mine.consented) {
        final accepted = await _push<bool>(
          ConsentScreen(
            auth: widget.auth,
            api: widget.api,
            notice: mine.notice,
            onPaused: _nowPaused,
          ),
        );
        if (!mounted) return;
        if (accepted != true) {
          await _load();
          return;
        }
      }
      final first = await _camera();
      if (first == null || !mounted) {
        if (mounted) await _load();
        return;
      }
      final before = mine.idFiles;
      final sent = _sent;
      final person = _person;
      await _push<void>(
        IdCheckScreen(
          auth: widget.auth,
          api: widget.api,
          first: first,
          takeAnother: _camera,
          onPaused: _nowPaused,
          // Also when the screen was closed while the photo was still going.
          onSent: () {
            sent[person] = before;
            if (mounted) _load();
          },
        ),
      );
      if (mounted) await _load();
    } finally {
      _opening = false;
    }
  }

  void _nowPaused() {
    if (mounted) setState(() => _paused = true);
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return const Padding(
        padding: EdgeInsets.all(32),
        child: Center(child: AppSpinner()),
      );
    }
    final failed = _failed;
    if (failed != null) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 14,
        children: [
          _Message(
            failed is Refused ? failed.words : onboardingWords.offline,
            onRetry: failed is Refused ? null : _load,
          ),
          _tiles(),
        ],
      );
    }
    final mine = _mine!;
    final content = _content(mine);
    if (_paused) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 14,
        children: [
          const _Message(null),
          if (mine.id == IdState.withHr || mine.id == IdState.accepted) content,
          _tiles(),
        ],
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 14,
      children: [
        content,
        if (mine.required.of > 0)
          ProgressCard(
            key: const Key('required-ring'),
            done: mine.required.done,
            of: mine.required.of,
            title: requiredWords(mine.required.done, mine.required.of),
            detail: onboardingWords.beforeFirstDay,
            onTap: _documents,
          ),
        _tiles(),
        if (_bankChange)
          AppList(
            children: [
              AppListItem(
                key: const Key('bank-change'),
                icon: AppIcons.landmark,
                title: onboardingWords.bankChange,
                subtitle: onboardingWords.withHr,
                // The Bank panel is not built on the phone yet.
                onTap: () =>
                    showComingSoon(context, onboardingWords.bankChange),
              ),
            ],
          ),
      ],
    );
  }

  /// Everyday jobs, one tap from Home. A tile whose screen is not built yet
  /// says so.
  Widget _tiles() {
    Widget soon(IconData icon, String label) => IconTile(
      icon: icon,
      label: label,
      onTap: () => showComingSoon(context, label),
    );
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: 8,
      children: [
        Expanded(
          child: IconTile(
            key: const Key('tile-documents'),
            icon: AppIcons.fileText,
            label: appWords.documents,
            onTap: _documents,
          ),
        ),
        Expanded(child: soon(AppIcons.landmark, appWords.bank)),
        Expanded(child: soon(AppIcons.send, appWords.askHr)),
        Expanded(
          child: IconTile(
            icon: AppIcons.phone,
            label: appWords.myInfo,
            onTap: widget.openMe,
          ),
        ),
      ],
    );
  }

  /// The Documents panel. The ID can be photographed from here; the other
  /// three have no sending on the phone yet. It follows every reload, so what
  /// HR decided while it was open shows, and an ID already with HR cannot be
  /// sent again. While the company is paused nothing can be sent.
  Future<void> _documents() => showAppSheet<void>(
    context,
    builder: (_) => ValueListenableBuilder<MyOnboarding?>(
      valueListenable: _panel,
      builder: (context, mine, _) => DocumentsPanel(
        documents: mine?.documents,
        canAdd: !_paused,
        onRetry: () {
          Navigator.of(context).pop();
          _load();
        },
        onAdd: (sheet, d) {
          if (d.type != 'NATIONAL_ID') {
            showComingSoon(sheet, DocumentsPanel.nameOf(d.type));
            return;
          }
          Navigator.of(sheet).pop();
          _takePhoto();
        },
      ),
    ),
  );

  Widget _content(MyOnboarding mine) {
    return switch (mine.id) {
      IdState.notUploaded => _upload(mine),
      IdState.sentBack => _upload(mine, reason: mine.reason),
      IdState.withHr =>
        mine.othersOwed
            ? _IdStatus(onboardingWords.withHr, AppIcons.info)
            : NothingToDo(detail: onboardingWords.hrChecking),
      IdState.accepted =>
        mine.othersOwed
            ? _IdStatus(onboardingWords.accepted, AppIcons.check)
            : const NothingToDo(),
      IdState.notNeeded => const NothingToDo(),
    };
  }

  Widget _upload(MyOnboarding mine, {String? reason}) => NowCard(
    key: const Key('upload-id'),
    title: onboardingWords.newId,
    detail: reason,
    chip: dueWords(mine.due, DateTime.now()),
    chipIcon: AppIcons.clock,
    buttonLabel: onboardingWords.takePhoto,
    buttonIcon: AppIcons.camera,
    pulse: true,
    icon: AppIcons.idCard,
    onPressed: _takePhoto,
  );
}

/// Where the ID stands once it has been sent.
class _IdStatus extends StatelessWidget {
  const _IdStatus(this.state, this.icon);

  final String state;
  final IconData icon;

  @override
  Widget build(BuildContext context) => AppList(
    children: [
      AppListItem(title: onboardingWords.idName, subtitle: state, icon: icon),
    ],
  );
}

/// A line that explains why there is nothing to tap, with a way forward when
/// there is one. No text: the paused line.
class _Message extends StatelessWidget {
  const _Message(this.text, {this.onRetry});

  final String? text;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) => AppCard(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(text ?? onboardingWords.paused, style: AppText.body(context)),
        if (onRetry != null) ...[
          const SizedBox(height: 12),
          BigButton(
            label: onboardingWords.tryAgain,
            style: BigButtonStyle.quiet,
            onPressed: onRetry,
          ),
        ],
      ],
    ),
  );
}

/// Home when nothing is due.
class NothingToDo extends StatelessWidget {
  const NothingToDo({super.key, this.detail});

  final String? detail;

  @override
  Widget build(BuildContext context) => NowCard(
    title: appWords.allSet,
    detail: detail,
    buttonLabel: appWords.askHr,
    buttonIcon: AppIcons.send,
    onPressed: () => showComingSoon(context, appWords.askHr),
  );
}
