import 'dart:async';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:people_mobile/auth/auth_controller.dart';
import 'package:people_mobile/auth/session_store.dart';
import 'package:people_mobile/config/app_config.dart';
import 'package:people_mobile/device/files.dart';
import 'package:people_mobile/device/lock.dart';
import 'package:people_mobile/main.dart';
import 'package:people_mobile/onboarding/document_queue.dart';
import 'package:people_mobile/onboarding/document_run.dart';
import 'package:people_mobile/onboarding/onboarding_api.dart';

import '../auth/fakes.dart';
import 'fake_server.dart';

/// NH-541 part 2: the run of several documents, its queue, Skip, the line of
/// bars and the "Sent" screen. Made-up server, camera and files only.
void main() {
  late FakeServer server;
  late FakePhotos camera;
  late FakeShots shots;
  late FakeChooser files;
  late AuthController auth;

  setUp(() {
    server = FakeServer()..consented = true;
    camera = FakePhotos();
    shots = FakeShots()..next = testPhoto();
    files = FakeChooser();
  });

  Map<String, dynamic> doc(
    String type,
    String state, {
    bool required = true,
    List<Map<String, dynamic>> files = const [],
  }) => {'type': type, 'required': required, 'state': state, 'files': files};

  /// The certificate can be skipped: listed, not required, not sent.
  void withMatric({bool required = false}) => server.otherDocs.add(
    doc('MATRIC_CERTIFICATE', 'NOT_UPLOADED', required: required),
  );

  Future<void> start(WidgetTester tester) async {
    tester.view.physicalSize = const Size(1170, 2532);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    tester.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
    auth = AuthController(
      gateway: FakeGateway(
        fakeIdToken(expires: DateTime.now().add(const Duration(hours: 1))),
      ),
      store: MemorySessionStore(),
      lock: const NoLock(),
    );
    await tester.pumpWidget(
      NalekoPeopleApp(
        config: const AppConfig(
          apiBaseUrl: 'https://api.test',
          cognitoRegion: 'r',
          cognitoUserPoolId: 'p',
          cognitoClientId: 'c',
        ),
        auth: auth,
        onboardingApi: server.api,
        camera: camera,
        viewfinder: shots,
        files: files,
      ),
    );
    await tester.pumpAndSettle();
    await auth.signIn('test@example.com', 'pw');
    await tester.pumpAndSettle();
  }

  Finder key(String k) => find.byKey(Key(k));

  Future<void> tap(WidgetTester tester, Finder f) async {
    await tester.ensureVisible(f);
    await tester.tap(f);
    await tester.pumpAndSettle();
  }

  Future<void> shoot(WidgetTester tester) async {
    await tester.tap(find.bySemanticsLabel('Take photo'));
    await tester.pumpAndSettle();
  }

  /// Real time, because photos are made ready on another thread and uploads
  /// are real futures, until [until] holds.
  Future<void> wait(WidgetTester tester, bool Function() until) async {
    await tester.runAsync(() async {
      for (var i = 0; i < 300; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 40));
        await tester.pump(const Duration(milliseconds: 400));
        if (until()) break;
      }
    });
    await tester.pump(const Duration(milliseconds: 400));
  }

  bool onCamera() => find.text('Fit all four corners').evaluate().isNotEmpty;

  /// "Yes, next" / "Yes, send it": the check runs and a good photo goes on by
  /// itself: to the next camera, or to the end.
  Future<void> yes(WidgetTester tester) async {
    await tester.ensureVisible(key('send-id'));
    await tester.runAsync(() async {
      await tester.tap(key('send-id'));
    });
    await wait(
      tester,
      () =>
          onCamera() ||
          key('run-sent').evaluate().isNotEmpty ||
          key('run-not-sent').evaluate().isNotEmpty ||
          key('run-close').evaluate().isNotEmpty ||
          key('retake').evaluate().isNotEmpty &&
              key('send-id').evaluate().isEmpty,
    );
  }

  /// Home, the card, the run's first camera.
  Future<void> begin(WidgetTester tester) async {
    await start(tester);
    await tap(tester, find.text('Take photo'));
  }

  int puts() => server.calls.where((c) => c == 'PUT storage').length;

  /// Home is in front: its ring is on screen (a screen on top hides it).
  bool homeShows() => find.text('Before your first day').evaluate().isNotEmpty;

  group('the whole run', () {
    testWidgets('ID, bank letter, matric certificate, "Sent", Done', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      withMatric();
      await begin(tester);
      // The ID first, in the server's order; three bars, the first is done.
      expect(find.text('ID card'), findsOneWidget);
      expect(find.bySemanticsLabel('1 of 3'), findsOneWidget);
      expect(find.text('Skip'), findsNothing);
      expect(shots.highest, isFalse);
      await shoot(tester);
      expect(find.text('Can you read it?'), findsOneWidget);
      expect(find.bySemanticsLabel('1 of 3'), findsOneWidget);
      expect(find.text('Yes, next'), findsOneWidget);
      expect(homeShows(), isFalse);
      await yes(tester);

      expect(find.text('Bank letter'), findsOneWidget);
      expect(find.bySemanticsLabel('2 of 3'), findsOneWidget);
      expect(shots.highest, isTrue);
      expect(homeShows(), isFalse);
      await shoot(tester);
      await yes(tester);

      expect(find.text('Matric certificate'), findsOneWidget);
      expect(find.bySemanticsLabel('3 of 3'), findsOneWidget);
      expect(find.text('Skip'), findsOneWidget);
      await shoot(tester);
      // The last one says so.
      expect(find.text('Yes, send it'), findsOneWidget);
      await yes(tester);
      await wait(tester, () => key('run-sent').evaluate().isNotEmpty);

      expect(find.text('Sent'), findsOneWidget);
      expect(find.text('HR will check your documents.'), findsOneWidget);
      expect(
        [for (final l in server.linksAsked) l['documentType']],
        ['NATIONAL_ID', 'BANK_CONFIRMATION', 'MATRIC_CERTIFICATE'],
      );
      expect(
        [for (final l in server.linksAsked) l['fileName']],
        ['national-id.jpg', 'bank-letter.jpg', 'matric-certificate.jpg'],
      );
      expect(puts(), 3);
      expect(server.mostAtOnce, 1);
      await tap(tester, find.text('Done'));
      expect(homeShows(), isTrue);
      // The ID and the bank letter are with HR: nothing owed.
      expect(find.text("You're all set for today"), findsOneWidget);
      semantics.dispose();
    });

    testWidgets('Skip on the certificate: two uploads, then "Sent"', (
      tester,
    ) async {
      withMatric();
      await begin(tester);
      await shoot(tester);
      await yes(tester);
      await shoot(tester);
      await yes(tester);
      await tap(tester, find.text('Skip'));
      await wait(tester, () => key('run-sent').evaluate().isNotEmpty);
      expect(find.text('Sent'), findsOneWidget);
      expect(puts(), 2);
    });

    testWidgets('a required certificate has no Skip, and two bars are two', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      withMatric(required: true);
      await begin(tester);
      expect(find.bySemanticsLabel('1 of 3'), findsOneWidget);
      await shoot(tester);
      await yes(tester);
      await shoot(tester);
      await yes(tester);
      expect(find.text('Matric certificate'), findsOneWidget);
      expect(find.text('Skip'), findsNothing);
      semantics.dispose();
    });

    testWidgets('with two documents there are two bars', (tester) async {
      final semantics = tester.ensureSemantics();
      await begin(tester);
      expect(find.bySemanticsLabel('1 of 2'), findsOneWidget);
      semantics.dispose();
    });

    testWidgets('a PDF goes straight on, with no checking screen', (
      tester,
    ) async {
      await begin(tester);
      await shoot(tester);
      await yes(tester);
      files.next = ChosenFile(
        name: 'letter.pdf',
        bytes: Uint8List.fromList('%PDF-1.7 made up'.codeUnits),
      );
      await tap(tester, find.text('Choose a file'));
      await tap(tester, key('from-files'));
      expect(find.text('letter.pdf'), findsOneWidget);
      await yes(tester);
      expect(find.text('Light enough'), findsNothing);
      await wait(tester, () => key('run-sent').evaluate().isNotEmpty);
      expect(server.linksAsked.last['fileName'], 'bank-letter.pdf');
      expect(server.linksAsked.last['contentType'], 'application/pdf');
    });
  });

  group('which journey opens', () {
    testWidgets('the web sent the bank letter since: the ID alone', (
      tester,
    ) async {
      await start(tester);
      expect(find.text('Upload your documents'), findsOneWidget);
      server.bankOwed = false;
      await tap(tester, find.text('Take photo'));
      expect(find.text('ID card'), findsOneWidget);
      expect(key('run-bars'), findsNothing);
    });

    testWidgets('a sent-back ID goes first and alone', (tester) async {
      server
        ..idState = 'SENT_BACK'
        ..idFiles.add({'state': 'SENT_BACK', 'reason': 'Too dark.'});
      await begin(tester);
      expect(find.text('ID card'), findsOneWidget);
      expect(key('run-bars'), findsNothing);
    });

    testWidgets('a read that fails starts nothing', (tester) async {
      await start(tester);
      server.offline = true;
      await tap(tester, find.text('Take photo'));
      expect(find.text('ID card'), findsNothing);
      expect(
        find.text(
          "We can't connect right now. Check your connection and try again.",
        ),
        findsOneWidget,
      );
      await tester.pump(const Duration(seconds: 10));
    });

    testWidgets('two quick taps make one run', (tester) async {
      await start(tester);
      final before = server.calls.where((c) => c == 'GET /v1/me').length;
      await tester.tap(find.text('Take photo'));
      await tester.tap(find.text('Take photo'), warnIfMissed: false);
      await tester.pumpAndSettle();
      expect(server.calls.where((c) => c == 'GET /v1/me').length - before, 1);
      expect(find.text('ID card'), findsOneWidget);
    });

    testWidgets('the privacy notice comes first, once', (tester) async {
      server.consented = false;
      await begin(tester);
      expect(find.text('Before you upload'), findsWidgets);
      await tap(tester, key('agree'));
      await tap(tester, key('accept'));
      expect(find.text('ID card'), findsOneWidget);
      expect(key('run-bars'), findsOneWidget);
    });
  });

  group('a bad photo and leaving', () {
    testWidgets('a dark photo on the second document is not sent', (
      tester,
    ) async {
      await begin(tester);
      await shoot(tester);
      await yes(tester);
      shots.next = testPhoto(light: 0.2);
      await shoot(tester);
      await yes(tester);
      expect(find.text('Too dark'), findsOneWidget);
      expect(find.text('Move to better light and try again.'), findsOneWidget);
      expect(key('retake'), findsOneWidget);
      // Only the first has gone.
      expect(server.linksAsked.length, 1);
      // Closing the camera goes Home, the first kept.
      await tap(tester, key('retake'));
      expect(find.text('Bank letter'), findsOneWidget);
      await tap(tester, find.bySemanticsLabel('Close'));
      await wait(tester, () => homeShows());
      expect(homeShows(), isTrue);
      expect(find.text('Upload bank letter'), findsOneWidget);
      await wait(tester, () => puts() == 1);
      expect(puts(), 1);
    });

    testWidgets('Back on "Can you read it?" is the camera for the same one', (
      tester,
    ) async {
      await begin(tester);
      await shoot(tester);
      await tap(tester, key('back'));
      expect(find.text('Fit all four corners'), findsOneWidget);
      expect(find.text('ID card'), findsOneWidget);
    });

    testWidgets('closing at the second camera: the first is with HR', (
      tester,
    ) async {
      await begin(tester);
      await shoot(tester);
      await yes(tester);
      await tap(tester, find.bySemanticsLabel('Close'));
      await wait(tester, () => puts() == 1);
      // Home asks only for what is left, alone.
      expect(find.text('Upload bank letter'), findsOneWidget);
      await tap(tester, find.text('Take photo'));
      expect(find.text('Bank letter'), findsOneWidget);
      expect(key('run-bars'), findsNothing);
    });

    testWidgets('the ring and the card show it with HR at once', (
      tester,
    ) async {
      final hold = Completer<void>();
      server.holdStorage.add(hold);
      await begin(tester);
      await shoot(tester);
      await yes(tester);
      await tap(tester, find.bySemanticsLabel('Close'));
      // Still on its way: already with HR on Home.
      expect(puts(), 1);
      expect(find.text('Upload bank letter'), findsOneWidget);
      hold.complete();
      await wait(tester, () => server.storedAll.isNotEmpty);
      expect(server.storedAll.length, 1);
    });
  });

  group('when it does not go', () {
    testWidgets('no connection for all three: each tried twice, then names', (
      tester,
    ) async {
      withMatric();
      server.storageFaults = 99;
      await begin(tester);
      for (var i = 0; i < 3; i++) {
        await shoot(tester);
        await yes(tester);
      }
      await wait(tester, () => key('run-not-sent').evaluate().isNotEmpty);
      expect(key('run-not-sent'), findsOneWidget);
      expect(find.text('Sent'), findsNothing);
      expect(find.text('ID card'), findsOneWidget);
      expect(find.text('Bank letter'), findsOneWidget);
      expect(find.text('Matric certificate'), findsOneWidget);
      expect(
        find.text(
          "We can't connect right now. Check your connection and try again.",
        ),
        findsOneWidget,
      );
      // After the first "no connection" at the end the rest is not worked
      // through: the result shows at once.
      expect(puts(), inInclusiveRange(4, 6));
      // Try again sends only those, each once more.
      server.storageFaults = 0;
      await tap(tester, key('run-again'));
      await wait(tester, () => key('run-sent').evaluate().isNotEmpty);
      expect(find.text('Sent'), findsOneWidget);
      expect(server.storedAll.length, 3);
    });

    testWidgets('only the one that failed is sent again', (tester) async {
      await begin(tester);
      await shoot(tester);
      await yes(tester);
      await wait(tester, () => server.storedAll.length == 1);
      server.storageFaults = 99;
      await shoot(tester);
      await yes(tester);
      await wait(tester, () => key('run-not-sent').evaluate().isNotEmpty);
      // The ID is not named: it went.
      expect(find.text('ID card'), findsNothing);
      expect(find.text('Bank letter'), findsOneWidget);
      server.storageFaults = 0;
      await tap(tester, key('run-again'));
      await wait(tester, () => key('run-sent').evaluate().isNotEmpty);
      expect(server.storedAll.length, 2);
      expect(
        server.linksAsked.where((l) => l['documentType'] == 'NATIONAL_ID'),
        hasLength(1),
      );
    });

    testWidgets('the server refused: its own words, no "Try again"', (
      tester,
    ) async {
      server.fails['/v1/me/documents/upload-url'] = (
        400,
        'This file is too big.',
      );
      await begin(tester);
      await shoot(tester);
      await yes(tester);
      await shoot(tester);
      await yes(tester);
      await wait(tester, () => key('run-not-sent').evaluate().isNotEmpty);
      expect(find.text('This file is too big.'), findsWidgets);
      expect(key('run-again'), findsNothing);
      expect(find.text('Done'), findsOneWidget);
      await tap(tester, key('run-done'));
      // Not sent: Home asks for both again.
      await wait(tester, () => homeShows());
      expect(find.text('Upload your documents'), findsOneWidget);
    });

    testWidgets('no answer, and the list cannot be read: not sent blind', (
      tester,
    ) async {
      server
        ..arriveOnFault = true
        ..storageFaults = 1;
      await begin(tester);
      await shoot(tester);
      await yes(tester);
      await wait(tester, () => puts() == 1 && server.storageFaults == 0);
      // The ID did arrive, but the list cannot be read now.
      server.fails['/v1/me/documents'] = (500, 'x');
      await shoot(tester);
      await yes(tester);
      await wait(tester, () => key('run-not-sent').evaluate().isNotEmpty);
      int ids() => server.linksAsked
          .where((l) => l['documentType'] == 'NATIONAL_ID')
          .length;
      expect(ids(), 1);
      expect(find.text('ID card'), findsOneWidget);
      // "Try again" reads the list first: it is there, nothing goes twice.
      server.fails.clear();
      await tap(tester, key('run-again'));
      await wait(tester, () => key('run-sent').evaluate().isNotEmpty);
      expect(key('run-sent'), findsOneWidget);
      expect(ids(), 1);
    });

    testWidgets('no signal at all: after "Done" Home asks for both again', (
      tester,
    ) async {
      await begin(tester);
      // Home's own read fails too, as it does on a phone with no signal.
      server.offline = true;
      await shoot(tester);
      await yes(tester);
      await shoot(tester);
      await yes(tester);
      await wait(tester, () => key('run-not-sent').evaluate().isNotEmpty);
      await tap(tester, key('run-done'));
      expect(homeShows(), isTrue);
      expect(find.text('Upload your documents'), findsOneWidget);
      expect(find.text("You're all set for today"), findsNothing);
    });

    testWidgets('paused half way, and no read after it: never "all set"', (
      tester,
    ) async {
      final hold = Completer<void>();
      server.holdStorage.add(hold);
      await begin(tester);
      await shoot(tester);
      await yes(tester);
      await shoot(tester);
      await yes(tester);
      // The ID arrives; then the company is paused before the bank letter.
      server.fails['/v1/me/documents/upload-url'] = (403, 'Company paused');
      server.fails['/v1/me/documents'] = (500, 'x');
      hold.complete();
      await wait(tester, () => key('run-close').evaluate().isEmpty);
      await tester.pumpAndSettle();
      expect(find.byType(DocumentRunScreen), findsNothing);
      expect(puts(), 1);
      expect(find.text("You're all set for today"), findsNothing);
    });

    testWidgets('a file that arrived but was not answered is sent once', (
      tester,
    ) async {
      server
        ..idState = 'ACCEPTED'
        ..arriveOnFault = true
        ..storageFaults = 1;
      withMatric(required: true);
      await begin(tester);
      await shoot(tester);
      await yes(tester);
      await shoot(tester);
      await yes(tester);
      await wait(tester, () => key('run-sent').evaluate().isNotEmpty);
      expect(find.text('Sent'), findsOneWidget);
      // The bank letter was put once (and lost its answer), not twice.
      expect(
        server.linksAsked.where(
          (l) => l['documentType'] == 'BANK_CONFIRMATION',
        ),
        hasLength(1),
      );
    });

    testWidgets('"Sending" can be closed: Home, and the documents go on', (
      tester,
    ) async {
      final hold = Completer<void>();
      server.holdStorage.add(hold);
      await begin(tester);
      await shoot(tester);
      await yes(tester);
      await shoot(tester);
      await yes(tester);
      await wait(tester, () => key('run-close').evaluate().isNotEmpty);
      expect(find.text('Sending'), findsOneWidget);
      await tap(tester, key('run-close'));
      expect(homeShows(), isTrue);
      hold.complete();
      await wait(tester, () => server.storedAll.length == 2);
      expect(server.storedAll.length, 2);
    });
  });

  group('the session', () {
    testWidgets('signed out between the link and the file: no file', (
      tester,
    ) async {
      final hold = Completer<void>();
      server.holdLink.add(hold);
      await begin(tester);
      await shoot(tester);
      await yes(tester);
      expect(find.text('Bank letter'), findsOneWidget);
      await auth.signOut();
      await tester.pumpAndSettle();
      hold.complete();
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 300)),
      );
      await tester.pump();
      expect(puts(), 0);
      expect(find.text('Bank letter'), findsNothing);
      expect(find.text('Sign in'), findsWidgets);
    });

    testWidgets('signed out with two waiting: no later call is made', (
      tester,
    ) async {
      final hold = Completer<void>();
      server.holdStorage.add(hold);
      await begin(tester);
      await shoot(tester);
      await yes(tester);
      await shoot(tester);
      await yes(tester);
      final links = server.linksAsked.length;
      await auth.signOut();
      await tester.pumpAndSettle();
      hold.complete();
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 300)),
      );
      await tester.pump();
      // The one already on its way finishes; nothing new starts.
      expect(server.linksAsked.length, links);
      expect(puts(), 1);
    });
  });

  group('one document on its own (S-4)', () {
    testWidgets('one document alone: signed out between the link and the file, no file', (
      tester,
    ) async {
      server.bankOwed = false;
      final hold = Completer<void>();
      server.holdLink.add(hold);
      await start(tester);
      await tap(tester, find.text('Take photo'));
      await shoot(tester);
      await tester.runAsync(() async {
        await tester.tap(key('send-id'));
        await Future<void>.delayed(const Duration(milliseconds: 400));
      });
      await tester.pump();
      await auth.signOut();
      await tester.pumpAndSettle();
      hold.complete();
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 300)),
      );
      await tester.pump();
      expect(server.linksAsked.length, 1);
      expect(puts(), 0);
    });
  });

  group('the queue on its own', () {
    late DocumentQueue queue;
    late int paused;
    final sent = <UploadJob>[];
    final failed = <UploadJob>[];
    var who = 'a';

    UploadJob job(String type, {int before = 0, String? by}) => UploadJob(
      type: type,
      bytes: Uint8List.fromList([1, 2, 3]),
      pdf: false,
      before: before,
      who: by ?? who,
      epoch: queue.epoch,
      remember: () {},
      forget: () {},
    );

    setUp(() {
      paused = 0;
      sent.clear();
      failed.clear();
      who = 'a';
      queue = DocumentQueue(
        api: server.api,
        stillMine: (w) => w == who,
        filesOf: (t) async => (await server.api.load()).of(t)?.files,
        onPaused: () => paused++,
        onSent: sent.add,
        onFailed: failed.add,
      );
      addTearDown(queue.dispose);
    });

    Future<void> idle() async {
      for (var i = 0; i < 200 && queue.busy; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 10));
      }
    }

    test('one at a time, in order, and the photo is let go after', () async {
      final a = job(idType);
      final b = job(bankType);
      queue
        ..add(a)
        ..add(b);
      await idle();
      expect(
        [for (final l in server.linksAsked) l['documentType']],
        [idType, bankType],
      );
      expect(server.mostAtOnce, 1);
      expect(a.bytes, isNull);
      expect(b.bytes, isNull);
      expect(sent, [a, b]);
    });

    test('a failed one waits and goes again when the next one goes', () async {
      server.storageFaults = 1;
      final a = job(idType);
      queue.add(a);
      await idle();
      expect(a.state, JobState.retryLater);
      expect(puts(), 1);
      queue.add(job(bankType));
      await idle();
      expect(a.state, JobState.sent);
      expect(puts(), 3);
    });

    test('at the end: one more try, then the result at once', () async {
      server.storageFaults = 99;
      final jobs = [job(idType), job(bankType), job(matricType)];
      queue.add(jobs[0]);
      await idle();
      queue.add(jobs[1]);
      await idle();
      queue
        ..add(jobs[2])
        ..finish();
      await idle();
      expect(jobs.map((j) => j.state), everyElement(JobState.failed));
      expect(failed.length, 3);
      // Not every one was tried twice: after the first "no connection" at the
      // end, the rest is not worked through.
      expect(puts(), lessThan(6));
      // A failed photo is let go when nobody can try again.
      expect(jobs.every((j) => j.bytes == null), isTrue);
    });

    test('a refused file is never tried again', () async {
      server.fails['/v1/me/documents/upload-url'] = (400, 'No.');
      final a = job(idType);
      queue.add(a);
      await idle();
      expect(a.state, JobState.failed);
      expect(a.refused, isTrue);
      expect(a.words, 'No.');
      expect(a.attempts, 1);
    });

    test('a paused company drops everything and says so once', () async {
      server.fails['/v1/me/documents/upload-url'] = (403, 'Company paused');
      queue
        ..add(job(idType))
        ..add(job(bankType));
      await idle();
      expect(paused, 1);
      expect(queue.jobs, isEmpty);
    });

    test('another person signed in: no call carries their token', () async {
      final hold = Completer<void>();
      server.holdLink.add(hold);
      final a = job(idType);
      queue
        ..add(a)
        ..add(job(bankType));
      await Future<void>.delayed(const Duration(milliseconds: 50));
      who = 'b';
      hold.complete();
      await idle();
      // The link for the first was asked before the change; the file and the
      // second document never went.
      expect(puts(), 0);
      expect(server.linksAsked.length, 1);
      expect(queue.jobs, isEmpty);
    });

    test('clearing drops every photo', () async {
      final hold = Completer<void>();
      server.holdLink.add(hold);
      final a = job(idType);
      queue.add(a);
      await Future<void>.delayed(const Duration(milliseconds: 20));
      queue.clear();
      expect(a.bytes, isNull);
      hold.complete();
      await Future<void>.delayed(const Duration(milliseconds: 50));
      expect(puts(), 0);
    });
  });
}
