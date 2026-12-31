import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:people_mobile/auth/auth_controller.dart';
import 'package:people_mobile/auth/auth_words.dart';
import 'package:people_mobile/auth/session_store.dart';
import 'package:people_mobile/config/app_config.dart';
import 'package:people_mobile/device/lock.dart';
import 'package:people_mobile/main.dart';

import '../auth/fakes.dart';

const _config = AppConfig(
  apiBaseUrl: 'https://api.test',
  cognitoRegion: 'eu-west-1',
  cognitoUserPoolId: 'eu-west-1_x',
  cognitoClientId: 'c',
);

const _good = 'Zulu!Pass1234';

void main() {
  late FakeGateway g;
  late MemorySessionStore store;
  late AuthController auth;
  var clock = DateTime.utc(2027, 1, 1, 12);
  final prints = <String>[];

  setUp(() {
    clock = DateTime.utc(2027, 1, 1, 12);
    g = FakeGateway(fakeIdToken(expires: DateTime.utc(2030)));
    store = MemorySessionStore();
    auth = AuthController(
      gateway: g,
      store: store,
      lock: const NoLock(),
      clock: () => clock,
    );
  });

  Future<void> open(WidgetTester tester, {String typed = ''}) async {
    await tester.pumpWidget(NalekoPeopleApp(config: _config, auth: auth));
    await tester.pumpAndSettle();
    if (typed.isNotEmpty) {
      await tester.enterText(find.byKey(const Key('email')), typed);
    }
    await tester.ensureVisible(find.text('Forgot password?'));
    await tester.tap(find.text('Forgot password?'));
    await tester.pumpAndSettle();
  }

  Future<void> forgot(WidgetTester tester) async {
    await tester.ensureVisible(find.text('Forgot password?'));
    await tester.tap(find.text('Forgot password?'));
    await tester.pumpAndSettle();
  }

  Future<void> tapKey(WidgetTester tester, String key) async {
    await tester.ensureVisible(find.byKey(Key(key)));
    await tester.tap(find.byKey(Key(key)));
    await tester.pump();
  }

  Future<void> sendCode(
    WidgetTester tester, [
    String email = 'zodwa@example.com',
  ]) async {
    await tester.enterText(find.byKey(const Key('reset-email')), email);
    await tapKey(tester, 'reset-send');
    await tester.pumpAndSettle();
  }

  Future<void> fillAndChange(
    WidgetTester tester, {
    String code = '123456',
    String password = _good,
  }) async {
    await tester.enterText(find.byKey(const Key('reset-code')), code);
    await tester.enterText(find.byKey(const Key('reset-password')), password);
    await tapKey(tester, 'reset-change');
  }

  String codeText(WidgetTester tester) => tester
      .widget<TextField>(find.byKey(const Key('reset-code')))
      .controller!
      .text;
  String passText(WidgetTester tester) => tester
      .widget<TextField>(find.byKey(const Key('reset-password')))
      .controller!
      .text;

  group('AC-1 step 1', () {
    testWidgets('opens with the prototype words and the typed email', (
      tester,
    ) async {
      await open(tester, typed: 'zodwa@example.com');
      expect(find.text('Reset password'), findsOneWidget);
      expect(find.text("We'll email you a 6-digit code."), findsOneWidget);
      expect(find.text('Send code'), findsOneWidget);
      expect(find.text('This is coming soon.'), findsNothing);
      expect(
        tester
            .widget<TextField>(find.byKey(const Key('reset-email')))
            .controller!
            .text,
        'zodwa@example.com',
      );
    });
  });

  group('AC-2 the whole reset', () {
    testWidgets('email, code, new password: one call each, then sign-in', (
      tester,
    ) async {
      await open(tester, typed: 'zodwa@example.com');
      await tapKey(tester, 'reset-send');
      await tester.pumpAndSettle();
      expect(g.requests, 1);
      expect(find.text('Enter the code'), findsOneWidget);
      expect(
        find.text(
          'If zodwa@example.com has a Naleko People account, a 6-digit code is on its way. It works for 1 hour.',
        ),
        findsOneWidget,
      );
      expect(
        find.text(
          'At least 12 characters, with an upper case letter, a lower case letter, a number and a symbol.',
        ),
        findsOneWidget,
      );
      expect(
        find.text(
          "Haven't set a password yet? Use the link in your welcome email.",
        ),
        findsOneWidget,
      );
      await fillAndChange(tester, code: '123 456', password: 'Zulu!Pass 1234');
      await tester.pumpAndSettle();
      expect(g.confirms, 1);
      expect(g.lastCode, '123456');
      expect(g.lastNewPassword, 'Zulu!Pass 1234');
      expect(g.lastResetEmail, 'zodwa@example.com');
      // Back on sign-in: email filled, password empty, the line shown.
      expect(
        find.text('Your password is changed. Sign in with your new password.'),
        findsOneWidget,
      );
      expect(
        tester
            .widget<TextField>(find.byKey(const Key('email')))
            .controller!
            .text,
        'zodwa@example.com',
      );
      expect(
        tester
            .widget<TextField>(find.byKey(const Key('password')))
            .controller!
            .text,
        '',
      );
      expect(auth.status, AuthStatus.signedOut);
      expect(g.signIns, 0);
      // The line stays until the person types.
      await tester.enterText(find.byKey(const Key('password')), 'x');
      await tester.pump();
      expect(
        find.text('Your password is changed. Sign in with your new password.'),
        findsNothing,
      );
    });

    testWidgets('the email is trimmed, the password never is', (tester) async {
      await open(tester);
      await sendCode(tester, '  zodwa@example.com ');
      expect(g.lastResetEmail, 'zodwa@example.com');
      await fillAndChange(tester, password: ' Zulu!Pass1234');
      await tester.pump();
      // A leading space is refused before anything is sent.
      expect(g.confirms, 0);
      expect(find.text(resetWords.passwordGeneral), findsOneWidget);
    });
  });

  group('AC-3 the same answer for every account', () {
    Future<List<String>> shown(WidgetTester tester) async {
      final texts = tester
          .widgetList<Text>(find.byType(Text))
          .map((t) => t.data ?? '')
          .where((t) => t.isNotEmpty)
          .toList();
      return texts;
    }

    testWidgets(
      'known, unknown, refused and unheard-of all open step 2 alike',
      (tester) async {
        final seen = <List<String>>[];
        for (final fails in [
          null,
          ResetProblem.wrongCode,
          ResetProblem.other,
          ResetProblem.expired,
          ResetProblem.badPassword,
        ]) {
          g.requestFails = fails;
          await open(tester, typed: 'someone@example.com');
          await tapKey(tester, 'reset-send');
          await tester.pumpAndSettle();
          seen.add(await shown(tester));
          await tester.pumpWidget(const SizedBox());
          auth = AuthController(
            gateway: g,
            store: store,
            lock: const NoLock(),
            clock: () => clock,
          );
        }
        for (final s in seen) {
          expect(s, seen.first);
        }
        expect(seen.first, contains('Enter the code'));
      },
    );

    testWidgets('only no connection and too many tries show an error', (
      tester,
    ) async {
      await open(tester, typed: 'a@b.co');
      g.requestFails = ResetProblem.tooMany;
      await tapKey(tester, 'reset-send');
      await tester.pumpAndSettle();
      expect(
        find.text('Too many attempts. Try again in a few minutes.'),
        findsOneWidget,
      );
      expect(find.text('Enter the code'), findsNothing);
      g.requestFails = ResetProblem.offline;
      await tapKey(tester, 'reset-send');
      await tester.pumpAndSettle();
      expect(
        find.text(
          "We can't reach Naleko People. Check your connection and try again.",
        ),
        findsOneWidget,
      );
    });
  });

  group('AC-4 and AC-5 words and nothing sent', () {
    testWidgets('a bad email, a bad code, a bad password: nothing is sent', (
      tester,
    ) async {
      await open(tester, typed: 'nope');
      await tapKey(tester, 'reset-send');
      await tester.pump();
      expect(find.text('Enter a valid email.'), findsOneWidget);
      expect(g.requests, 0);
      await sendCode(tester);
      // Empty everything.
      await tapKey(tester, 'reset-change');
      expect(find.text('Enter the code from the email.'), findsOneWidget);
      expect(find.text('Enter a new password.'), findsOneWidget);
      await fillAndChange(tester, code: '123', password: 'short');
      expect(find.text('The code is 6 digits.'), findsOneWidget);
      expect(
        find.text(
          'Use at least 12 characters. Add an upper case letter. Add a number. Add a symbol, such as ! or #.',
        ),
        findsOneWidget,
      );
      expect(g.confirms, 0);
    });

    testWidgets(
      'every service answer has its words and nothing typed is lost',
      (tester) async {
        await open(tester, typed: 'zodwa@example.com');
        await tapKey(tester, 'reset-send');
        await tester.pumpAndSettle();
        final cases = <ResetProblem, String>{
          ResetProblem.wrongCode:
              'That code is not right. Check the email and try again.',
          ResetProblem.expired: 'That code has expired. Send a new code.',
          ResetProblem.badPassword:
              'Check the password against the rules under the field.',
          ResetProblem.tooMany:
              'Too many attempts. Try again in a few minutes.',
          ResetProblem.offline: "We can't reach Naleko People. Check your connection and try again.",
          ResetProblem.other: "That didn't work. Try again in a few minutes.",
        };
        for (final c in cases.entries) {
          g.confirmFails = c.key;
          await fillAndChange(tester);
          await tester.pumpAndSettle();
          expect(find.text(c.value), findsOneWidget, reason: '${c.key}');
          expect(codeText(tester), '123456');
          expect(passText(tester), _good);
        }
        // The service's own words never appear.
        expect(find.textContaining('Exception'), findsNothing);
      },
    );

    testWidgets('a double tap makes one call', (tester) async {
      await open(tester, typed: 'zodwa@example.com');
      g.requestHold = Completer();
      await tester.ensureVisible(find.byKey(const Key('reset-send')));
      await tester.tap(find.byKey(const Key('reset-send')));
      await tester.pump();
      await tester.tap(
        find.byKey(const Key('reset-send')),
        warnIfMissed: false,
      );
      await tester.pump();
      expect(g.requests, 1);
      g.requestHold!.complete(null);
      await tester.pumpAndSettle();
      g.confirmHold = Completer();
      await fillAndChange(tester);
      await tester.tap(
        find.byKey(const Key('reset-change')),
        warnIfMissed: false,
      );
      await tester.pump();
      expect(g.confirms, 1);
      g.confirmHold!.complete(null);
      await tester.pumpAndSettle();
    });
  });

  group('AC-6 waiting', () {
    testWidgets(
      'a call that never answers ends at 20 seconds and the panel closes again',
      (tester) async {
        await open(tester, typed: 'zodwa@example.com');
        g.requestHold = Completer();
        await tapKey(tester, 'reset-send');
        // Busy: the panel cannot be closed.
        await tester.tapAt(const Offset(10, 10));
        await tester.pump(const Duration(seconds: 1));
        expect(find.text('Reset password'), findsOneWidget);
        await tester.pump(const Duration(seconds: 20));
        expect(
          find.text(
            "We can't reach Naleko People. Check your connection and try again.",
          ),
          findsOneWidget,
        );
        // Now it can be closed.
        await tester.tapAt(const Offset(10, 10));
        await tester.pumpAndSettle();
        expect(find.text('Reset password'), findsNothing);
        // A late answer changes nothing.
        g.requestHold!.complete(null);
        await tester.pumpAndSettle();
        expect(find.text('Enter the code'), findsNothing);
      },
    );

    testWidgets('a late "changed" answer still removes the saved session', (
      tester,
    ) async {
      await open(tester, typed: 'zodwa@example.com');
      await tapKey(tester, 'reset-send');
      await tester.pumpAndSettle();
      store.saved = const SavedSession(
        username: 'zodwa@example.com',
        refreshToken: 'old',
      );
      g.confirmHold = Completer();
      await fillAndChange(tester);
      await tester.pump(const Duration(seconds: 21));
      expect(
        find.text(
          "We can't reach Naleko People. Check your connection and try again.",
        ),
        findsOneWidget,
      );
      expect(store.saved, isNotNull);
      g.confirmHold!.complete(null);
      await tester.pumpAndSettle();
      // Nothing moved on screen, but the old session is gone.
      expect(find.text('Enter the code'), findsOneWidget);
      expect(find.text(resetWords.changed), findsNothing);
      expect(store.saved, isNull);
    });
  });

  group('AC-7 sending again', () {
    testWidgets(
      'waits 30 seconds by the clock; a different email starts over',
      (tester) async {
        await open(tester, typed: 'zodwa@example.com');
        await tapKey(tester, 'reset-send');
        await tester.pumpAndSettle();
        expect(find.text('Send a new code (30s)'), findsOneWidget);
        // Time passes in another app.
        clock = clock.add(const Duration(seconds: 12));
        await tester.pump(const Duration(seconds: 1));
        expect(find.text('Send a new code (18s)'), findsOneWidget);
        await tester.tap(find.textContaining('Send a new code'));
        await tester.pump();
        expect(g.requests, 1);
        clock = clock.add(const Duration(seconds: 20));
        await tester.pump(const Duration(seconds: 1));
        await tester.tap(find.text('Send a new code'));
        await tester.pumpAndSettle();
        expect(g.requests, 2);
        expect(find.text('A new code is on its way.'), findsOneWidget);
        expect(find.textContaining('Send a new code ('), findsOneWidget);
        await tester.enterText(find.byKey(const Key('reset-code')), '123456');
        await tester.enterText(find.byKey(const Key('reset-password')), _good);
        await tester.tap(find.text('Use a different email'));
        await tester.pumpAndSettle();
        expect(find.text('Reset password'), findsOneWidget);
        await tapKey(tester, 'reset-send');
        await tester.pumpAndSettle();
        expect(codeText(tester), '');
        expect(passText(tester), '');
      },
    );
  });

  group('AC-8 leaving and coming back', () {
    testWidgets('the step and the typing stay while the app is away', (
      tester,
    ) async {
      await open(tester, typed: 'zodwa@example.com');
      await tapKey(tester, 'reset-send');
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const Key('reset-code')), '123456');
      await tester.enterText(find.byKey(const Key('reset-password')), _good);
      // Show the password, then leave the app for six minutes.
      await tester.tap(find.bySemanticsLabel('Show password'));
      await tester.pump();
      expect(
        tester
            .widget<TextField>(find.byKey(const Key('reset-password')))
            .obscureText,
        isFalse,
      );
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      await tester.pump();
      expect(find.byKey(const Key('privacy-cover')), findsOneWidget);
      clock = clock.add(const Duration(minutes: 6));
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pump();
      expect(find.byKey(const Key('privacy-cover')), findsNothing);
      expect(find.text('Enter the code'), findsOneWidget);
      expect(codeText(tester), '123456');
      expect(passText(tester), _good);
      expect(
        tester
            .widget<TextField>(find.byKey(const Key('reset-password')))
            .obscureText,
        isTrue,
      );
    });

    testWidgets(
      'closing and reopening gives step 2 with code and password empty',
      (tester) async {
        await open(tester, typed: 'zodwa@example.com');
        await tapKey(tester, 'reset-send');
        await tester.pumpAndSettle();
        await tester.enterText(find.byKey(const Key('reset-code')), '123456');
        await tester.enterText(find.byKey(const Key('reset-password')), _good);
        await tester.tapAt(const Offset(10, 10));
        await tester.pumpAndSettle();
        await forgot(tester);
        expect(find.text('Enter the code'), findsOneWidget);
        expect(codeText(tester), '');
        expect(passText(tester), '');
        expect(g.requests, 1);
      },
    );

    testWidgets('step 1 again after the email changed, an hour, or a change', (
      tester,
    ) async {
      await open(tester, typed: 'zodwa@example.com');
      await tapKey(tester, 'reset-send');
      await tester.pumpAndSettle();
      await tester.tapAt(const Offset(10, 10));
      await tester.pumpAndSettle();
      // The email on the sign-in screen is no longer the one.
      await tester.enterText(
        find.byKey(const Key('email')),
        'other@example.com',
      );
      await forgot(tester);
      expect(find.text('Reset password'), findsOneWidget);
      expect(
        tester
            .widget<TextField>(find.byKey(const Key('reset-email')))
            .controller!
            .text,
        'other@example.com',
      );
      await tester.tapAt(const Offset(10, 10));
      await tester.pumpAndSettle();
      // Same email, but an hour has passed since the code went.
      await tester.enterText(
        find.byKey(const Key('email')),
        'zodwa@example.com',
      );
      await forgot(tester);
      expect(find.text('Enter the code'), findsOneWidget);
      await tester.tapAt(const Offset(10, 10));
      await tester.pumpAndSettle();
      clock = clock.add(const Duration(hours: 1, seconds: 1));
      await forgot(tester);
      expect(find.text('Reset password'), findsOneWidget);
      // After a successful change it opens at step 1 as well.
      await tapKey(tester, 'reset-send');
      await tester.pumpAndSettle();
      await fillAndChange(tester);
      await tester.pumpAndSettle();
      await forgot(tester);
      expect(find.text('Reset password'), findsOneWidget);
    });
  });

  group('review fixes', () {
    testWidgets(
      'a wrong password, then a reset: the changed line shows and the old error is gone',
      (tester) async {
        g.signInFails = SignInProblem.wrong;
        await tester.pumpWidget(NalekoPeopleApp(config: _config, auth: auth));
        await tester.pumpAndSettle();
        await tester.enterText(
          find.byKey(const Key('email')),
          'zodwa@example.com',
        );
        await tester.enterText(find.byKey(const Key('password')), 'nope');
        await tapKey(tester, 'sign-in');
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('problem')), findsOneWidget);
        await forgot(tester);
        await tapKey(tester, 'reset-send');
        await tester.pumpAndSettle();
        await fillAndChange(tester);
        await tester.pumpAndSettle();
        expect(find.text(resetWords.changed), findsOneWidget);
        expect(find.byKey(const Key('problem')), findsNothing);
      },
    );

    testWidgets('an email typed only in the panel: reopening gives step 2', (
      tester,
    ) async {
      await open(tester);
      await sendCode(tester, 'zodwa@example.com');
      expect(find.text('Enter the code'), findsOneWidget);
      await tester.tapAt(const Offset(10, 10));
      await tester.pumpAndSettle();
      await forgot(tester);
      expect(find.text('Enter the code'), findsOneWidget);
      // Changing the email on the sign-in screen starts again at step 1.
      await tester.tapAt(const Offset(10, 10));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const Key('email')),
        'other@example.com',
      );
      await forgot(tester);
      expect(find.text('Reset password'), findsOneWidget);
    });

    testWidgets(
      'the line under the heading is in the quiet colour on both steps',
      (tester) async {
        await open(tester);
        Color? colour(String text) =>
            tester.widget<Text>(find.text(text)).style?.color;
        final quiet = Theme.of(
          tester.element(find.text("We'll email you a 6-digit code.")),
        ).brightness;
        expect(quiet, isNotNull);
        final step1 = colour("We'll email you a 6-digit code.");
        await sendCode(tester, 'zodwa@example.com');
        final step2 = colour(resetLead('zodwa@example.com'));
        expect(step1, isNotNull);
        expect(step2, step1);
        // Not the near-black of the body words.
        expect(
          step1,
          isNot(tester.widget<Text>(find.text('Enter the code')).style?.color),
        );
      },
    );

    testWidgets(
      'a late "changed" answer does not remove the session of someone who signed in since',
      (tester) async {
        g.confirmHold = Completer();
        final late = auth.confirmReset('zodwa@example.com', '123456', _good);
        await auth.signIn('zodwa@example.com', 'pw');
        expect(store.saved, isNotNull);
        g.confirmHold!.complete(null);
        await late;
        expect(store.saved, isNotNull);
        expect(auth.status, AuthStatus.signedIn);
      },
    );
  });

  group('AC-9 the saved session', () {
    testWidgets('gone after a change, kept after a failed or abandoned reset', (
      tester,
    ) async {
      await open(tester, typed: 'zodwa@example.com');
      store.saved = const SavedSession(
        username: 'zodwa@example.com',
        refreshToken: 'old',
      );
      await tapKey(tester, 'reset-send');
      await tester.pumpAndSettle();
      expect(store.saved, isNotNull);
      g.confirmFails = ResetProblem.wrongCode;
      await fillAndChange(tester);
      await tester.pumpAndSettle();
      expect(store.saved, isNotNull);
      await tester.tapAt(const Offset(10, 10));
      await tester.pumpAndSettle();
      expect(store.saved, isNotNull);
      await forgot(tester);
      g.confirmFails = null;
      await fillAndChange(tester);
      await tester.pumpAndSettle();
      expect(store.saved, isNull);
      // A restart shows sign-in, not Face ID.
      final fresh = AuthController(
        gateway: g,
        store: store,
        lock: FakeLock(),
        clock: () => clock,
      );
      await fresh.restore();
      expect(fresh.status, AuthStatus.signedOut);
    });
  });

  group('AC-10 nothing kept', () {
    testWidgets(
      'code and password are not in the store, the prints or the errors',
      (tester) async {
        final old = debugPrint;
        debugPrint = (message, {wrapWidth}) => prints.add(message ?? '');
        addTearDown(() => debugPrint = old);
        // Every time the phone is told to end a fill-in, and whether to save.
        final saves = <Object?>[];
        tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          SystemChannels.textInput,
          (call) async {
            if (call.method == 'TextInput.finishAutofillContext') {
              saves.add(call.arguments);
            }
            return null;
          },
        );
        addTearDown(
          () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
            SystemChannels.textInput,
            null,
          ),
        );
        await open(tester, typed: 'zodwa@example.com');
        store.saved = const SavedSession(
          username: 'zodwa@example.com',
          refreshToken: 'old',
        );
        await tapKey(tester, 'reset-send');
        await tester.pumpAndSettle();
        g.confirmFails = ResetProblem.other;
        await fillAndChange(tester);
        await tester.pumpAndSettle();
        // Close without a change: the phone is asked to save nothing.
        await tester.tapAt(const Offset(10, 10));
        await tester.pumpAndSettle();
        expect(saves, isNot(contains(true)));
        expect(store.saved!.refreshToken, 'old');
        expect(store.saved.toString(), isNot(contains(_good)));
        for (final line in prints) {
          expect(line, isNot(contains(_good)));
          expect(line, isNot(contains('123456')));
        }
        // The words on screen carry neither.
        expect(find.textContaining(_good), findsNothing);
        // Only a successful change lets the phone offer to save.
        await forgot(tester);
        g.confirmFails = null;
        await fillAndChange(tester);
        await tester.pumpAndSettle();
        expect(saves, contains(true));
      },
    );
  });

  group('AC-11 fits and is read out', () {
    testWidgets('smallest phone, largest text, keyboard open, both steps', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(320, 568);
      tester.view.devicePixelRatio = 1;
      tester.view.viewInsets = const FakeViewPadding(bottom: 260);
      tester.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(tester.view.reset);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      final handle = tester.ensureSemantics();
      await open(tester, typed: 'zodwa@example.com');
      expect(tester.takeException(), isNull);
      expect(find.bySemanticsLabel('Email'), findsWidgets);
      await tapKey(tester, 'reset-send');
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      for (final label in [
        'Code',
        'New password',
        'Show password',
        'Change password',
      ]) {
        expect(find.bySemanticsLabel(label), findsOneWidget, reason: label);
      }
      await tester.ensureVisible(find.byKey(const Key('reset-change')));
      handle.dispose();
    });
  });
}
