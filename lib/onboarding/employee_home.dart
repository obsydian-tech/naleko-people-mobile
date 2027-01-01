import 'package:material_ui/material_ui.dart';
import 'package:phone_parts/phone_parts.dart';

import '../auth/auth_words.dart';
import '../help/help_scope.dart';
import '../screens/home_screen.dart' show HomeRefresh;
import 'documents_flow.dart';
import 'onboarding_api.dart';
import 'words.dart';

/// The employee's Home: the one thing needed now, then how far the documents
/// are, the four tiles and a waiting bank change. What it draws and does comes
/// from the [DocumentsFlow] of the sign-in.
class EmployeeHome extends StatefulWidget {
  const EmployeeHome({
    super.key,
    required this.flow,
    this.openMe,
    this.openBank,
    this.refresh,
    this.onIdWithHr,
  });

  final DocumentsFlow flow;

  /// The "My info" tile: opens the Me tab.
  final VoidCallback? openMe;

  /// The Bank tile and the Bank change row: open the Bank panel.
  final VoidCallback? openBank;

  /// Where pulling the page down finds this Home's reload.
  final HomeRefresh? refresh;

  /// The first time the ID shows as with HR (the alerts question comes then).
  final bool Function()? onIdWithHr;

  @override
  State<EmployeeHome> createState() => _EmployeeHomeState();
}

class _EmployeeHomeState extends State<EmployeeHome> {
  DocumentsFlow get _flow => widget.flow;
  bool _told = false;

  bool _queued = false;

  void _watch() {
    if (_told || _queued || _flow.loading) return;
    if (_flow.mine?.id != IdState.withHr) return;
    _queued = true;
    // After this frame: nothing is asked in the middle of drawing. While a
    // screen is still on top (the photo check shows "With HR." before "Done")
    // nothing is asked and it is tried again at the next change, so the
    // question comes once the person is back on Home.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _queued = false;
      if (mounted && (widget.onIdWithHr?.call() ?? true)) _told = true;
    });
  }

  @override
  void initState() {
    super.initState();
    _flow.addListener(_watch);
    // A photo left by an app that was closed in the middle goes now.
    _flow.camera.sweep();
    widget.refresh?.run = _flow.load;
    _flow.load();
  }

  @override
  void dispose() {
    _flow.removeListener(_watch);
    if (widget.refresh?.run == _flow.load) widget.refresh?.run = null;
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      ListenableBuilder(listenable: _flow, builder: (context, _) => _body());

  Widget _body() {
    if (_flow.loading) {
      return const Padding(
        padding: EdgeInsets.all(32),
        child: Center(child: AppSpinner()),
      );
    }
    final failed = _flow.failed;
    if (failed is Paused) {
      // Paused before anything was read: the paused line, and the tiles.
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 14,
        children: [const _Message(null), _tiles()],
      );
    }
    if (failed != null) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 14,
        children: [
          _Message(
            failed is Refused ? failed.words : onboardingWords.offline,
            onRetry: failed is Refused ? null : _flow.load,
          ),
          _tiles(),
        ],
      );
    }
    final mine = _flow.mine!;
    final content = _content(mine);
    if (_flow.paused) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 14,
        children: [
          const _Message(null),
          // No card with a button while paused, whatever is owed; "all set"
          // only when nothing is.
          // Not the card for a sent-back ID that is not required: it would
          // carry a button.
          if (mine.owed.isEmpty) _allSet(mine),
          _tiles(),
        ],
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 14,
      children: [
        content,
        if (mine.id == IdState.accepted && mine.owed.isNotEmpty)
          _IdStatus(onboardingWords.accepted, AppIcons.check),
        if (mine.required.of > 0)
          ProgressCard(
            key: const Key('required-ring'),
            done: mine.required.done,
            of: mine.required.of,
            title: requiredWords(mine.required.done, mine.required.of),
            detail: onboardingWords.beforeFirstDay,
            onTap: () => _flow.openPanel(context),
          ),
        _tiles(),
        if (_flow.bankChange)
          AppList(
            children: [
              AppListItem(
                key: const Key('bank-change'),
                icon: AppIcons.landmark,
                title: onboardingWords.bankChange,
                subtitle: onboardingWords.withHr,
                onTap: widget.openBank,
              ),
            ],
          ),
      ],
    );
  }

  /// Everyday jobs, one tap from Home. A tile whose screen is not built yet
  /// says so.
  Widget _tiles() {
    final door = HelpDoor.maybeOf(context);
    final hasDoor = door != null;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: 8,
      children: [
        Expanded(
          child: IconTile(
            key: const Key('tile-documents'),
            icon: AppIcons.fileText,
            label: appWords.documents,
            onTap: () => _flow.openPanel(context),
          ),
        ),
        Expanded(
          child: IconTile(
            key: const Key('tile-bank'),
            icon: AppIcons.landmark,
            label: appWords.bank,
            onTap: widget.openBank,
          ),
        ),
        // No Ask HR tile when the company has not opened Help.
        if (!hasDoor || door.ask != null)
          Expanded(
            child: IconTile(
              icon: AppIcons.send,
              label: appWords.askHr,
              onTap: door?.ask ?? () => showComingSoon(context, appWords.askHr),
            ),
          ),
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

  /// The one thing needed now, from the server's list of what is owed (never
  /// from a fixed list of required types): a sent-back ID first, else the
  /// owed documents. Two or more owed: "Upload your documents".
  Widget _content(MyOnboarding mine) {
    final owed = mine.owed;
    if (mine.id == IdState.sentBack) return _upload(mine, idType);
    if (owed.length >= 2) return _upload(mine, null);
    if (owed.length == 1) return _upload(mine, owed.first.type);
    return _allSet(mine);
  }

  /// Nothing is owed: what HR is doing with what was sent.
  Widget _allSet(MyOnboarding mine) {
    final waiting = mine.documents
        .where((d) => d.required && d.state == DocState.withHr)
        .toList();
    final detail = waiting.isEmpty
        ? null
        : waiting.every((d) => d.type == idType)
        ? onboardingWords.hrChecking
        : onboardingWords.hrCheckingDocuments;
    return NothingToDo(detail: detail);
  }

  /// The card for what is owed. [type] null: several are.
  Widget _upload(MyOnboarding mine, String? type) {
    final doc = type == null ? null : mine.of(type);
    final back = type == idType
        ? mine.id == IdState.sentBack
        : doc?.state == DocState.sentBack;
    final (title, icon) = switch (type) {
      null => (onboardingWords.uploadDocuments, AppIcons.fileText),
      bankType => (
        back ? onboardingWords.uploadNewLetter : onboardingWords.uploadBank,
        AppIcons.landmark,
      ),
      matricType => (
        back
            ? onboardingWords.uploadNewCertificate
            : onboardingWords.uploadMatric,
        AppIcons.fileText,
      ),
      qualificationType => (
        back
            ? onboardingWords.uploadNewCertificate
            : onboardingWords.uploadQualification,
        AppIcons.fileText,
      ),
      _ => (onboardingWords.newId, AppIcons.idCard),
    };
    return NowCard(
      key: const Key('upload-id'),
      title: title,
      detail: type == idType ? mine.reason : doc?.reason,
      chip: dueWords(mine.due, DateTime.now()),
      chipIcon: AppIcons.clock,
      buttonLabel: onboardingWords.takePhoto,
      buttonIcon: AppIcons.camera,
      pulse: true,
      busy: _flow.reading,
      icon: icon,
      onPressed: () => _flow.openOwed(context),
    );
  }
}

/// An ID HR accepted, while something else is still owed. (One with HR has
/// no row: the card for what is owed replaces it.)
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
