import 'package:camera/camera.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'camera.dart';

/// The live picture inside the app's own camera screen (NH-550).
abstract class Viewfinder {
  /// Opens the back camera. Throws [CameraRefused] after a no. [highest] asks
  /// for the camera's highest setting, for a page of small print (NH-541).
  Future<void> start({bool highest = false});

  /// The live picture, cropped to fill its box. Only after [start].
  Widget preview();

  /// Takes one photo. The file the phone writes is deleted once read.
  Future<Uint8List> shoot();

  /// Lets the camera go. Safe to call at any time, more than once.
  Future<void> stop();
}

class PhoneViewfinder implements Viewfinder {
  PhoneViewfinder({Camera? files}) : _files = files ?? PhoneCamera();

  final Camera _files;
  CameraController? _controller;

  /// Counts starts and stops, so a start that was overtaken lets go.
  int _turn = 0;

  @override
  Future<void> start({bool highest = false}) async {
    await stop();
    final turn = _turn;
    CameraController? controller;
    try {
      final cameras = await availableCameras();
      final back = cameras.firstWhere(
        (c) => c.lensDirection == CameraLensDirection.back,
        orElse: () => cameras.first,
      );
      // No sound, so the phone is never asked for the microphone.
      controller = CameraController(
        back,
        highest ? ResolutionPreset.max : ResolutionPreset.veryHigh,
        enableAudio: false,
      );
      await controller.initialize();
      // Glare from a flash makes a card unreadable.
      await _try(() => controller!.setFlashMode(FlashMode.off));
      await _try(
        () => controller!.lockCaptureOrientation(DeviceOrientation.portraitUp),
      );
    } on CameraException catch (e) {
      await _dispose(controller);
      if (e.code.startsWith('CameraAccess')) throw CameraRefused();
      rethrow;
    } catch (_) {
      await _dispose(controller);
      rethrow;
    }
    if (turn != _turn) {
      await _dispose(controller);
      return;
    }
    _controller = controller;
  }

  @override
  Widget preview() {
    final controller = _controller;
    final size = controller?.value.previewSize;
    if (controller == null || size == null) return const SizedBox.shrink();
    // The camera reports its picture lying on its side; the app is upright.
    return ClipRect(
      child: FittedBox(
        fit: BoxFit.cover,
        child: SizedBox(
          width: size.height,
          height: size.width,
          child: CameraPreview(controller),
        ),
      ),
    );
  }

  @override
  Future<Uint8List> shoot() async {
    final file = await _controller!.takePicture();
    try {
      return await file.readAsBytes();
    } finally {
      await deleteFile(file.path);
      await _files.sweep();
    }
  }

  @override
  Future<void> stop() async {
    _turn++;
    final controller = _controller;
    _controller = null;
    await _dispose(controller);
  }

  Future<void> _dispose(CameraController? controller) async {
    if (controller == null) return;
    await _try(controller.dispose);
  }

  Future<void> _try(Future<void> Function() step) async {
    try {
      await step();
    } catch (_) {
      // Not every phone can do every step; the camera still works.
    }
  }
}
