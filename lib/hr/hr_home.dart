import 'package:material_ui/material_ui.dart';
import 'package:phone_parts/phone_parts.dart';

import '../alerts/protected_work.dart';
import '../auth/auth_controller.dart';
import '../device/privacy_cover.dart';
import '../onboarding/onboarding_api.dart';
import '../onboarding/words.dart';
import 'hr_documents_api.dart';
import 'hr_words.dart';
import 'id_check_panel.dart';

/// Draws HR Home around what [HrHome] works out: the big heading and the blocks.
typedef HrPageBuilder = Widget Function(String? title, List<Widget> children);

/// What an alert tap uses on HR Home (NH-529): set by the screen while it is up.
class HrHomeHandle {
  /// The tap's own read, then the same path as Check. False: nothing opened.
  Future<void> Function(String documentId)? openById;
  bool Function(String documentId)? isOpen;
  Future<void> Function()? reload;

  /// True while names from the server are held on this screen.
  bool Function()? holdsNames;
}

/// HR's Home: what needs HR now. In this card that is documents waiting for a
/// decision (NH-526); other kinds of work join the same list in their own cards.
class HrHome extends StatefulWidget {
  const HrHome({
    super.key,
    required this.auth,
    required this.api,
    required this.page,
    this.work,
    this.handle,
    this.onFirstList,
  });

  final AuthController auth;

  /// What an alert tap waits for while a decision is on its way.
  final ProtectedWork? work;
  final HrHomeHandle? handle;

  /// Called once, when the first list has come (the alerts question).
  final bool Function()? onFirstList;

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
  int _openSeq = 0;
  int _asked = 0;
  String? _openDocument;
  bool _announced = false;

  /// Cards sliding away after a decision.
  final _leaving = <String>{};

  String? _identity;

  /// The person, the company or a right changed: the names on the list go at
  /// once, though this screen is still fading out (NH-554, A-19).
  void _authChanged() {
    final auth = widget.auth;
    if (auth.status == AuthStatus.signedIn &&
        auth.user?.identity == _identity) {
      return;
    }
    _asked++;
    _docs = null;
    _failed = false;
    _loading = true;
    _leaving.clear();
    if (mounted) setState(() {});
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _identity = widget.auth.user?.identity;
    widget.auth.addListener(_authChanged);
    widget.handle
      ?..openById = _openFromAlert
      ..isOpen = ((id) => _openDocument == id)
      ..reload = _load
      ..holdsNames = (() => _docs != null);
    _load();
  }

  @override
  void dispose() {
    final h = widget.handle;
    if (h?.reload == _load) {
      h!
        ..openById = null
        ..isOpen = null
        ..reload = null
        ..holdsNames = null;
    }
    widget.auth.removeListener(_authChanged);
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  /// An alert for one ID (NH-529): its own read of the waiting list, taken by
  /// the screen too; exactly one waiting ID with that id opens on the same
  /// path as Check. Anything else leaves HR Home as it is, nothing said.
  Future<void> _openFromAlert(String id) async {
    try {
      final api = widget.api;
      if (api == null) return;
      final ask = ++_asked;
      List<WaitingDocument>? docs;
      try {
        docs = await api.waiting();
      } catch (_) {
        docs = null;
      }
      if (!mounted) return;
      if (ask == _asked) {
        // The screen takes the tap's answer; a failed one ends the spinner
        // with the usual message, as the first load would have.
        setState(() {
          _loading = false;
          _failed = docs == null && _docs == null;
          _docs = docs ?? _docs;
        });
      }
      if (docs == null) return;
      final matches = docs
          .where((d) => d.id == id && d.type == 'NATIONAL_ID')
          .toList();
      if (matches.length != 1) return;
      // A check that was just closed may still be winding down.
      for (var i = 0; i < 100 && _opening && mounted; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 20));
      }
      await _check(matches.first, fromAlert: true);
    } finally {
      // The tap's attempt is over, whatever happened: its pass goes.
      widget.auth.clearPass();
    }
  }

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
    // Tried at each list until the question could really be asked (nothing
    // open on top).
    if (docs != null && !_announced) {
      _announced = widget.onFirstList?.call() ?? true;
    }
  }

  /// Check: face or fingerprint first, then the file and what Batsi compared.
  Future<void> _check(WaitingDocument doc, {bool fromAlert = false}) async {
    final api = widget.api;
    if (api == null || _opening) return;
    _opening = true;
    final mine = ++_openSeq;
    final busy = ValueNotifier(false);
    // Held while the check, the reading and a decision are under way; the
    // panel open and idle can be closed by a tap.
    var hold = widget.work?.hold();
    void sync() {
      if (busy.value) {
        hold ??= widget.work?.hold();
      } else if (_openDocument == doc.id) {
        hold?.release();
        hold = null;
      }
    }

    busy.addListener(sync);
    try {
      // Always asked, even when the app lock is off. An alert tap that just
      // passed it for this very ID counts, once.
      if (!await widget.auth.confirmFace(
        documentId: fromAlert ? doc.id : null,
      )) {
        // A changed face set has already sent the person to the password
        // screen (NH-559); no second message there.
        if (mounted && widget.auth.status == AuthStatus.signedIn) {
          showAppToast(context, hrWords.stayClosed, done: false);
        }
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
        if (mounted) showAppToast(context, onboardingWords.paused, done: false);
        return;
      } on Refused catch (e) {
        if (mounted) showAppToast(context, e.words, done: false);
        await _load();
        return;
      } catch (_) {
        if (mounted) {
          showAppToast(context, onboardingWords.offline, done: false);
        }
        return;
      }
      // Signed out while the file was coming: nothing opens, nothing is kept.
      if (!mounted || widget.auth.status != AuthStatus.signedIn) {
        file.forget();
        return;
      }
      _openDocument = doc.id;
      hold?.release();
      hold = null;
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
      if (_openSeq == mine) {
        _openDocument = null;
        // Closed: a newer check (an alert for another ID) may start now, even
        // while the list is read again below.
        _opening = false;
      }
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
        decision == HrDecision.accepted
            ? hrWords.accepted
            : hrWords.askedForNew,
      );
    } finally {
      if (_openSeq == mine) {
        _openDocument = null;
        _opening = false;
      }
      busy.removeListener(sync);
      hold?.release();
      busy.dispose();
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
        AppCard(child: Text(hrWords.noAddress, style: AppText.body(context))),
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
    final rows = <Widget>[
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
    ];
    // Names and IDs waiting to be checked stay out of the phone's app
    // switcher: while the app is not in use they are covered (NH-560).
    // Each row is covered on its own, so the rows stay direct children of the
    // page with their own keys, as before.
    return widget.page(title, [
      if (first == null)
        ...rows
      else
        for (final row in rows) PrivacyCover(fill: false, child: row),
    ]);
  }
}
