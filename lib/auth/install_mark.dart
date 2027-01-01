import 'dart:io';

import 'package:path_provider/path_provider.dart';

/// A small empty file that lives and dies with the app on this phone. An
/// iPhone keeps the Keychain when an app is deleted, so without this the last
/// person's session would be waiting in a new install.
abstract class InstallMark {
  Future<bool> isSet();
  Future<void> set();
}

class FileInstallMark implements InstallMark {
  const FileInstallMark();

  Future<File> get _file async {
    final folder = await getApplicationSupportDirectory();
    return File('${folder.path}/installed');
  }

  @override
  Future<bool> isSet() async => (await _file).exists();

  @override
  Future<void> set() async => (await _file).create(recursive: true);
}
