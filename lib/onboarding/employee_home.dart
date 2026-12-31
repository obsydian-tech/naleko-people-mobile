import 'package:material_ui/material_ui.dart';

import '../auth/auth_controller.dart';
import '../auth/auth_words.dart';
import '../device/camera.dart';
import '../ui/icons.dart';
import '../ui/parts.dart';
import '../ui/theme.dart';
import 'consent_sheet.dart';
import 'id_photo_sheet.dart';
import 'onboarding_api.dart';
import 'words.dart';

/// The employee's Home: the one thing needed now.
class EmployeeHome extends StatefulWidget {
  const EmployeeHome({
    super.key,
    required this.auth,
    required this.api,
    required this.camera,
    this.paused = false,
  });

  final AuthController auth;
  final OnboardingApi api;
  final Camera camera;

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
    if (before == null || !mine.consented) return mine;
    if (mine.idFiles > before) {
      _sent.remove(_person);
      return mine;
    }
    return mine.withId(IdState.withHr);
  }

  Future<void> _openNotice(Notice notice) async {
    await showAppSheet<void>(
      context,
      builder: (_) => ConsentSheet(
        auth: widget.auth,
        api: widget.api,
        notice: notice,
        onPaused: _nowPaused,
      ),
    );
    if (mounted) await _load();
  }

  Future<void> _openPhoto() async {
    final before = _mine!.idFiles;
    final sent = _sent;
    final person = _person;
    await showAppSheet<void>(
      context,
      builder: (_) => IdPhotoSheet(
        auth: widget.auth,
        api: widget.api,
        camera: widget.camera,
        onPaused: _nowPaused,
        // Also when the panel was closed while the photo was still going.
        onSent: () {
          sent[person] = before;
          if (mounted) _load();
        },
      ),
    );
    if (mounted) await _load();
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
    if (!mine.consented) {
      return NowCard(
        title: mine.notice.title,
        buttonLabel: onboardingWords.readNotice,
        icon: AppIcons.shieldCheck,
        onPressed: () => _openNotice(mine.notice),
      );
    }
    return switch (mine.id!) {
      IdState.notUploaded => _upload(onboardingWords.uploadId),
      IdState.sentBack => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Align(
            alignment: Alignment.centerLeft,
            child: StatusChip(
              onboardingWords.needsNewCopy,
              icon: AppIcons.alert,
            ),
          ),
          const SizedBox(height: 10),
          _upload(onboardingWords.uploadNewId),
        ],
      ),
      IdState.withHr => _IdStatus(onboardingWords.withHr, AppIcons.info),
      IdState.accepted => _IdStatus(onboardingWords.accepted, AppIcons.check),
      IdState.notNeeded => const NothingToDo(),
    };
  }

  Widget _upload(String button) => NowCard(
    key: const Key('upload-id'),
    title: onboardingWords.idLine,
    buttonLabel: button,
    icon: AppIcons.idCard,
    onPressed: _openPhoto,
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
  const NothingToDo({super.key});

  @override
  Widget build(BuildContext context) => NowCard(
    title: appWords.allSet,
    buttonLabel: appWords.askHr,
    buttonIcon: AppIcons.send,
    onPressed: () => showComingSoon(context, appWords.askHr),
  );
}
