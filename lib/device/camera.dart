import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';

/// The person, or the phone's settings, said no to the camera.
class CameraRefused implements Exception {}

abstract class Camera {
  /// The photo's bytes, or null when the person backs out.
  Future<Uint8List?> takePhoto();
}

class PhoneCamera implements Camera {
  @override
  Future<Uint8List?> takePhoto() async {
    try {
      final photo = await ImagePicker().pickImage(
        source: ImageSource.camera,
        maxWidth: 2000,
        imageQuality: 85,
      );
      return await photo?.readAsBytes();
    } on PlatformException catch (e) {
      if (e.code == 'camera_access_denied') throw CameraRefused();
      rethrow;
    }
  }
}
