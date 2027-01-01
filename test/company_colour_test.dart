import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:people_mobile/api/api_client.dart';
import 'package:people_mobile/auth/auth_controller.dart';
import 'package:people_mobile/auth/session_store.dart';
import 'package:people_mobile/company_colour.dart';
import 'package:people_mobile/config/app_config.dart';
import 'package:people_mobile/device/lock.dart';
import 'package:people_mobile/main.dart';
import 'package:phone_parts/phone_parts.dart';

import 'auth/fakes.dart';
import 'onboarding/fake_server.dart';

const _config = AppConfig(
  apiBaseUrl: 'https://api.test',
  cognitoRegion: 'r',
  cognitoUserPoolId: 'p',
  cognitoClientId: 'c',
);

const _a = 'ten_aaaaaaaaaaaaaaaaaaaaaaaaaa';
const _b = 'ten_bbbbbbbbbbbbbbbbbbbbbbbbbb';
const _teal = Color(0xFF00668D);

/// A store whose colour write waits until the test lets it through.
class _SlowReads extends MemorySessionStore {
  @override
  Future<KeptColour?> readColour() async {
    await Future<void>.delayed(const Duration(milliseconds: 20));
    return colour;
  }
}

class _SlowStore extends MemorySessionStore {
  Completer<void>? hold;
  @override
  Future<void> writeColour(KeptColour c) async {
    await hold?.future;
    colour = c;
  }
}

Future<void> _settle() async {
  for (var i = 0; i < 10; i++) {
    await Future<void>.delayed(Duration.zero);
  }
}

void main() {
  late DateTime now;
  late MemorySessionStore store;
  late FakeGateway gateway;
  late AuthController auth;
  late List<Completer<ColourAnswer>> asked;
  late ColourAnswer Function() answer;
  late bool wait;
  late CompanyColour colour;

  String token(String tenant, {Duration life = const Duration(hours: 1)}) =>
      fakeIdToken(tenantId: tenant, expires: now.add(life));

  Future<ColourAnswer> fetch() {
    final c = Completer<ColourAnswer>();
    asked.add(c);
    if (!wait) c.complete(answer());
    return c.future;
  }

  void build({DeviceLock? lock, MemorySessionStore? withStore}) {
    now = DateTime.utc(2027, 1, 1, 12);
    store = withStore ?? MemorySessionStore();
    gateway = FakeGateway(token(_a));
    asked = [];
    wait = false;
    answer = () => const ColourIs('00668D');
    auth = AuthController(
      gateway: gateway,
      store: store,
      lock: lock ?? const NoLock(),
      clock: () => now,
    );
    colour = CompanyColour(
      auth: auth,
      store: store,
      fetch: fetch,
      clock: () => now,
    );
  }

  group('what the server says (AC-2, AC-5, AC-6, AC-7)', () {
    Future<ColourAnswer> read(
      http.Response r, {
      void Function(http.BaseRequest)? seen,
    }) {
      final client = ApiClient(
        config: _config,
        tokenProvider: () async => 'tok',
        httpClient: MockClient((req) async {
          seen?.call(req);
          return r;
        }),
      );
      return fetchCompanyColour(client)();
    }

    http.Response json(Object body, [int code = 200]) =>
        http.Response(jsonEncode(body), code);

    test('only colour.light.header counts, and no company is sent', () async {
      http.BaseRequest? req;
      final a = await read(
        json({
          'name': 'X',
          'colour': {
            'use': 'header',
            'light': {'header': '00668D', 'header_text': 'FFFFFF'},
            'dark': {'header': 'F2B705', 'header_text': '000000'},
          },
        }),
        seen: (r) => req = r,
      );
      expect((a as ColourIs).hex, '00668D');
      expect(req!.url.toString(), 'https://api.test/v1/company');
      expect(req!.headers['Authorization'], 'Bearer tok');
      expect(req!.url.query, isEmpty);
    });

    test(
      'no colour, or one that is not exactly six of 0-9A-F, is none',
      () async {
        for (final c in <Object?>[
          null,
          'red',
          7,
          {},
          {'light': {}},
          {
            'light': {'header': 'ABC'},
          },
          {
            'light': {'header': 'aabbcc'},
          },
          {
            'light': {'header': '#AABBCC'},
          },
          {
            'light': {'header': 'AABBCCD'},
          },
          {
            'light': {'header': 12},
          },
        ]) {
          final a = await read(json({'name': 'X', 'colour': ?c}));
          expect(a, isA<ColourNone>(), reason: '$c');
        }
      },
    );

    test('anything else changes nothing', () async {
      for (final code in [401, 403, 404, 500]) {
        expect(await read(json({'error': 'x'}, code)), isA<ColourFailed>());
      }
      expect(await read(http.Response('<html>', 200)), isA<ColourFailed>());
    });
  });

  group('on the phone', () {
    test(
      'AC-8: the kept colour shows on the unlock screen, after the opening',
      () async {
        store = MemorySessionStore()
          ..colour = const KeptColour(hex: '00668D', tenantId: _a)
          ..saved = const SavedSession(username: 'u', refreshToken: 'r');
        build(lock: FakeLock(), withStore: store);
        await auth.restore();
        await _settle();
        expect(auth.status, AuthStatus.locked);
        expect(colour.colour, isNull, reason: 'the opening stays purple');
        colour.opened();
        expect(colour.colour, _teal);
        expect(asked, isEmpty, reason: 'nothing is read before sign-in');
      },
    );

    test('AC-8: the kept colour survives the session loading first', () async {
      final slow = _SlowReads()
        ..colour = const KeptColour(hex: '00668D', tenantId: _a)
        ..saved = const SavedSession(username: 'u', refreshToken: 'r');
      now = DateTime.utc(2027, 1, 1, 12);
      auth = AuthController(
        gateway: FakeGateway(token(_a)),
        store: slow,
        lock: FakeLock(),
        clock: () => now,
      );
      final restoring = auth.restore();
      colour = CompanyColour(auth: auth, store: slow, fetch: fetch);
      await restoring;
      expect(auth.status, AuthStatus.locked);
      colour.opened();
      await Future<void>.delayed(const Duration(milliseconds: 50));
      expect(colour.colour, _teal);
    });

    test('AC-8: a different answer is shown and kept; a quick answer waits for the opening', () async {
      store = MemorySessionStore()
        ..colour = const KeptColour(hex: '00668D', tenantId: _a)
        ..saved = const SavedSession(username: 'u', refreshToken: 'r');
      build(withStore: store);
      answer = () => const ColourIs('F2B705');
      await auth.restore();
      await _settle();
      expect(auth.status, AuthStatus.signedIn);
      expect(colour.colour, isNull);
      colour.opened();
      expect(colour.colour, const Color(0xFFF2B705));
      expect(store.colour!.hex, 'F2B705');
      expect(store.colour!.tenantId, _a);
    });

    test('AC-2, AC-6: none is purple and the kept one is gone', () async {
      build();
      colour.opened();
      await auth.signIn('a@b.co', 'pw');
      await _settle();
      expect(colour.colour, _teal);
      answer = () => const ColourNone();
      now = now.add(const Duration(hours: 2));
      colour.appReturned();
      await _settle();
      expect(colour.colour, isNull);
      expect(store.colour, isNull);
    });

    test(
      'AC-7: a failed read changes nothing and the next return reads again',
      () async {
        build();
        colour.opened();
        await auth.signIn('a@b.co', 'pw');
        await _settle();
        expect(asked, hasLength(1));
        answer = () => const ColourFailed();
        now = now.add(const Duration(hours: 2));
        colour.appReturned();
        await _settle();
        expect(asked, hasLength(2));
        expect(colour.colour, _teal);
        // Not an hour later: the failure alone asks again.
        colour.appReturned();
        await _settle();
        expect(asked, hasLength(3));
        answer = () => const ColourIs('F2B705');
        colour.appReturned();
        await _settle();
        expect(colour.colour, const Color(0xFFF2B705));
      },
    );

    test('AC-9: sign out goes purple and leaves nothing; so does a refused session', () async {
      build();
      colour.opened();
      await auth.signIn('a@b.co', 'pw');
      await _settle();
      expect(store.colour, isNotNull);
      await auth.signOut();
      await _settle();
      expect(colour.colour, isNull);
      expect(store.colour, isNull);
      expect(store.saved, isNull);
    });

    test('AC-9: "Use password" is purple', () async {
      store = MemorySessionStore()
        ..colour = const KeptColour(hex: '00668D', tenantId: _a)
        ..saved = const SavedSession(username: 'u', refreshToken: 'r');
      build(lock: FakeLock(), withStore: store);
      colour.opened();
      await auth.restore();
      await _settle();
      expect(colour.colour, _teal);
      await auth.usePassword();
      await _settle();
      expect(auth.status, AuthStatus.signedOut);
      expect(colour.colour, isNull);
    });

    test(
      'AC-9: signing out while the colour is being saved leaves nothing',
      () async {
        final slow = _SlowStore()..hold = Completer();
        build(withStore: slow);
        colour.opened();
        await auth.signIn('a@b.co', 'pw');
        await _settle();
        await auth.signOut();
        slow.hold!.complete();
        await _settle();
        expect(slow.colour, isNull);
      },
    );

    test(
      'AC-10: company B never sees A\'s colour, also when B\'s read fails',
      () async {
        store = MemorySessionStore()
          ..colour = const KeptColour(hex: '00668D', tenantId: _a);
        build(withStore: store);
        gateway.idToken = token(_b);
        answer = () => const ColourFailed();
        colour.opened();
        await _settle();
        await auth.signIn('b@b.co', 'pw');
        expect(colour.colour, isNull, reason: 'at once, before any read');
        await _settle();
        expect(colour.colour, isNull);
        expect(
          store.colour,
          isNull,
          reason: 'a failed read leaves no old colour',
        );
        // Close and open: B's unlock screen is purple.
        final again = CompanyColour(auth: auth, store: store, fetch: fetch);
        await _settle();
        again.opened();
        expect(again.colour, isNull);
      },
    );

    test(
      'AC-10: A\'s late answer after B has signed in changes nothing',
      () async {
        build();
        wait = true;
        colour.opened();
        await auth.signIn('a@b.co', 'pw');
        await _settle();
        await auth.signOut();
        gateway.idToken = token(_b);
        await auth.signIn('b@b.co', 'pw');
        await _settle();
        expect(asked, hasLength(2));
        asked[0].complete(const ColourIs('F2B705'));
        await _settle();
        expect(colour.colour, isNull);
        expect(store.colour, isNull);
        asked[1].complete(const ColourIs('0B6B45'));
        await _settle();
        expect(colour.colour, const Color(0xFF0B6B45));
        expect(store.colour!.tenantId, _b);
      },
    );

    test('AC-11: once per sign-in, not at a token renewal; again after an hour, not ten minutes', () async {
      build();
      colour.opened();
      gateway.idToken = token(_a, life: const Duration(seconds: 30));
      await auth.signIn('a@b.co', 'pw');
      await _settle();
      expect(asked, hasLength(1));
      gateway.idToken = token(_a);
      expect(await auth.idToken(), isNotNull); // renews
      await _settle();
      expect(gateway.refreshes, 1);
      expect(asked, hasLength(1), reason: 'not at a renewal');
      now = now.add(const Duration(minutes: 10));
      colour.appReturned();
      await _settle();
      expect(asked, hasLength(1), reason: 'not after ten minutes');
      now = now.add(const Duration(minutes: 51));
      colour.appReturned();
      await _settle();
      expect(asked, hasLength(2));
    });
  });

  group('in the app', () {
    Color accent(WidgetTester tester) =>
        Theme.of(tester.element(find.byType(Navigator).first))
            .extension<AppColors>()!
            .accent;

    Future<void> start(
      WidgetTester tester, {
      bool reduce = true,
      ColourFetch? fetchColour,
    }) async {
      tester.view.physicalSize = const Size(1170, 2532);
      tester.view.devicePixelRatio = 3;
      addTearDown(tester.view.reset);
      tester.platformDispatcher.accessibilityFeaturesTestValue =
          FakeAccessibilityFeatures(disableAnimations: reduce);
      addTearDown(
        tester.platformDispatcher.clearAccessibilityFeaturesTestValue,
      );
      now = DateTime.now();
      auth = AuthController(
        gateway: FakeGateway(token(_a)),
        store: MemorySessionStore(),
        lock: const NoLock(),
      );
      await tester.pumpWidget(
        NalekoPeopleApp(
          config: _config,
          auth: auth,
          onboardingApi: FakeServer().api,
          companyColour: fetchColour,
        ),
      );
      await tester.pumpAndSettle();
    }

    testWidgets(
      'AC-1: the company colour fills the Home card, light and dark',
      (tester) async {
        await start(tester, fetchColour: () async => const ColourIs('00668D'));
        expect(accent(tester), AppColors.defaultAccent);
        await auth.signIn('a@b.co', 'pw');
        await tester.pumpAndSettle();
        expect(accent(tester), _teal);
        for (final b in [Brightness.light, Brightness.dark]) {
          tester.platformDispatcher.platformBrightnessTestValue = b;
          await tester.pumpAndSettle();
          expect(accent(tester), _teal, reason: '$b');
        }
        tester.platformDispatcher.clearPlatformBrightnessTestValue();
      },
    );

    testWidgets('AC-2: no colour is purple', (tester) async {
      await start(tester, fetchColour: () async => const ColourNone());
      await auth.signIn('a@b.co', 'pw');
      await tester.pumpAndSettle();
      expect(accent(tester), const Color(0xFF5B4BD6));
    });

    testWidgets(
      'AC-12: the colour arriving keeps the chosen tab; no fade with reduced motion',
      (tester) async {
        final late = Completer<ColourAnswer>();
        await start(tester, fetchColour: () => late.future);
        await auth.signIn('a@b.co', 'pw');
        await tester.pumpAndSettle();
        await tester.tap(find.text('Me').last);
        await tester.pumpAndSettle();
        // Home's tiles are not there: this is the Me tab.
        final before = find.byKey(const Key('tile-documents'));
        expect(before, findsNothing);
        late.complete(const ColourIs('00668D'));
        await tester.pumpAndSettle();
        expect(accent(tester), _teal);
        expect(before, findsNothing);
        final app = tester.widget<MaterialApp>(find.byType(MaterialApp));
        expect(app.themeAnimationDuration, Duration.zero);
      },
    );

    testWidgets('AC-12: without reduced motion the change fades', (
      tester,
    ) async {
      await start(
        tester,
        reduce: false,
        fetchColour: () async => const ColourNone(),
      );
      final app = tester.widget<MaterialApp>(find.byType(MaterialApp));
      expect(app.themeAnimationDuration, greaterThan(Duration.zero));
    });
  });
}
