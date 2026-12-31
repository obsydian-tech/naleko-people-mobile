import 'package:material_ui/material_ui.dart';
import 'package:phone_parts/phone_parts.dart';

import '../auth/auth_controller.dart';
import '../onboarding/onboarding_api.dart';
import '../onboarding/words.dart';
import 'hr_documents_api.dart';
import 'hr_words.dart';
import 'id_check_panel.dart';

/// Draws HR Home around what [HrHome] works out: the big heading and the blocks.
typedef HrPageBuilder =
    Widget Function(String? title, List<Widget> children);

/// HR's Home: what needs HR now. In this card that is documents waiting for a
/// decision (NH-526); other kinds of work join the same list in their own cards.
class HrHome extends StatefulWidget {
  const HrHome({
    super.key,
    required this.auth,
    required this.api,
    required this.page,
  });

  final AuthController auth;

  /// Null when the build has no second server address.
  final HrDocumentsApi? api;
  final HrPageBuilder page;

  @override
  State<HrHome> createState() => _HrHomeState();
}

class _HrHomeState extends State<HrHome> with WidgetsBindingObserver {
  List<WaitingDocument>? _docs;
  bool _failed = false;
  bool _loading = true;
  bool _opening = false;
  int _asked = 0;

  /// Cards sliding away after a decision.
  final _leaving = <String>{};

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _load();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  /// Back in the app (for example from an alert): what waits may have changed.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && !_opening) _load();
  }

  Future<void> _load() async {
    final api = widget.api;
    if (api == null) {
      setState(() => _loading = false);
      return;
    }
    final ask = ++_asked;
    setState(() {
      _loading = _docs == null;
      _failed = false;
    });
    List<WaitingDocument>? docs;
    try {
      docs = await api.waiting();
    } catch (_) {
      docs = null;
    }
    if (!mounted || ask != _asked) return;
    setState(() {
      _loading = false;
      _failed = docs == null;
      _docs = docs ?? _docs;
    });
  }

  /// Check: face or fingerprint first, then the file and what Batsi compared.
  Future<void> _check(WaitingDocument doc) async {
    final api = widget.api;
    if (api == null || _opening) return;
    _opening = true;
    final busy = ValueNotifier(false);
    try {
      // Always asked, even when the app lock is off.
      if (!await widget.auth.lock.confirm()) {
        if (mounted) showAppToast(context, hrWords.stayClosed);
        return;
      }
      if (!mounted) return;
      final OpenedFile file;
      final List<Comparison> comparisons;
      try {
        final got = await Future.wait<Object>([
          api.open(doc),
          api.comparisons(doc),
        ]);
        file = got[0] as OpenedFile;
        comparisons = got[1] as List<Comparison>;
      } on Paused {
        if (mounted) showAppToast(context, onboardingWords.paused);
        return;
      } on Refused catch (e) {
        if (mounted) showAppToast(context, e.words);
        await _load();
        return;
      } catch (_) {
        if (mounted) showAppToast(context, onboardingWords.offline);
        return;
      }
      // Signed out while the file was coming: nothing opens, nothing is kept.
      if (!mounted || widget.auth.status != AuthStatus.signedIn) {
        file.forget();
        return;
      }
      final decision = await showAppSheet<HrDecision>(
        context,
        locked: busy,
        builder: (_) => IdCheckPanel(
          auth: widget.auth,
          api: api,
          document: doc,
          file: file,
          comparisons: comparisons,
          busy: busy,
        ),
      );
      if (!mounted) return;
      if (decision == null) {
        // It may have been decided somewhere else meanwhile.
        await _load();
        return;
      }
      // The big card goes at once and the next steps up; a row slides away.
      if (_docs?.first.id == doc.id) {
        _gone(doc.id);
      } else {
        setState(() => _leaving.add(doc.id));
      }
      showAppToast(
        context,
        decision == HrDecision.accepted ? hrWords.accepted : hrWords.askedForNew,
      );
    } finally {
      busy.dispose();
      _opening = false;
    }
  }

  void _gone(String id) {
    if (!mounted) return;
    setState(() {
      _leaving.remove(id);
      _docs = [...?_docs?.where((d) => d.id != id)];
    });
  }

  String _what(WaitingDocument d) => d.type == 'NATIONAL_ID'
      ? hrWords.idToCheck
      : '${d.typeName} ${hrWords.toCheck}';

  @override
  Widget build(BuildContext context) {
    if (widget.api == null) {
      return widget.page(null, [
        AppCard(
          child: Text(hrWords.noAddress, style: AppText.body(context)),
        ),
      ]);
    }
    final docs = _docs;
    if (docs == null) {
      return widget.page(null, [
        if (_failed) ...[
          Text(onboardingWords.offline, style: AppText.body(context)),
          BigButton(
            key: const Key('hr-try-again'),
            label: onboardingWords.tryAgain,
            onPressed: _load,
          ),
        ] else if (_loading)
          const Center(child: AppSpinner()),
      ]);
    }
    final waiting = docs.where((d) => !_leaving.contains(d.id)).length;
    final title = waiting == 0
        ? hrWords.nothingNeedsYou
        : '$waiting ${waiting == 1 ? hrWords.thingNeedsYou : hrWords.thingsNeedYou}';
    final first = docs.isEmpty ? null : docs.first;
    return widget.page(title, [
      if (first == null)
        const Center(child: BigTick())
      else
        NowCard(
          key: ValueKey(first.id),
          title: first.employeeName,
          detail: _what(first),
          chip: hrWords.onboarding,
          icon: AppIcons.idCard,
          buttonLabel: hrWords.check,
          onPressed: _leaving.contains(first.id) ? null : () => _check(first),
        ),
      for (final d in docs.skip(1))
        ActionRow(
          key: ValueKey(d.id),
          icon: AppIcons.idCard,
          title: d.employeeName,
          detail: '${_what(d)}\n${hrWords.onboarding}',
          buttonLabel: hrWords.check,
          leaving: _leaving.contains(d.id),
          onGone: () => _gone(d.id),
          onPressed: () => _check(d),
        ),
    ]);
  }
}
