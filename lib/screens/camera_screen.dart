import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:phone_parts/phone_parts.dart';

import '../device/camera.dart';
import '../device/files.dart';
import '../device/privacy_cover.dart';
import '../device/viewfinder.dart';

/// Opens the camera inside the app, as the agreed prototype draws it. Answers
/// with the photo or file the person gave, or null when they close it.
Future<ChosenFile?> openCamera(
  BuildContext context, {
  required String title,
  required Viewfinder viewfinder,
  required Camera photos,
  required FileChooser files,
  String? reason,
  bool page = false,
}) {
  return Navigator.of(context, rootNavigator: true).push<ChosenFile>(
    MaterialPageRoute(
      fullscreenDialog: true,
      builder: (_) => CameraScreen(
        title: title,
        viewfinder: viewfinder,
        photos: photos,
        files: files,
        reason: reason,
        page: page,
      ),
    ),
  );
}

enum _State { starting, live, refused, failed }

enum _Source { photos, files }

class CameraScreen extends StatefulWidget {
  const CameraScreen({
    super.key,
    required this.title,
    required this.viewfinder,
    required this.photos,
    required this.files,
    this.reason,
    this.page = false,
    this.progress,
    this.onSkip,
    this.skipLabel = 'Skip',
    this.onPicked,
    this.onClose,
  });

  final String title;

  /// A run of documents (NH-541): the line of bars under the title, "Skip"
  /// under the shutter, what to do with the photo (in place of giving it back
  /// to the screen that opened this one), and what closing does.
  final Widget? progress;
  final VoidCallback? onSkip;
  final String skipLabel;
  final ValueChanged<ChosenFile>? onPicked;
  final VoidCallback? onClose;

  /// An upright page (a letter or a certificate), not a card: the frame is
  /// upright and the camera takes its photo at the highest setting.
  final bool page;

  /// HR's reason for asking for a new photo, when this is one.
  final String? reason;
  final Viewfinder viewfinder;

  /// The phone's photo library.
  final Camera photos;

  /// The phone's Files.
  final FileChooser files;

  @override
  State<CameraScreen> createState() => _CameraScreenState();
}

class _CameraScreenState extends State<CameraScreen>
    with WidgetsBindingObserver {
  _State _state = _State.starting;
  String? _problem;

  /// A photo is being taken, or one of the phone's pickers is open.
  bool _busy = false;

  /// The camera was let go because the app left the screen.
  bool _away = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _start();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    unawaited(widget.viewfinder.stop());
    super.dispose();
  }

  /// Only a real leave lets the camera go: the phone's own questions make the
  /// app "inactive" for a moment and must not.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.hidden) {
      if (_away) return;
      _away = true;
      unawaited(widget.viewfinder.stop());
      if (mounted) setState(() => _state = _State.starting);
    } else if (state == AppLifecycleState.resumed && _away) {
      _away = false;
      _start();
    }
  }

  Future<void> _start() async {
    setState(() {
      _state = _State.starting;
      _problem = null;
    });
    _State next;
    try {
      await widget.viewfinder.start(highest: widget.page);
      next = _State.live;
    } on CameraRefused {
      next = _State.refused;
    } catch (_) {
      next = _State.failed;
    }
    if (!mounted || _away) return;
    setState(() => _state = next);
  }

  Future<void> _shoot() async {
    if (_busy || _state != _State.live) return;
    setState(() {
      _busy = true;
      _problem = null;
    });
    try {
      final bytes = await widget.viewfinder.shoot();
      unawaited(HapticFeedback.mediumImpact());
      if (mounted) _give(ChosenFile(name: 'photo.jpg', bytes: bytes));
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _problem = _failedWords;
      });
    }
  }

  void _give(ChosenFile file) {
    final picked = widget.onPicked;
    if (picked != null) {
      picked(file);
    } else {
      Navigator.of(context).pop(file);
    }
  }

  Future<void> _choose() async {
    if (_busy) return;
    final source = await showAppSheet<_Source>(
      context,
      builder: (ctx) => AppList(
        children: [
          AppListItem(
            key: const Key('from-photos'),
            title: 'Photo library',
            icon: AppIcons.camera,
            onTap: () => Navigator.of(ctx).pop(_Source.photos),
          ),
          AppListItem(
            key: const Key('from-files'),
            title: 'Files',
            icon: AppIcons.fileText,
            onTap: () => Navigator.of(ctx).pop(_Source.files),
          ),
        ],
      ),
    );
    if (source == null || !mounted || _busy) return;
    setState(() {
      _busy = true;
      _problem = null;
    });
    ChosenFile? chosen;
    String? problem;
    try {
      if (source == _Source.files) {
        chosen = await widget.files.chooseFile();
      } else {
        final bytes = await widget.photos.choosePhoto();
        if (bytes != null) {
          chosen = ChosenFile(name: 'photo.jpg', bytes: bytes);
        }
      }
    } catch (_) {
      problem = 'The file could not be opened. Try again.';
    }
    if (!mounted) return;
    if (chosen != null) {
      _give(chosen);
      return;
    }
    setState(() {
      _busy = false;
      _problem = problem;
    });
  }

  static const _refusedWords =
      'The camera is off. Turn it on in Settings, Naleko People.';
  static const _failedWords = 'The camera could not be opened. Try again.';

  @override
  Widget build(BuildContext context) {
    final words =
        _problem ??
        switch (_state) {
          _State.refused => _refusedWords,
          _State.failed => _failedWords,
          _ => 'Fit all four corners',
        };
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: PrivacyCover(
        child: Scaffold(
          body: CameraLayout(
            title: widget.title,
            reason: widget.reason,
            shape: widget.page ? letterShape : idCardShape,
            hint: words,
            chooseLabel: 'Choose a file',
            shutterLabel: 'Take photo',
            closeLabel: 'Close',
            onClose: widget.onClose ?? () => Navigator.of(context).pop(),
            progress: widget.progress,
            skipLabel: widget.onSkip == null ? null : widget.skipLabel,
            onSkip: widget.onSkip == null
                ? null
                : () {
                    if (!_busy) widget.onSkip!();
                  },
            onChoose: _busy ? null : _choose,
            onShoot: _state == _State.live && !_busy ? _shoot : null,
            preview: _state == _State.live ? widget.viewfinder.preview() : null,
            action: _state == _State.failed
                ? BigButton(
                    key: const Key('camera-again'),
                    label: 'Try again',
                    style: BigButtonStyle.onDark,
                    onPressed: _start,
                  )
                : null,
          ),
        ),
      ),
    );
  }
}
