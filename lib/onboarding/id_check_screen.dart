import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:phone_parts/phone_parts.dart';

import '../auth/auth_controller.dart';
import '../device/files.dart';
import '../device/privacy_cover.dart';
import 'flow_page.dart';
import 'onboarding_api.dart';
import 'photo_check.dart';
import 'signed_out_closes.dart';
import 'words.dart';

/// The largest file the server takes.
const _maxBytes = 10 * 1024 * 1024;

/// "Can you read it?", then "Checking your photo" until it is with HR. The
/// file is only ever in memory and is dropped when the screen closes.
class IdCheckScreen extends StatefulWidget {
  const IdCheckScreen({
    super.key,
    required this.auth,
    required this.api,
    required this.first,
    required this.takeAnother,
    required this.onSent,
    required this.onPaused,
    this.type = idType,
  });

  /// Which document this is: the server's name for it.
  final String type;

  final AuthController auth;
  final OnboardingApi api;

  /// What the camera screen gave.
  final ChosenFile first;

  /// Opens the camera again. Null when the person closes it.
  final Future<ChosenFile?> Function() takeAnother;
  final VoidCallback onSent;
  final VoidCallback onPaused;

  @override
  State<IdCheckScreen> createState() => _IdCheckScreenState();
}

class _IdCheckScreenState extends State<IdCheckScreen>
    with SignedOutCloses<IdCheckScreen> {
  late ChosenFile _file = widget.first;

  /// The photo being made ready while the person looks at it. Null for a PDF.
  Future<PreparedPhoto>? _preparing;

  /// Past "Yes, send it".
  bool _checking = false;
  PreparedPhoto? _prepared;

  /// The ticks have all shown, or there are none to show.
  bool _ticked = false;
  bool _sending = false;
  bool _sent = false;
  String? _problem;

  /// The server refused: sending again would not help.
  bool _final = false;

  /// Which file the running work belongs to.
  int _turn = 0;

  @override
  AuthController get auth => widget.auth;

  @override
  void initState() {
    super.initState();
    _use(widget.first);
  }

  void _use(ChosenFile file) {
    _turn++;
    _file = file;
    _preparing = file.isPdf
        ? null
        : preparePhoto(file.bytes, page: isPage(widget.type));
    _checking = false;
    _prepared = null;
    _ticked = false;
    _sending = false;
    _sent = false;
    _problem = null;
    _final = false;
  }

  /// Closing the camera instead goes Home, as in the prototype.
  Future<void> _retake() async {
    final file = await widget.takeAnother();
    if (!mounted) return;
    if (file == null) {
      // A session that ended has already taken this screen away.
      if (!(ModalRoute.of(context)?.isActive ?? false)) return;
      Navigator.of(context).pop();
      return;
    }
    _forget();
    setState(() => _use(file));
  }

  /// Drops the opened-up pictures from the app's picture memory.
  void _forget() {
    for (final bytes in [_file.bytes, _prepared?.jpeg]) {
      if (bytes != null) MemoryImage(bytes).evict();
    }
  }

  @override
  void dispose() {
    _forget();
    super.dispose();
  }

  /// "Yes, send it": check, and send what passes.
  Future<void> _check() async {
    if (_checking) return;
    final turn = _turn;
    setState(() => _checking = true);
    if (_file.isPdf) {
      _ticked = true;
      if (_file.bytes.length > _maxBytes) {
        setState(() => _problem = onboardingWords.badFile);
        return;
      }
      await _send(_file.bytes, pdf: true);
      return;
    }
    PreparedPhoto prepared;
    try {
      prepared = await _preparing!;
    } catch (_) {
      prepared = const PreparedPhoto.refused(PhotoProblem.unreadable);
    }
    if (!mounted || turn != _turn) return;
    setState(() {
      _prepared = prepared;
      if (prepared.problem == PhotoProblem.unreadable) {
        _ticked = true;
        _problem = onboardingWords.badFile;
      }
    });
    final jpeg = prepared.jpeg;
    if (jpeg != null) await _send(jpeg);
  }

  Future<void> _send(Uint8List bytes, {bool pdf = false}) async {
    if (_sending) return;
    final turn = _turn;
    // The screen may be gone before the answer comes.
    final sent = widget.onSent;
    final paused = widget.onPaused;
    setState(() {
      _sending = true;
      _problem = null;
    });
    String? problem;
    var refused = false;
    try {
      await widget.api.sendDocument(bytes, documentType: widget.type, pdf: pdf);
      sent();
    } on Paused {
      paused();
      if (mounted) Navigator.of(context).pop();
      return;
    } on Refused catch (e) {
      problem = e.words;
      refused = true;
    } catch (_) {
      problem = onboardingWords.offline;
    }
    if (!mounted || turn != _turn) return;
    setState(() {
      _sending = false;
      _sent = problem == null;
      _problem = problem;
      _final = refused;
    });
  }

  @override
  Widget build(BuildContext context) => PrivacyCover(
    child: PopScope(
      canPop: !_sending,
      child: _checking ? _checkingPage(context) : _previewPage(context),
    ),
  );

  Widget _picture({bool scanning = false}) {
    if (_file.isPdf) {
      return AppList(
        children: [AppListItem(title: _file.name, icon: AppIcons.fileText)],
      );
    }
    final card = PhotoCard(
      key: const Key('id-photo'),
      // The upright copy once it is made; the camera's own until then.
      image: MemoryImage(_prepared?.jpeg ?? _file.bytes),
      label: onboardingWords.yourPhoto,
      scanning: scanning,
      shape: isPage(widget.type) ? letterShape : idCardShape,
    );
    // An upright page is tall: it takes what the words leave, no more.
    return isPage(widget.type) ? FlowPicture(child: card) : card;
  }

  Widget _retakeButton({
    bool quiet = true,
    IconData icon = AppIcons.rotateCcw,
  }) => BigButton(
    key: const Key('retake'),
    label: onboardingWords.retake,
    icon: icon,
    style: quiet ? BigButtonStyle.quiet : BigButtonStyle.primary,
    onPressed: _retake,
  );

  Widget _previewPage(BuildContext context) => FlowPage(
    key: const Key('preview-page'),
    title: documentTitle(widget.type),
    centred: true,
    onBack: () => Navigator.of(context).maybePop(),
    footer: [
      BigButton(
        key: const Key('send-id'),
        label: onboardingWords.send,
        icon: AppIcons.check,
        onPressed: _check,
      ),
      _retakeButton(),
    ],
    children: [
      _picture(),
      if (!_file.isPdf)
        Semantics(
          header: true,
          child: Text(
            onboardingWords.canYouRead,
            textAlign: TextAlign.center,
            style: AppText.heading(context),
          ),
        ),
    ],
  );

  Widget _checkingPage(BuildContext context) {
    final c = context.colors;
    final problem = _prepared?.problem;
    final rows = switch (_prepared) {
      null => null,
      _ when problem == PhotoProblem.unreadable => null,
      _ when problem == PhotoProblem.tooDark => [
        CheckRow(onboardingWords.tooDark, ok: false),
      ],
      // Sharpness is only looked at once there is light enough.
      _ => [
        CheckRow(onboardingWords.lightEnough, ok: true),
        CheckRow(onboardingWords.sharp, ok: problem == null),
      ],
    };
    final failedCheck =
        problem == PhotoProblem.tooDark || problem == PhotoProblem.blurry;
    final done = _ticked && _sent;
    final stopped = _ticked && (_problem != null || failedCheck);
    return FlowPage(
      key: const Key('checking-page'),
      footer: [
        if (done)
          BigButton(
            key: const Key('done'),
            label: onboardingWords.done,
            onPressed: () => Navigator.of(context).pop(),
          ),
        if (stopped) ...[
          if (_problem == onboardingWords.offline && !_final)
            BigButton(
              key: const Key('again'),
              label: onboardingWords.tryAgain,
              onPressed: () => _send(
                _file.isPdf ? _file.bytes : _prepared!.jpeg!,
                pdf: _file.isPdf,
              ),
            ),
          _retakeButton(
            quiet: _problem == onboardingWords.offline,
            icon: failedCheck ? AppIcons.camera : AppIcons.rotateCcw,
          ),
        ],
      ],
      children: [
        if (!_file.isPdf)
          Semantics(
            header: true,
            child: Text(
              onboardingWords.checking,
              style: AppText.heading(context),
            ),
          ),
        _picture(scanning: !done && !stopped),
        if (rows != null)
          CheckList(
            // A new photo starts its own ticks.
            key: ValueKey(_turn),
            rows: rows,
            onDone: () => setState(() => _ticked = true),
          ),
        if (!done && !stopped && _ticked) const Center(child: AppSpinner()),
        if (_ticked && failedCheck)
          Semantics(
            liveRegion: true,
            child: Text(
              onboardingWords.moveToLight,
              style: AppText.small(context),
            ),
          ),
        if (_ticked && _problem != null)
          Semantics(
            liveRegion: true,
            child: Text(
              _problem!,
              style: AppText.body(context).copyWith(color: c.warn),
            ),
          ),
        if (done)
          Semantics(
            liveRegion: true,
            child: Text(
              onboardingWords.sentToHr,
              style: AppText.small(context),
            ),
          ),
      ],
    );
  }
}
