import 'package:file_selector/file_selector.dart';
import 'package:flutter/foundation.dart';

import 'camera.dart';

/// A PDF or picture the person already has.
class ChosenFile {
  const ChosenFile({required this.name, required this.bytes});

  final String name;
  final Uint8List bytes;

  /// Judged by what is inside, not by the name.
  bool get isPdf =>
      bytes.length >= 4 &&
      bytes[0] == 0x25 &&
      bytes[1] == 0x50 &&
      bytes[2] == 0x44 &&
      bytes[3] == 0x46;
}

abstract class FileChooser {
  /// From the phone's Files. Null when the person backs out.
  Future<ChosenFile?> chooseFile();
}

class PhoneFiles implements FileChooser {
  static const kinds = XTypeGroup(
    label: 'PDF, JPG, PNG',
    extensions: ['pdf', 'jpg', 'jpeg', 'png'],
    mimeTypes: ['application/pdf', 'image/jpeg', 'image/png'],
    uniformTypeIdentifiers: ['com.adobe.pdf', 'public.jpeg', 'public.png'],
  );

  @override
  Future<ChosenFile?> chooseFile() async {
    final file = await openFile(acceptedTypeGroups: const [kinds]);
    if (file == null) return null;
    try {
      return ChosenFile(name: file.name, bytes: await file.readAsBytes());
    } finally {
      // The phone hands the app its own copy; it is not kept.
      await deleteFile(file.path);
    }
  }
}
