import 'dart:convert';

import 'package:characters/characters.dart';

/// Which home a signed-in person lands on.
enum AppRole { employee, hr }

/// Why a token could not be turned into a person for this app.
class TokenException implements Exception {
  const TokenException();
}

/// The person behind an ID token. Read from the token only; the company is
/// never chosen by the app (docs/CHOICES.md).
class SignedInUser {
  const SignedInUser({
    required this.email,
    required this.groups,
    required this.tenantId,
    required this.companyPaused,
    required this.expiresAt,
    this.firstName = '',
    this.lastName = '',
  });

  factory SignedInUser.fromIdToken(String idToken) {
    final parts = idToken.split('.');
    if (parts.length != 3) throw const TokenException();
    try {
      final payload = jsonDecode(
        utf8.decode(base64Url.decode(base64Url.normalize(parts[1]))),
      );
      if (payload is! Map<String, dynamic>) throw const TokenException();
      final groups = payload['cognito:groups'];
      final exp = payload['exp'];
      return SignedInUser(
        email: (payload['email'] ?? payload['cognito:username'] ?? '')
            .toString(),
        firstName: _text(payload['given_name']),
        lastName: _text(payload['family_name']),
        groups: groups is List ? groups.whereType<String>().toList() : [],
        tenantId: payload['tenant_id'] is String
            ? payload['tenant_id'] as String
            : null,
        companyPaused: payload['company_paused'] == 'true',
        expiresAt: exp is int
            ? DateTime.fromMillisecondsSinceEpoch(exp * 1000, isUtc: true)
            : DateTime.fromMillisecondsSinceEpoch(0, isUtc: true),
      );
    } on TokenException {
      rethrow;
    } catch (_) {
      throw const TokenException();
    }
  }

  final String email;

  /// From the sign-in token; empty when the sign-in has no name.
  final String firstName;
  final String lastName;

  static String _text(Object? value) => value is String ? value.trim() : '';

  String get fullName => '$firstName $lastName'.trim();

  /// For the round badge: "ZN", or the first letter of the email.
  String get initials {
    final from = fullName.isEmpty ? [email] : [firstName, lastName];
    return [
      for (final w in from)
        if (w.isNotEmpty) w.characters.first.toUpperCase(),
    ].join();
  }

  final List<String> groups;

  /// Null when the server could not name one company for this person (none,
  /// or more than one). The app then refuses the sign-in.
  final String? tenantId;
  final bool companyPaused;
  final DateTime expiresAt;

  /// The home this person gets, or null when this app has none for them yet
  /// (only HR staff and employees do in milestone 1).
  AppRole? get role {
    if (groups.contains('hr_staff')) return AppRole.hr;
    if (groups.contains('employee')) return AppRole.employee;
    return null;
  }

  bool expiresWithin(Duration margin, DateTime now) =>
      !expiresAt.isAfter(now.add(margin));
}
