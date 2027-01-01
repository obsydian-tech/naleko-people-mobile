import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:phone_parts/phone_parts.dart';

import '../auth/auth_controller.dart';
import '../device/files.dart';
import '../device/privacy_cover.dart';
import 'document_queue.dart';
import 'documents_flow.dart';
import 'flow_page.dart';
import 'id_check_screen.dart';
import 'onboarding_api.dart';
import 'signed_out_closes.dart';
import 'words.dart';

/// One document a run asks for, and whether the person may skip it.
class RunDocument {
  const RunDocument(this.type, {required this.required});

  final String type;
  final bool required;
}

/// The run of several documents (NH-541, section 4): one screen that holds
/// every step, so Home never shows between two documents. Camera, "Can you
/// read it?" and "Checking your photo" for each document; each one that
/// passes is handed to the flow's queue and goes in the background while the
/// next is photographed. At the end: "Sending" while something is still on
/// its way, then "Sent", or what did not go.
class DocumentRunScreen extends StatefulWidget {
  const DocumentRunScreen({
    super.key,
    required this.flow,
    required this.auth,
    required this.api,
    required this.documents,
  });

  final DocumentsFlow flow;
  final AuthController auth;
  final OnboardingApi api;
  final List<RunDocument> documents;

  @override
  State<DocumentRunScreen> createState() => _DocumentRunScreenState();
}

class _DocumentRunScreenState extends State<DocumentRunScreen>
    with SignedOutCloses<DocumentRunScreen> {
  int _index = 0;

  /// The camera, or the photo's own screens.
  bool _onCamera = true;
  ChosenFile? _file;

  /// A new camera or check for the same document starts afresh.
  int _round = 0;
  bool _ended = false;

  /// What this run confirmed.
  final _mine = <UploadJob>[];

  @override
  AuthController get auth => widget.auth;

  DocumentsFlow get _flow => widget.flow;

  @override
  void initState() {
    super.initState();
    _flow.addListener(_watchPause);
  }

  @override
  void dispose() {
    _flow.removeListener(_watchPause);
    _file = null;
    super.dispose();
  }

  /// The company was paused: stop at once and show Home with the paused line.
  void _watchPause() {
    if (!_flow.paused || !mounted) return;
    final route = ModalRoute.of(context);
    if (route != null && route.isActive) {
      _flow.removeListener(_watchPause);
      Navigator.of(context).removeRoute(route);
    }
  }

  void _home() => Navigator.of(context).pop();

  RunDocument get _doc => widget.documents[_index];

  RunStep get _step => RunStep(step: _index + 1, of: widget.documents.length);

  void _advance() {
    if (_index + 1 >= widget.documents.length) {
      setState(() {
        _ended = true;
        _file = null;
      });
      // The end: what failed once is tried again by itself.
      _flow.queue.finish();
      return;
    }
    setState(() {
      _index++;
      _onCamera = true;
      _file = null;
      _round++;
    });
  }

  void _confirmed(Uint8List bytes, bool pdf) {
    if (!mounted) return;
    _mine.add(_flow.confirm(_doc.type, bytes, pdf: pdf));
    _advance();
  }

  @override
  Widget build(BuildContext context) {
    if (_ended) return PrivacyCover(child: _ending(context));
    final doc = _doc;
    if (_onCamera) {
      return _flow.runCamera(
        doc.type,
        key: ValueKey('camera-$_index-$_round'),
        progress: ProgressDashes(
          key: const Key('run-bars'),
          step: _step.step,
          of: _step.of,
          label: stepWords(_step.step, _step.of),
          onCamera: true,
        ),
        onSkip: doc.required ? null : _advance,
        onPicked: (file) => setState(() {
          _file = file;
          _onCamera = false;
          _round++;
        }),
        onClose: _home,
      );
    }
    return IdCheckScreen(
      key: ValueKey('check-$_index-$_round'),
      auth: widget.auth,
      api: widget.api,
      first: _file!,
      type: doc.type,
      run: _step,
      onConfirmed: _confirmed,
      onRetake: () => setState(() {
        _onCamera = true;
        _file = null;
        _round++;
      }),
    );
  }

  // ------------------------------------------------------------ the end

  Widget _ending(BuildContext context) => ListenableBuilder(
    listenable: _flow.queue,
    builder: (context, _) {
      final still = _mine.any((j) => j.inFlight);
      if (still) return _sending(context);
      final failed = _mine.where((j) => j.state == JobState.failed).toList();
      if (failed.isEmpty) return _sent(context);
      return _notSent(context, failed);
    },
  );

  Widget _sending(BuildContext context) => Scaffold(
    backgroundColor: context.colors.background,
    body: SafeArea(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 10, 18, 8),
            child: Row(
              children: [
                RoundButton(
                  key: const Key('run-close'),
                  icon: AppIcons.close,
                  label: onboardingWords.close,
                  // Home; the documents keep going.
                  onTap: _home,
                ),
              ],
            ),
          ),
          Expanded(child: SendingView(label: onboardingWords.sendingRun)),
        ],
      ),
    ),
  );

  Widget _sent(BuildContext context) => Scaffold(
    key: const Key('run-sent'),
    backgroundColor: context.colors.background,
    body: SafeArea(
      child: SentView(
        title: onboardingWords.sentRun,
        line: onboardingWords.hrWillCheck,
        buttonLabel: onboardingWords.done,
        onDone: _home,
      ),
    ),
  );

  /// What did not go: the names, the words, "Try again" for those that may
  /// be tried again, and "Done".
  Widget _notSent(BuildContext context, List<UploadJob> failed) {
    final c = context.colors;
    final again = failed.any((j) => !j.refused && j.bytes != null);
    return FlowPage(
      key: const Key('run-not-sent'),
      footer: [
        if (again)
          BigButton(
            key: const Key('run-again'),
            label: onboardingWords.tryAgain,
            onPressed: () => _flow.retryJobs(failed),
          ),
        BigButton(
          key: const Key('run-done'),
          label: onboardingWords.done,
          style: again ? BigButtonStyle.quiet : BigButtonStyle.primary,
          onPressed: () {
            _flow.dropJobs(_mine);
            _home();
          },
        ),
      ],
      children: [
        AppList(
          children: [
            for (final j in failed)
              AppListItem(
                title: documentTitle(j.type),
                subtitle: j.refused ? j.words : null,
                icon: AppIcons.fileText,
              ),
          ],
        ),
        if (failed.any((j) => !j.refused))
          Semantics(
            liveRegion: true,
            child: Text(
              onboardingWords.offline,
              style: AppText.body(context).copyWith(color: c.warn),
            ),
          ),
      ],
    );
  }
}
