import 'package:material_ui/material_ui.dart';

import 'motion.dart';
import 'parts.dart';
import 'tab_bar.dart';
import 'theme.dart';

const appTabs = [
  AppTab(label: 'Home', icon: Icons.home_outlined, activeIcon: Icons.home),
  AppTab(label: 'Me', icon: Icons.person_outline, activeIcon: Icons.person),
  AppTab(label: 'Help', icon: Icons.help_outline, activeIcon: Icons.help),
];

/// The frame every signed-in screen sits in: the screen, and the bottom tabs.
/// Opens on an empty Home. Later cards fill the tabs.
class AppShell extends StatefulWidget {
  const AppShell({super.key});

  @override
  State<AppShell> createState() => _AppShellState();
}

class _AppShellState extends State<AppShell> {
  int _index = 0;

  @override
  Widget build(BuildContext context) {
    final cupertino = context.isCupertinoLook;
    final pages = <Widget>[
      const _HomeTab(),
      const AppPage(
        title: 'Me',
        children: [_Empty('Your details will be here.')],
      ),
      const AppPage(
        title: 'Help',
        children: [_Empty('Ask HR a question here.')],
      ),
    ];
    final body = AnimatedSwitcher(
      duration: Motion.of(context, const Duration(milliseconds: 250)),
      child: KeyedSubtree(key: ValueKey(_index), child: pages[_index]),
    );
    final bar = AppTabBar(
      tabs: appTabs,
      index: _index,
      onChanged: (i) => setState(() => _index = i),
    );
    return Scaffold(
      backgroundColor: context.colors.background,
      resizeToAvoidBottomInset: false,
      // Android: a normal bar under the screen.
      bottomNavigationBar: cupertino ? null : bar,
      // iPhone: the bar floats over the bottom of the screen.
      body: Stack(
        children: [
          Positioned.fill(child: body),
          if (cupertino) Positioned(left: 0, right: 0, bottom: 0, child: bar),
        ],
      ),
    );
  }
}

class _HomeTab extends StatelessWidget {
  const _HomeTab();

  @override
  Widget build(BuildContext context) {
    return AppPage(
      title: 'Home',
      children: [
        NowCard(
          title: 'Nothing to do now',
          buttonLabel: 'Ask HR',
          icon: Icons.check_circle_outline,
          onPressed: () => showAppSheet<void>(
            context,
            builder: (ctx) => Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Ask HR', style: AppText.heading(ctx)),
                const SizedBox(height: 8),
                Text('This is coming soon.', style: AppText.body(ctx)),
                const SizedBox(height: 18),
                BigButton(
                  label: 'Close',
                  style: BigButtonStyle.quiet,
                  onPressed: () => Navigator.of(ctx).pop(),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _Empty extends StatelessWidget {
  const _Empty(this.text);

  final String text;

  @override
  Widget build(BuildContext context) =>
      Text(text, style: AppText.small(context));
}
