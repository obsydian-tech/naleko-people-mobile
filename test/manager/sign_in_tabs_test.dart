import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:people_mobile/auth/auth_controller.dart';
import 'package:people_mobile/auth/rights.dart';
import 'package:people_mobile/auth/session_store.dart';
import 'package:people_mobile/auth/auth_words.dart';

import '../auth/fakes.dart';
import 'stand_in.dart';

/// NH-554 step A, AC-1 and AC-2: who gets in, which tabs they see, and which
/// calls leave the phone for them.
void main() {
  group('AC-1 who gets in', () {
    AuthController make(List<String> groups, {String? tenant = 'ten_a'}) =>
        AuthController(
          gateway: FakeGateway(
            fakeIdToken(
              groups: groups,
              tenantId: tenant,
              expires: DateTime.now().add(const Duration(hours: 1)),
            ),
          ),
          store: MemorySessionStore(),
          lock: FakeLock(),
        );

    for (final groups in [
      ['employee'],
      ['manager'],
      ['admin'],
      ['hr_staff'],
      ['employee', 'manager'],
      ['employee', 'admin'],
      ['employee', 'manager', 'admin'],
      ['admin', 'manager'],
      ['employee', 'perm-approve-offers'],
      ['hr_staff', 'manager'],
      ['hr_staff', 'admin'],
    ]) {
      test('$groups is let in', () async {
        final auth = make(groups);
        await auth.signIn('a@example.com', 'pw');
        expect(auth.status, AuthStatus.signedIn);
      });
    }

    for (final groups in [
      ['guest'],
      ['perm-approve-offers'],
      ['perm-recruitment'],
      ['Manager'],
      ['EMPLOYEE'],
      ['old_group'],
      <String>[],
    ]) {
      test('$groups is refused with today\'s words', () async {
        final auth = make(groups);
        await auth.signIn('a@example.com', 'pw');
        expect(auth.status, AuthStatus.signedOut);
        expect(auth.problem, SignInProblem.noAccess);
      });
    }

    test('no company is refused with today\'s words', () async {
      final auth = make(['manager'], tenant: null);
      await auth.signIn('a@example.com', 'pw');
      expect(auth.problem, SignInProblem.noAccess);
    });

    test('rights come from the exact group names only', () {
      final r = Rights.fromGroups(['hr_staff', 'perm-recruitment']);
      expect(r.isHr && r.isRecruiter, isTrue);
      // Recruiter needs HR as well as the tick.
      expect(
        Rights.fromGroups(['manager', 'perm-recruitment']).isRecruiter,
        isFalse,
      );
      expect(Rights.fromGroups(['Manager']).isManager, isFalse);
      expect(Rights.fromGroups(['perm-approve-offers']).hasRole, isFalse);
      expect(
        Rights.fromGroups(['perm-approve-offers']).canApproveOffers,
        isTrue,
      );
    });
  });

  group('AC-1 tabs', () {
    /// Tab names for each person. Help is open unless said otherwise.
    Future<Set<String>> tabsOf(
      WidgetTester tester,
      List<String> groups, {
      int help = 200,
    }) async {
      final server = StandIn()..helpStatus = help;
      final h = Harness(tester, server);
      await h.start(groups);
      return {
        for (final t in ['Home', 'Search', 'Batsi', 'Me', 'Help'])
          if (find.text(t).evaluate().isNotEmpty) t,
      };
    }

    testWidgets('HR keeps today\'s four, with other roles too', (tester) async {
      final four = {'Home', 'Search', 'Batsi', 'Me'};
      expect(await tabsOf(tester, ['hr_staff']), four);
      expect(await tabsOf(tester, ['hr_staff', 'manager', 'admin']), four);
    });

    testWidgets('an employee alone: Home, Me, Help', (tester) async {
      expect(await tabsOf(tester, ['employee']), {'Home', 'Me', 'Help'});
    });

    testWidgets('a manager alone: Home, Me, Help (Search is step B)', (
      tester,
    ) async {
      expect(await tabsOf(tester, ['manager']), {'Home', 'Me', 'Help'});
    });

    testWidgets('an admin alone: Home and Me, and no Help', (tester) async {
      expect(await tabsOf(tester, ['admin']), {'Home', 'Me'});
    });

    testWidgets('employee and admin: Home, Me, Help', (tester) async {
      expect(await tabsOf(tester, ['employee', 'admin']), {
        'Home',
        'Me',
        'Help',
      });
    });

    testWidgets('admin and manager: Home, Me, Help', (tester) async {
      expect(await tabsOf(tester, ['admin', 'manager']), {
        'Home',
        'Me',
        'Help',
      });
    });

    testWidgets('an approver with no other role gets no extra tab', (
      tester,
    ) async {
      expect(await tabsOf(tester, ['employee', 'perm-approve-offers']), {
        'Home',
        'Me',
        'Help',
      });
    });

    testWidgets('a manager whose help desk says NO_RECORD has no Help tab', (
      tester,
    ) async {
      expect(await tabsOf(tester, ['manager'], help: 403), {'Home', 'Me'});
    });
  });

  group('AC-2 the calls that leave the phone', () {
    /// Each person goes through start, every tab and back to the app.
    Future<List<String>> callsOf(
      WidgetTester tester,
      List<String> groups,
    ) async {
      final server = StandIn();
      final h = Harness(tester, server);
      await h.start(groups);
      for (final tab in ['Me', 'Home']) {
        if (find.text(tab).evaluate().isNotEmpty) {
          await tester.tap(find.text(tab).last);
          await tester.pumpAndSettle();
        }
      }
      if (find.text('Help').evaluate().isNotEmpty) {
        await tester.tap(find.text('Help').last);
        await tester.pumpAndSettle();
        await tester.tap(find.text('Home').last);
        await tester.pumpAndSettle();
      }
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();
      return server.calls;
    }

    /// Calls a person who is not HR may make. The last route of each row is
    /// only for the roles named.
    bool allowed(String call, Rights r) {
      final parts = call.split(' ');
      final host = parts[0];
      final path = parts[2].split('?').first;
      if (path == '/v1/company' || path == '/v1/company/modules') return true;
      if (path == '/v1/me' || path.startsWith('/v1/me/')) return r.isEmployee;
      if (path.startsWith('/v1/help-desk')) return r.isEmployee || r.isManager;
      if (host == talentHost) {
        if (path == '/v1/feedback-due' || path == '/v1/candidates') {
          return r.isManager;
        }
        if (path == '/v1/offers') return r.canApproveOffers;
        return false;
      }
      if (path == '/v1/people/requests') return r.isAdmin;
      return false;
    }

    for (final groups in [
      ['employee'],
      ['manager'],
      ['admin'],
      ['employee', 'manager'],
      ['employee', 'admin'],
      ['employee', 'manager', 'admin'],
      ['admin', 'manager'],
      ['employee', 'perm-approve-offers'],
    ]) {
      testWidgets('$groups: only calls R-4 allows', (tester) async {
        final calls = await callsOf(tester, groups);
        final r = Rights.fromGroups(groups);
        expect([
          for (final c in calls)
            if (!allowed(c, r)) c,
        ], isEmpty);
        // Never the HR-only routes.
        expect(calls.where((c) => c.contains('/v1/phone/')), isEmpty);
        expect(calls.where((c) => c.contains('/v1/people/p-')), isEmpty);
      });
    }

    testWidgets('a manager alone makes no employee call, an admin alone no '
        'recruitment or help call', (tester) async {
      final manager = await callsOf(tester, ['manager']);
      expect(manager.where((c) => c.contains('/v1/me')), isEmpty);
      final admin = await callsOf(tester, ['admin']);
      expect(admin.where((c) => c.contains(talentHost)), isEmpty);
      expect(admin.where((c) => c.contains('/v1/help-desk')), isEmpty);
      expect(admin.where((c) => c.contains('/v1/me')), isEmpty);
    });
  });
}
