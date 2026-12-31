import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// What is kept between app starts: only the person's sign-in name and the
/// long-lived refresh token. The short-lived tokens stay in memory.
class SavedSession {
  const SavedSession({required this.username, required this.refreshToken});

  final String username;
  final String refreshToken;
}

abstract class SessionStore {
  Future<SavedSession?> read();
  Future<void> write(SavedSession session);
  Future<void> clear();
}

/// The phone's secure store (Keychain on iPhone, Keystore on Android). Never
/// plain preferences (docs/CHOICES.md).
class SecureSessionStore implements SessionStore {
  SecureSessionStore([FlutterSecureStorage? storage])
    : _storage =
          storage ??
          const FlutterSecureStorage(
            aOptions: AndroidOptions(),
            iOptions: IOSOptions(
              accessibility: KeychainAccessibility.first_unlock_this_device,
            ),
          );

  final FlutterSecureStorage _storage;
  static const _userKey = 'naleko.session.username';
  static const _tokenKey = 'naleko.session.refresh';

  @override
  Future<SavedSession?> read() async {
    final user = await _storage.read(key: _userKey);
    final token = await _storage.read(key: _tokenKey);
    if (user == null || token == null) return null;
    return SavedSession(username: user, refreshToken: token);
  }

  @override
  Future<void> write(SavedSession session) async {
    await _storage.write(key: _userKey, value: session.username);
    await _storage.write(key: _tokenKey, value: session.refreshToken);
  }

  @override
  Future<void> clear() async {
    await _storage.delete(key: _userKey);
    await _storage.delete(key: _tokenKey);
  }
}

/// For tests.
class MemorySessionStore implements SessionStore {
  SavedSession? saved;

  @override
  Future<SavedSession?> read() async => saved;

  @override
  Future<void> write(SavedSession session) async => saved = session;

  @override
  Future<void> clear() async => saved = null;
}
