import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import '../auth/auth_controller.dart';
import '../device/camera.dart';
import '../ui/icons.dart';
import '../ui/parts.dart';
import '../ui/theme.dart';
import 'onboarding_api.dart';
import 'photo_check.dart';
import 'signed_out_closes.dart';
import 'words.dart';

enum _Step { ready, checking, preview, sending, sent }

/// Take the ID photo, see it, send it. The photo is only ever in memory and is
/// dropped when it is sent or the panel closes.
class IdPhotoSheet extends StatefulWidget {
  const IdPhotoSheet({
    super.key,
    required this.auth,
    required this.api,
    required this.camera,
    required this.onSent,
    required this.onPaused,
  });

  final AuthController auth;
  final OnboardingApi api;
  final Camera camera;
  final VoidCallback onSent;
  final VoidCallback onPaused;

  @override
  State<IdPhotoSheet> createState() => _IdPhotoSheetState();
}

class _IdPhotoSheetState extends State<IdPhotoSheet>
    with SignedOutCloses<IdPhotoSheet> {
  _Step _step = _Step.ready;
  Uint8List? _photo;
  String? _problem;

  /// The server refused: sending again would not help.
  bool _final = false;

  @override
  AuthController get auth => widget.auth;

  Future<void> _get(Future<Uint8List?> Function() source) async {
    if (_step == _Step.checking || _step == _Step.sending) return;
    final before = _step;
    setState(() {
      _step = _Step.checking;
      _problem = null;
    });
    Uint8List? photo;
    String? problem;
    try {
      final raw = await source();
      // Backed out of the camera: everything stays as it was.
      if (raw == null) {
        if (mounted) setState(() => _step = before);
        return;
      }
      final prepared = await preparePhoto(raw);
      photo = prepared.jpeg;
      problem = switch (prepared.problem) {
        PhotoProblem.tooDark => onboardingWords.tooDark,
        PhotoProblem.blurry => onboardingWords.blurry,
        PhotoProblem.unreadable => onboardingWords.badFile,
        null => null,
      };
    } on CameraRefused {
      problem = onboardingWords.cameraOff;
    } catch (_) {
      problem = onboardingWords.cameraFailed;
    }
    if (!mounted) return;
    setState(() {
      _photo = photo;
      _problem = problem;
      _step = photo == null ? _Step.ready : _Step.preview;
    });
  }

  Future<void> _send() async {
    final photo = _photo;
    if (photo == null || _step != _Step.preview) return;
    // The panel may be closed before the answer comes.
    final sent = widget.onSent;
    final paused = widget.onPaused;
    setState(() {
      _step = _Step.sending;
      _problem = null;
    });
    String? problem;
    var refused = false;
    try {
      await widget.api.sendIdPhoto(photo);
      sent();
      if (!mounted) return;
      setState(() {
        _photo = null;
        _step = _Step.sent;
      });
      return;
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
    if (!mounted) return;
    setState(() {
      _step = _Step.preview;
      _problem = problem;
      _final = refused;
    });
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final busy = _step == _Step.checking || _step == _Step.sending;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          header: true,
          child: Text(onboardingWords.idName, style: AppText.heading(context)),
        ),
        const SizedBox(height: 8),
        if (_step != _Step.sent) ...[
          Text(onboardingWords.idAbout, style: AppText.body(context)),
          Text(onboardingWords.idHint, style: AppText.small(context)),
          const SizedBox(height: 14),
        ],
        if (_photo != null) ...[
          ClipRRect(
            borderRadius: BorderRadius.circular(16),
            child: Image.memory(
              _photo!,
              key: const Key('id-photo'),
              height: 280,
              fit: BoxFit.contain,
              semanticLabel: onboardingWords.yourPhoto,
            ),
          ),
          const SizedBox(height: 14),
        ],
        if (_problem != null) ...[
          Semantics(
            liveRegion: true,
            child: Text(
              _problem!,
              style: AppText.body(context).copyWith(color: c.warn),
            ),
          ),
          const SizedBox(height: 14),
        ],
        if (busy) ...[
          const Center(child: AppSpinner()),
          if (_step == _Step.sending) ...[
            const SizedBox(height: 8),
            Text(
              onboardingWords.uploading,
              textAlign: TextAlign.center,
              style: AppText.small(context),
            ),
          ],
        ],
        if (_step == _Step.ready) ...[
          BigButton(
            key: const Key('take-id'),
            label: onboardingWords.takePhoto,
            icon: AppIcons.camera,
            onPressed: () => _get(widget.camera.takePhoto),
          ),
          const SizedBox(height: 10),
          BigButton(
            key: const Key('choose-id'),
            label: onboardingWords.choosePhoto,
            style: BigButtonStyle.quiet,
            onPressed: () => _get(widget.camera.choosePhoto),
          ),
        ],
        if (_step == _Step.preview) ...[
          if (!_final) ...[
            BigButton(
              key: const Key('send-id'),
              label: _problem == onboardingWords.offline
                  ? onboardingWords.tryAgain
                  : onboardingWords.send,
              onPressed: _send,
            ),
            const SizedBox(height: 10),
          ],
          BigButton(
            key: const Key('retake'),
            label: onboardingWords.retake,
            style: BigButtonStyle.quiet,
            onPressed: () => setState(() {
              _photo = null;
              _problem = null;
              _final = false;
              _step = _Step.ready;
            }),
          ),
        ],
        if (_step == _Step.sent) ...[
          StatusChip(onboardingWords.withHr, icon: AppIcons.check),
          const SizedBox(height: 18),
          BigButton(
            key: const Key('close'),
            label: onboardingWords.close,
            style: BigButtonStyle.quiet,
            onPressed: () => Navigator.of(context).pop(),
          ),
        ],
      ],
    );
  }
}
