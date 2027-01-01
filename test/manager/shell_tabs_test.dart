import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:phone_parts/phone_parts.dart';

import '../ui_test.dart' show open, shell;

/// NH-554 step A, A-3 and AC-11: the chosen tab is kept by its id, and the
/// bar looks right with two, three and four tabs.
void main() {
  ShellTab tab(String id) => ShellTab(
    id: id,
    tab: AppTab(label: id, icon: AppIcons.house),
    builder: (_, open) => Column(
      children: [
        Text('$id screen'),
        GestureDetector(
          key: Key('to-$id'),
          onTap: () => open('me'),
          child: const Text('go'),
        ),
      ],
    ),
  );

  testWidgets('the chosen tab stays the same one when another comes or goes', (
    tester,
  ) async {
    var ids = ['Home', 'me', 'Help'];
    late StateSetter change;
    await open(
      tester,
      home: StatefulBuilder(
        builder: (context, set) {
          change = set;
          return AppShell(tabs: [for (final id in ids) tab(id)]);
        },
      ),
    );
    await tester.tap(find.text('me').last);
    await tester.pumpAndSettle();
    expect(find.text('me screen'), findsOneWidget);
    // Search arrives before it: Me is still Me, though its place moved.
    change(() => ids = ['Home', 'Search', 'me', 'Help']);
    await tester.pumpAndSettle();
    expect(find.text('me screen'), findsOneWidget);
    // Help goes: still Me.
    change(() => ids = ['Home', 'Search', 'me']);
    await tester.pumpAndSettle();
    expect(find.text('me screen'), findsOneWidget);
  });

  testWidgets('the open tab going sends the person to Home, with no error', (
    tester,
  ) async {
    var ids = ['Home', 'me', 'Help'];
    late StateSetter change;
    await open(
      tester,
      home: StatefulBuilder(
        builder: (context, set) {
          change = set;
          return AppShell(tabs: [for (final id in ids) tab(id)]);
        },
      ),
    );
    await tester.tap(find.text('Help').last);
    await tester.pumpAndSettle();
    expect(find.text('Help screen'), findsOneWidget);
    change(() => ids = ['Home', 'me']);
    await tester.pumpAndSettle();
    expect(find.text('Home screen'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a tab is opened by its id, and an unknown id does nothing', (
    tester,
  ) async {
    final controller = ShellController();
    await open(
      tester,
      home: AppShell(controller: controller, tabs: [tab('Home'), tab('me')]),
    );
    controller.open('me');
    await tester.pumpAndSettle();
    expect(find.text('me screen'), findsOneWidget);
    controller.open('Help');
    await tester.pumpAndSettle();
    expect(find.text('me screen'), findsOneWidget);
    controller.open('Home');
    await tester.pumpAndSettle();
    expect(find.text('Home screen'), findsOneWidget);
  });

  for (final count in [2, 3, 4]) {
    for (final width in [320.0, 430.0]) {
      for (final dark in [false, true]) {
        testWidgets(
          '$count tabs at $width wide, ${dark ? 'dark' : 'light'}, large text',
          (tester) async {
            await open(
              tester,
              home: shell(count: count),
              size: Size(width, 844),
              brightness: dark ? Brightness.dark : Brightness.light,
              textScale: 2,
            );
            expect(tester.takeException(), isNull);
            for (final t in ['Home', 'Me', 'Help', 'More'].take(count)) {
              expect(find.text(t), findsWidgets);
            }
            await tester.tap(find.text('Me').last);
            await tester.pumpAndSettle();
            expect(find.text('Me screen'), findsOneWidget);
            expect(tester.takeException(), isNull);
          },
        );
      }
    }
  }
}
