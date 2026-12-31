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
    String? picked;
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
      picked = photo?.path;
      return await photo?.readAsBytes();
    } on PlatformException catch (e) {
      if (e.code == 'camera_access_denied') throw CameraRefused();
      rethrow;
    } finally {
      await deleteFile(picked);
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

/// Deletes one copy the phone made for the app.
Future<void> deleteFile(String? path) async {
  if (kIsWeb || path == null || path.isEmpty) return;
  try {
    await File(path).delete();
  } catch (_) {
    // Already gone.
  }
}

/// Every kind of picture the picker can write: a chosen file keeps its own
/// type on Android. A PDF from Files may be left too.
final _picture = RegExp(
  r'\.(jpe?g|png|gif|bmp|webp|heic|heif|avif|dng|tiff?|jxl|pdf)$',
  caseSensitive: false,
);

/// Android's picker copies a chosen file into a folder of its own with a
/// random name, whatever the file is called.
final _pickerFolder = RegExp(
  r'[/\\][0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$',
  caseSensitive: false,
);

/// Deletes every picture and PDF file in [folder] and the folders under it, and the
/// picker's own folders with whatever is in them.
Future<void> deletePictures(Directory folder) async {
  if (!await folder.exists()) return;
  final found = await folder.list(recursive: true, followLinks: false).toList();
  for (final entry in found) {
    final picture = entry is File && _picture.hasMatch(entry.path);
    final picked = entry is Directory && _pickerFolder.hasMatch(entry.path);
    if (!picture && !picked) continue;
    try {
      await entry.delete(recursive: picked);
    } on FileSystemException {
      // Already gone.
    }
  }
}
