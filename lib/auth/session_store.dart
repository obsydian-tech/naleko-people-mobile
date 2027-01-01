import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import 'install_mark.dart';

/// What is kept between app starts: only the person's sign-in name and the
/// long-lived refresh token. The short-lived tokens stay in memory.
class SavedSession {
  const SavedSession({
    required this.username,
    required this.refreshToken,
    this.faces,
  });

  final String username;
  final String refreshToken;

  /// The phone's face set when the person signed in with their password
  /// (NH-559). Null on a phone that cannot tell, and on sessions kept before
  /// this existed.
  final String? faces;
}

/// The company's colour as last read from the server, with the company it
/// belongs to (NH-552). Six capital letters or digits, no `#`.
class KeptColour {
  const KeptColour({required this.hex, required this.tenantId});

  final String hex;
  final String tenantId;
}

abstract class SessionStore {
  Future<SavedSession?> read();
  Future<void> write(SavedSession session);

  /// Removes the session and the kept colour with it.
  Future<void> clear();

  Future<KeptColour?> readColour();
  Future<void> writeColour(KeptColour colour);
  Future<void> clearColour();
}

/// The phone's secure store (Keychain on iPhone, Keystore on Android). Never
/// plain preferences (docs/CHOICES.md).
class SecureSessionStore implements SessionStore {
  SecureSessionStore({FlutterSecureStorage? storage, InstallMark? mark})
    : _mark = mark ?? _markForThisPhone(),
      _storage =
          storage ??
          const FlutterSecureStorage(
            aOptions: AndroidOptions(),
            iOptions: IOSOptions(
              accessibility: KeychainAccessibility.first_unlock_this_device,
            ),
          );

  final FlutterSecureStorage _storage;

  /// Only an iPhone needs it: its Keychain outlives the app. Android removes
  /// everything with the app, and the web build is for development.
  final InstallMark? _mark;

  static InstallMark? _markForThisPhone() =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.iOS
      ? const FileInstallMark()
      : null;

  static const _userKey = 'naleko.session.username';
  static const _tokenKey = 'naleko.session.refresh';
  static const _facesKey = 'naleko.session.faces';
  static const _colourKey = 'naleko.company.colour';
  static const _colourTenantKey = 'naleko.company.tenant';

  @override
  Future<SavedSession?> read() async {
    final mark = _mark;
    if (mark != null && !await mark.isSet()) {
      // A new install: a session left by an app that was deleted is not opened.
      await clear();
      await mark.set();
      return null;
    }
    final user = await _storage.read(key: _userKey);
    final token = await _storage.read(key: _tokenKey);
    if (user == null || token == null) return null;
    final faces = await _storage.read(key: _facesKey);
    return SavedSession(username: user, refreshToken: token, faces: faces);
  }

  @override
  Future<void> write(SavedSession session) async {
    // The baseline goes first and comes back last, so a new token never sits
    // beside an older baseline (NH-559).
    await _storage.delete(key: _facesKey);
    await _storage.write(key: _userKey, value: session.username);
    await _storage.write(key: _tokenKey, value: session.refreshToken);
    final faces = session.faces;
    if (faces != null) await _storage.write(key: _facesKey, value: faces);
  }

  @override
  Future<void> clear() async {
    await _storage.delete(key: _userKey);
    await _storage.delete(key: _tokenKey);
    await _storage.delete(key: _facesKey);
    await clearColour();
  }

  @override
  Future<KeptColour?> readColour() async {
    final hex = await _storage.read(key: _colourKey);
    final tenant = await _storage.read(key: _colourTenantKey);
    if (hex == null || tenant == null) return null;
    return KeptColour(hex: hex, tenantId: tenant);
  }

  @override
  Future<void> writeColour(KeptColour colour) async {
    await _storage.write(key: _colourKey, value: colour.hex);
    await _storage.write(key: _colourTenantKey, value: colour.tenantId);
  }

  @override
  Future<void> clearColour() async {
    await _storage.delete(key: _colourKey);
    await _storage.delete(key: _colourTenantKey);
  }
}

/// For tests.
class MemorySessionStore implements SessionStore {
  SavedSession? saved;
  KeptColour? colour;

  @override
  Future<SavedSession?> read() async => saved;

  @override
  Future<void> write(SavedSession session) async => saved = session;

  @override
  Future<void> clear() async {
    saved = null;
    colour = null;
  }

  @override
  Future<KeptColour?> readColour() async => colour;

  @override
  Future<void> writeColour(KeptColour c) async => colour = c;

  @override
  Future<void> clearColour() async => colour = null;
}
