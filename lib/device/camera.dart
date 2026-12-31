import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path_provider/path_provider.dart';

/// The person, or the phone's settings, said no to the camera.
class CameraRefused implements Exception {}

abstract class Camera {
  /// The photo's bytes, or null when the person backs out.
  Future<Uint8List?> takePhoto();

  /// A photo the person already has: the way forward without the camera.
  Future<Uint8List?> choosePhoto();

  /// Removes any copy of a photo left in the app's own temporary folders.
  Future<void> sweep();
}

/// A photo is only ever held in memory: the copy the phone writes for the app
/// is deleted as soon as it has been read (NH-524). A new photo is never saved
/// to the phone's gallery.
class PhoneCamera implements Camera {
  @override
  Future<Uint8List?> takePhoto() => _pick(ImageSource.camera);

  @override
  Future<Uint8List?> choosePhoto() => _pick(ImageSource.gallery);

  Future<Uint8List?> _pick(ImageSource source) async {
    try {
      final photo = await ImagePicker().pickImage(
        source: source,
        // Also makes an iPhone's own photo format arrive as a JPEG.
        maxWidth: 3000,
        maxHeight: 3000,
        imageQuality: 92,
        // The place and camera details are not needed.
        requestFullMetadata: false,
      );
      return await photo?.readAsBytes();
    } on PlatformException catch (e) {
      if (e.code == 'camera_access_denied') throw CameraRefused();
      rethrow;
    } finally {
      await sweep();
    }
  }

  @override
  Future<void> sweep() async {
    if (kIsWeb) return;
    try {
      // The photo parts write to the temporary and the cache folder, which
      // differ between iPhone and Android. The app keeps no pictures of its
      // own in either.
      await deletePictures(Directory.systemTemp);
      await deletePictures(await getTemporaryDirectory());
    } catch (_) {
      // Tidying up must never stop the person.
    }
  }
}

final _picture = RegExp(r'\.(jpe?g|png|heic|heif|webp)$', caseSensitive: false);

/// Deletes every picture file in [folder] and the folders under it.
Future<void> deletePictures(Directory folder) async {
  if (!await folder.exists()) return;
  final found = await folder
      .list(recursive: true, followLinks: false)
      .where((f) => f is File && _picture.hasMatch(f.path))
      .toList();
  for (final file in found) {
    try {
      await file.delete();
    } on FileSystemException {
      // Already gone.
    }
  }
}
