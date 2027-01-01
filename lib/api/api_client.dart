import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import '../config/app_config.dart';

/// Gives the signed-in person's token, or null when nobody is signed in.
typedef TokenProvider = Future<String?> Function();

/// The server refused or failed a request.
class ApiException implements Exception {
  ApiException(this.statusCode, this.body);

  final int statusCode;
  final String body;

  /// What the server said, when it said it in words: `{"error": "..."}`.
  String? get words {
    try {
      final decoded = jsonDecode(body);
      final said = decoded is Map ? decoded['error'] : null;
      return said is String && said.isNotEmpty ? said : null;
    } on FormatException {
      return null;
    }
  }

  @override
  String toString() => 'ApiException($statusCode)';
}

/// The one way the app talks to the server. Screens never build requests.
///
/// The company is never sent: the server works it out from the signed-in
/// person (docs/CHOICES.md).
class ApiClient {
  ApiClient({
    required this.config,
    required this.tokenProvider,
    http.Client? httpClient,
  }) : _http = httpClient ?? http.Client();

  final AppConfig config;
  final TokenProvider tokenProvider;
  final http.Client _http;

  /// [timeout]: stop waiting after this long (a [TimeoutException]). Without
  /// it nothing changes from before.
  Future<Map<String, dynamic>> getJson(String path, {Duration? timeout}) async {
    final response = await _limit(
      _http.get(_uri(path), headers: await _headers()),
      timeout,
    );
    return _decode(response);
  }

  Future<Map<String, dynamic>> postJson(
    String path,
    Map<String, dynamic> body, {
    Duration? timeout,
    Future<String?> Function()? tokenOverride,
  }) async {
    final response = await _limit(
      _http.post(
        _uri(path),
        headers: await _headers(tokenOverride),
        body: jsonEncode(body),
      ),
      timeout,
    );
    return _decode(response);
  }

  /// A delete. Answers `{}` when the server says nothing.
  Future<Map<String, dynamic>> deleteJson(
    String path, {
    Duration? timeout,
  }) async {
    final response = await _limit(
      _http.delete(_uri(path), headers: await _headers()),
      timeout,
    );
    return _decode(response);
  }

  Future<http.Response> _limit(Future<http.Response> call, Duration? timeout) =>
      timeout == null ? call : call.timeout(timeout);

  Future<Map<String, dynamic>> putJson(
    String path,
    Map<String, dynamic> body,
  ) async {
    final response = await _http.put(
      _uri(path),
      headers: await _headers(),
      body: jsonEncode(body),
    );
    return _decode(response);
  }

  /// A change, with extra headers such as an `Idempotency-Key`.
  Future<Map<String, dynamic>> patchJson(
    String path,
    Map<String, dynamic> body, {
    Map<String, String> headers = const {},
  }) async {
    final response = await _http.patch(
      _uri(path),
      headers: {...await _headers(), ...headers},
      body: jsonEncode(body),
    );
    return _decode(response);
  }

  Uri _uri(String path) {
    final base = config.apiBaseUrl.replaceFirst(RegExp(r'/+$'), '');
    final uri = Uri.parse('$base$path');
    // Every call carries the person's sign-in. The phone's own rule against
    // open http does not cover calls made by Flutter, so it is checked here.
    if (!uri.isScheme('https')) throw StateError('The address is not https.');
    return uri;
  }

  Future<Map<String, String>> _headers([
    Future<String?> Function()? override,
  ]) async {
    final token = await (override ?? tokenProvider)();
    return {
      'Content-Type': 'application/json',
      if (token != null) 'Authorization': 'Bearer $token',
    };
  }

  Map<String, dynamic> _decode(http.Response response) {
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw ApiException(response.statusCode, response.body);
    }
    if (response.bodyBytes.isEmpty) return <String, dynamic>{};
    // The server's JSON is UTF-8 even when it does not say so.
    return jsonDecode(utf8.decode(response.bodyBytes)) as Map<String, dynamic>;
  }
}
