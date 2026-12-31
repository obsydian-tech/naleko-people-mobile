import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// The phone said no to alerts.
class AlertsRefused implements Exception {}

/// Asks the phone for alerts and for the code Apple sends them to.
/// iPhone only: Android has no alerts in this first journey.
abstract class Push {
  bool get supported;

  /// Throws [AlertsRefused] when the person says no.
  Future<String> register();
}

class ApplePush implements Push {
  static const channel = MethodChannel('com.naleko.peopleMobile/push');

  @override
  bool get supported => !kIsWeb && defaultTargetPlatform == TargetPlatform.iOS;

  @override
  Future<String> register() async {
    try {
      final code = await channel
          .invokeMethod<String>('register')
          .timeout(const Duration(seconds: 60));
      return code!;
    } on PlatformException catch (e) {
      if (e.code == 'refused') throw AlertsRefused();
      rethrow;
    }
  }
}
