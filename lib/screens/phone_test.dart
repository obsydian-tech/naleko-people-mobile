import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:phone_parts/phone_parts.dart';

import '../dev/parts_gallery.dart';
import '../device/camera.dart';
import '../device/files.dart';
import '../device/push.dart';
import '../device/viewfinder.dart';
import 'camera_screen.dart';

/// Proof that alerts (NH-532) and the camera inside the app (NH-550) work on
/// a real phone. Sits on the Me tab until the document and alert cards replace it.
/// Nothing is sent anywhere: the photo and the alert code stay on the phone.
class PhoneTest extends StatefulWidget {
  const PhoneTest({
    super.key,
    required this.push,
    required this.camera,
    this.viewfinder,
    this.files,
  });

  final Push push;
  final Camera camera;

  /// Only tests set these: the live camera and the phone's Files.
  final Viewfinder? viewfinder;
  final FileChooser? files;

  @override
  State<PhoneTest> createState() => _PhoneTestState();
}

class _PhoneTestState extends State<PhoneTest> {
  String? _code;
  String? _alertNote;
  Uint8List? _photo;
  String? _photoNote;
  bool _camera = false;
  bool _asking = false;

  Future<void> _turnOnAlerts() async {
    if (_asking) return;
    setState(() {
      _asking = true;
      _alertNote = null;
    });
    String? code;
    String note;
    try {
      code = await widget.push.register();
      note = 'Alerts are on.';
    } on AlertsRefused {
      note = 'Alerts are off. Turn them on in Settings, Notifications, Naleko People.';
    } catch (_) {
      note = 'Alerts could not be turned on. Try again.';
    }
    if (!mounted) return;
    setState(() {
      _asking = false;
      _code = code;
      _alertNote = note;
    });
  }

  Future<void> _copy() async {
    await Clipboard.setData(ClipboardData(text: _code!));
    if (mounted) setState(() => _alertNote = 'Alert code copied.');
  }

  Future<void> _takePhoto() async {
    if (_camera) return;
    _camera = true;
    final got = await openCamera(
      context,
      title: 'ID card',
      viewfinder: widget.viewfinder ?? PhoneViewfinder(files: widget.camera),
      photos: widget.camera,
      files: widget.files ?? PhoneFiles(),
    );
    _camera = false;
    if (got == null || !mounted) return;
    setState(() {
      _photo = got.isPdf ? null : got.bytes;
      _photoNote = got.isPdf
          ? 'PDF chosen: ${got.name}. It stays on this phone.'
          : 'Photo ready. It stays on this phone.';
    });
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('Phone test', style: AppText.heading(context)),
        const SizedBox(height: 10),
        AppList(
          children: [
            if (widget.push.supported)
              AppListItem(
                key: const Key('alerts-on'),
                title: 'Turn on alerts',
                icon: AppIcons.bell,
                onTap: _turnOnAlerts,
              ),
            if (_code != null)
              AppListItem(
                key: const Key('alert-copy'),
                title: 'Copy alert code',
                icon: AppIcons.copy,
                onTap: _copy,
              ),
            AppListItem(
              key: const Key('take-photo'),
              title: 'Take a photo',
              icon: AppIcons.camera,
              onTap: _takePhoto,
            ),
            AppListItem(
              key: const Key('parts'),
              title: 'See the parts',
              icon: AppIcons.sparkles,
              onTap: () =>
                  openScreen<void>(context, (_) => const PartsGallery()),
            ),
          ],
        ),
        for (final note in [_alertNote, _photoNote])
          if (note != null) ...[
            const SizedBox(height: 10),
            Text(note, style: AppText.small(context)),
          ],
        if (_photo != null) ...[
          const SizedBox(height: 10),
          ClipRRect(
            borderRadius: BorderRadius.circular(16),
            child: Image.memory(
              _photo!,
              key: const Key('photo'),
              height: 260,
              fit: BoxFit.cover,
              semanticLabel: 'The photo you took',
            ),
          ),
        ],
      ],
    );
  }
}
