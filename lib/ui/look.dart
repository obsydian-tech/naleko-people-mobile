import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:material_ui/material_ui.dart';

/// Auto, Light or Dark, chosen in the account panel and kept on this phone.
class LookController extends ValueNotifier<ThemeMode> {
  LookController([this._storage]) : super(ThemeMode.system) {
    _load();
  }

  /// Null in tests: the choice lasts until the app closes.
  final FlutterSecureStorage? _storage;
  static const _key = 'naleko.look';
  bool _chosen = false;

  Future<void> _load() async {
    try {
      final kept = await _storage?.read(key: _key);
      if (_chosen || kept == null) return;
      value = ThemeMode.values.asNameMap()[kept] ?? ThemeMode.system;
    } catch (_) {
      // Not readable: follow the phone.
    }
  }

  Future<void> choose(ThemeMode mode) async {
    _chosen = true;
    value = mode;
    try {
      await _storage?.write(key: _key, value: mode.name);
    } catch (_) {
      // Not kept; it still holds until the app closes.
    }
  }
}
