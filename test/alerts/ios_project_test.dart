import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// The Swift side has no tests of its own here, so these read the files
/// (NH-529, section 7): the project setting behind `service`, and the points
/// the build reviewer also ticks by reading.
void main() {
  String block(String uuid, String name) {
    final text = File('ios/Runner.xcodeproj/project.pbxproj').readAsStringSync();
    final start = text.indexOf('$uuid /* $name */ = {');
    expect(start, greaterThan(-1), reason: name);
    return text.substring(start, text.indexOf('name = $name;', start));
  }

  test('AC-3 DEBUG is on in Runner Debug, and not in Release or Profile', () {
    expect(
      block('97C147061CF9000F007C117D', 'Debug'),
      contains('SWIFT_ACTIVE_COMPILATION_CONDITIONS = DEBUG'),
    );
    expect(
      block('97C147071CF9000F007C117D', 'Release'),
      isNot(contains('SWIFT_ACTIVE_COMPILATION_CONDITIONS')),
    );
    expect(
      block('249021D4217E4FDB00AE95B9', 'Profile'),
      isNot(contains('SWIFT_ACTIVE_COMPILATION_CONDITIONS')),
    );
  });

  final app = File('ios/Runner/AppDelegate.swift').readAsStringSync();
  final scene = File('ios/Runner/SceneDelegate.swift').readAsStringSync();

  test('both places a tap can arrive are read, and super is called', () {
    expect(scene, contains('connectionOptions.notificationResponse'));
    expect(scene, contains('super.scene(scene, willConnectTo: session'));
    expect(app, contains('didReceive response: UNNotificationResponse'));
  });

  test('Apple\'s done block is called every time, in both delegate methods', () {
    expect(RegExp(r'completionHandler\(\)').allMatches(app), hasLength(1));
    expect(app, contains('completionHandler([.banner, .list, .sound])'));
  });

  test('every response goes over with its id and action; the new token is '
      'sent on', () {
    expect(app, contains('"id": request.identifier'));
    expect(app, contains('"action": action'));
    expect(app, contains('invokeMethod("newToken"'));
    expect(app, contains('UNUserNotificationCenter.current().delegate'));
  });

  test('the token is neither stored nor logged; no number on the icon', () {
    for (final code in [app, scene]) {
      expect(code, isNot(contains('UserDefaults')));
      expect(code, isNot(contains('Keychain')));
      expect(code, isNot(contains('print(')));
      expect(code, isNot(contains('NSLog')));
      expect(code, isNot(contains('os_log')));
      expect(code, isNot(contains('.badge')));
    }
  });
}
