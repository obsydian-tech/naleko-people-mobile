import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart' show WidgetsFlutterBinding;

/// What the iPhone says about alerts for this app.
enum AlertPermission { notAsked, on, off }

/// The code Apple gave this phone, and which Apple system it is for:
/// `test` for a debug build, `live` for every other (NH-529).
class PhoneToken {
  const PhoneToken(this.token, this.service);

  final String token;
  final String service;
}

/// One thing the person did to an alert on the phone, handed over as it came.
/// Dart, not Swift, decides what counts (lib/alerts/alert_taps.dart).
class AlertResponse {
  const AlertResponse({
    required this.alertId,
    required this.action,
    required this.data,
  });

  /// The alert's own id, from the phone.
  final String? alertId;

  /// `default` is the normal tap; `dismiss` is a swipe away.
  final String action;

  /// Every top-level text value the server sent except `aps`.
  final Map<String, Object?> data;
}

/// The phone's side of alerts. One place for every call, so tests use a fake
/// and no test reaches Apple.
abstract class AlertPhone {
  /// False on the web and on Android: nothing here runs there.
  bool get supported;

  Future<AlertPermission> status();

  /// Asks the person once, in the iPhone's own words: alerts and sound only.
  Future<AlertPermission> ask();

  /// The code to send the server. Null when Apple gave none.
  Future<PhoneToken?> token();

  /// Stops alerts on this phone, and takes this app's old alerts off the screen.
  Future<void> stop();
  Future<void> clearShown();

  /// Opens this app's page in the iPhone's Settings.
  Future<void> openSettings();

  /// Every tap that came before Dart was ready, in order, once.
  Future<List<AlertResponse>> takeTaps();

  /// Taps that come while the app runs.
  Stream<AlertResponse> get taps;

  /// A new code, handed to the app without being asked for.
  Stream<void> get newTokens;

  /// An alert arrived while the app is open.
  Stream<void> get arrived;
}

class ApplePhone implements AlertPhone {
  ApplePhone() {
    // The phone's channel needs the app's engine link to exist first. Built
    // before runApp, it threw and the app never opened (build 6 and 7).
    WidgetsFlutterBinding.ensureInitialized();
    channel.setMethodCallHandler(_fromPhone);
  }

  static const channel = MethodChannel('com.naleko.peopleMobile/push');

  final _taps = StreamController<AlertResponse>.broadcast();
  final _newTokens = StreamController<void>.broadcast();
  final _arrived = StreamController<void>.broadcast();

  @override
  bool get supported => !kIsWeb && defaultTargetPlatform == TargetPlatform.iOS;

  @override
  Stream<AlertResponse> get taps => _taps.stream;
  @override
  Stream<void> get newTokens => _newTokens.stream;
  @override
  Stream<void> get arrived => _arrived.stream;

  Future<void> _fromPhone(MethodCall call) async {
    switch (call.method) {
      case 'tapped':
        final r = _response(call.arguments);
        if (r != null) _taps.add(r);
      case 'newToken':
        _newTokens.add(null);
      case 'arrived':
        _arrived.add(null);
    }
  }

  static AlertResponse? _response(Object? raw) {
    if (raw is! Map) return null;
    final data = raw['data'];
    return AlertResponse(
      alertId: raw['id'] is String ? raw['id'] as String : null,
      action: raw['action'] is String ? raw['action'] as String : 'default',
      data: data is Map
          ? {for (final e in data.entries) e.key.toString(): e.value}
          : const {},
    );
  }

  Future<T?> _call<T>(String method) async {
    try {
      return await channel.invokeMethod<T>(method);
    } on PlatformException {
      return null;
    } on MissingPluginException {
      return null;
    }
  }

  @override
  Future<AlertPermission> status() async => _permission(
    await _call<String>('status'),
  );

  @override
  Future<AlertPermission> ask() async => _permission(await _call<String>('ask'));

  static AlertPermission _permission(String? word) => switch (word) {
    'on' => AlertPermission.on,
    'off' => AlertPermission.off,
    _ => AlertPermission.notAsked,
  };

  @override
  Future<PhoneToken?> token() async {
    final got = await _call<Map<Object?, Object?>>('token');
    final token = got?['token'];
    final service = got?['service'];
    if (token is! String || token.isEmpty) return null;
    return PhoneToken(token, service == 'test' ? 'test' : 'live');
  }

  @override
  Future<void> stop() => _call<void>('stop');

  @override
  Future<void> clearShown() => _call<void>('clearShown');

  @override
  Future<void> openSettings() => _call<void>('openSettings');

  @override
  Future<List<AlertResponse>> takeTaps() async {
    final got = await _call<List<Object?>>('takeTaps');
    return [
      for (final raw in got ?? const <Object?>[])
        ?_response(raw),
    ];
  }
}

/// No alerts: the web, Android and tests that do not care.
class NoAlertPhone implements AlertPhone {
  const NoAlertPhone();

  @override
  bool get supported => false;
  @override
  Future<AlertPermission> status() async => AlertPermission.notAsked;
  @override
  Future<AlertPermission> ask() async => AlertPermission.notAsked;
  @override
  Future<PhoneToken?> token() async => null;
  @override
  Future<void> stop() async {}
  @override
  Future<void> clearShown() async {}
  @override
  Future<void> openSettings() async {}
  @override
  Future<List<AlertResponse>> takeTaps() async => const [];
  @override
  Stream<AlertResponse> get taps => const Stream.empty();
  @override
  Stream<void> get newTokens => const Stream.empty();
  @override
  Stream<void> get arrived => const Stream.empty();
}
