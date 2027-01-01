import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:people_mobile/api/api_client.dart';
import 'package:people_mobile/config/app_config.dart';
import 'package:phone_parts/phone_parts.dart';

/// Rules that hold for every line of the Batsi code (NH-547, 4.8 and the
/// start of section 9).
void main() {
  final files = Directory('lib/batsi')
      .listSync()
      .whereType<File>()
      .where((f) => f.path.endsWith('.dart'))
      .toList();

  test('nothing is written to storage or to logs', () {
    expect(files, isNotEmpty);
    const banned = [
      'print(',
      'debugPrint',
      'developer.log',
      'log(',
      'SecureStorage',
      'flutter_secure_storage',
      'SharedPreferences',
      'path_provider',
      'File(',
      'writeAsString',
    ];
    for (final f in files) {
      final text = f.readAsStringSync();
      for (final word in banned) {
        expect(text.contains(word), isFalse, reason: '${f.path}: $word');
      }
    }
  });

  test(
    'the phone never confirms a register draft or reads raw look-up data',
    () {
      for (final f in files) {
        final text = f.readAsStringSync();
        expect(text.contains('/v1/employees'), isFalse, reason: f.path);
        expect(text.contains('confirmEndpoint'), isFalse, reason: f.path);
        expect(text.contains('pendingAction'), isFalse, reason: f.path);
        if (!f.path.endsWith('batsi_models.dart')) {
          expect(text.contains('structuredData'), isFalse, reason: f.path);
        }
      }
    },
  );

  test('no real address, login or model name in the Batsi code or tests', () {
    final all = [
      ...files,
      ...Directory('test/batsi')
          .listSync()
          .whereType<File>()
          .where((f) => !f.path.endsWith('rules_test.dart')),
    ];
    for (final f in all) {
      final text = f.readAsStringSync();
      expect(
        RegExp(r'https://[a-z0-9.-]+\.(com|co\.za|net)').hasMatch(text),
        isFalse,
        reason: f.path,
      );
      expect(text.contains('claude-'), isFalse, reason: f.path);
      expect(text.contains('anthropic'), isFalse, reason: f.path);
    }
  });

  test('the Batsi address is https only and optional', () {
    const none = AppConfig(
      apiBaseUrl: 'https://a.test',
      cognitoRegion: 'r',
      cognitoUserPoolId: 'p',
      cognitoClientId: 'c',
    );
    expect(none.hasBatsiAddress, isFalse);
    expect(none.isComplete, isTrue, reason: 'a build without it still starts');
    const http1 = AppConfig(
      apiBaseUrl: 'https://a.test',
      agentApiBaseUrl: 'http://agent.test',
      cognitoRegion: 'r',
      cognitoUserPoolId: 'p',
      cognitoClientId: 'c',
    );
    expect(http1.hasBatsiAddress, isFalse);
    const good = AppConfig(
      apiBaseUrl: 'https://a.test',
      agentApiBaseUrl: 'https://agent.test',
      cognitoRegion: 'r',
      cognitoUserPoolId: 'p',
      cognitoClientId: 'c',
    );
    expect(good.hasBatsiAddress, isTrue);
    expect(good.forBatsi.apiBaseUrl, 'https://agent.test');
  });

  group('the older client calls behave as before', () {
    test('delete, and a time limit only when one is asked for', () async {
      final seen = <String>[];
      final client = MockClient((r) async {
        seen.add('${r.method} ${r.url.path}');
        if (r.url.path == '/slow') {
          return Future<http.Response>.delayed(
            const Duration(milliseconds: 200),
            () => http.Response('{}', 200),
          );
        }
        return http.Response('', 200);
      });
      final api = ApiClient(
        config: const AppConfig(
          apiBaseUrl: 'https://a.test/',
          cognitoRegion: 'r',
          cognitoUserPoolId: 'p',
          cognitoClientId: 'c',
        ),
        tokenProvider: () async => 't',
        httpClient: client,
      );
      expect(await api.deleteJson('/x'), isEmpty);
      expect(seen, ['DELETE /x']);
      // No limit given: it waits, as before.
      expect(await api.getJson('/slow'), isEmpty);
      await expectLater(
        api.getJson('/slow', timeout: const Duration(milliseconds: 20)),
        throwsA(isA<Exception>()),
      );
    });
  });

  group('the parts', () {
    testWidgets('a tab with onSelect runs it and the shell stays put', (
      tester,
    ) async {
      var picked = 0;
      await tester.pumpWidget(
        MaterialApp(
          theme: buildAppTheme(brightness: Brightness.light),
          home: AppShell(
            tabs: [
              ShellTab(
                id: 'home',
                tab: AppTab(label: 'Home', icon: AppIcons.house),
                builder: (_, _) => const Text('Home screen'),
              ),
              ShellTab(
                id: 'batsi',
                tab: AppTab(label: 'Batsi', icon: AppIcons.sparkles),
                onSelect: () => picked++,
                builder: (_, _) => const Text('Batsi screen'),
              ),
            ],
          ),
        ),
      );
      await tester.tap(find.text('Batsi').last);
      await tester.pumpAndSettle();
      expect(picked, 1);
      expect(find.text('Home screen'), findsOneWidget);
      expect(find.text('Batsi screen'), findsNothing);
    });

    testWidgets('AnswerText types in, is read whole once, and a tap finishes', (
      tester,
    ) async {
      var done = 0;
      var progress = 0;
      await tester.pumpWidget(
        MaterialApp(
          theme: buildAppTheme(brightness: Brightness.light),
          home: Scaffold(
            body: AnswerText(
              'one two three four five six seven eight nine ten',
              typing: true,
              onDone: () => done++,
              onProgress: () => progress++,
            ),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 150));
      expect(progress, greaterThan(0));
      expect(done, 0);
      expect(
        find.bySemanticsLabel(
          'one two three four five six seven eight nine ten',
        ),
        findsOneWidget,
      );
      await tester.tap(find.byType(AnswerText));
      await tester.pump();
      await tester.pump();
      expect(done, 1);
      await tester.pump(const Duration(seconds: 2));
      expect(done, 1, reason: 'said once');
    });

    testWidgets('without typing, or with reduce motion, it is there at once', (
      tester,
    ) async {
      tester.platformDispatcher.accessibilityFeaturesTestValue =
          const FakeAccessibilityFeatures(disableAnimations: true);
      addTearDown(
        tester.platformDispatcher.clearAccessibilityFeaturesTestValue,
      );
      var done = 0;
      await tester.pumpWidget(
        MaterialApp(
          theme: buildAppTheme(brightness: Brightness.light),
          home: Scaffold(
            body: AnswerText('all of it', typing: true, onDone: () => done++),
          ),
        ),
      );
      await tester.pump();
      expect(find.text('all of it'), findsOneWidget);
      expect(done, 1);
    });
  });

  // Keeps the import used.
  test('clipboard channel exists', () {
    expect(SystemChannels.platform.name, 'flutter/platform');
  });
}
