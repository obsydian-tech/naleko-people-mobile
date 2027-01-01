import 'package:material_ui/material_ui.dart';
import 'package:phone_parts/phone_parts.dart';

import '../auth/auth_controller.dart';
import '../help/help_scope.dart';
import '../auth/auth_words.dart';
import '../device/camera.dart';
import '../device/files.dart';
import '../device/viewfinder.dart';
import '../screens/camera_screen.dart';
import 'consent_screen.dart';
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
    this.viewfinder,
    this.files,
    this.paused = false,
  });

  final AuthController auth;
  final OnboardingApi api;
  final Camera camera;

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

class _EmployeeHomeState extends State<EmployeeHome> {
  MyOnboarding? _mine;
  Exception? _failed;
  bool _loading = true;
  int _asked = 0;
  bool _opening = false;
  late bool _paused = widget.paused;

  @override
  void initState() {
    super.initState();
    // A photo left by an app that was closed in the middle goes now.
    widget.camera.sweep();
    _load();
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
      _failed = failed;
    });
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
      return _Message(
        failed is Refused ? failed.words : onboardingWords.offline,
        onRetry: failed is Refused ? null : _load,
      );
    }
    final mine = _mine!;
    final content = _content(mine);
    if (!_paused) return content;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const _Message(null),
        if (mine.id == IdState.withHr || mine.id == IdState.accepted) content,
      ],
    );
  }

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
  Widget build(BuildContext context) {
    final door = HelpDoor.maybeOf(context);
    // No door (this screen on its own): the older "coming soon". A door with
    // nothing behind it: Help is closed, so no button.
    final hasDoor = door != null;
    final ask = door?.ask;
    return NowCard(
      title: appWords.allSet,
      detail: detail,
      buttonLabel: hasDoor && ask == null ? null : appWords.askHr,
      buttonIcon: AppIcons.send,
      onPressed: ask ?? () => showComingSoon(context, appWords.askHr),
    );
  }
}
