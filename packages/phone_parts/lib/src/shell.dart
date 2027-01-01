import 'package:material_ui/material_ui.dart';

import 'motion.dart';
import 'tab_bar.dart';
import 'theme.dart';

/// One tab and the screen it opens. [open] goes to another tab by its place.
class ShellTab {
  const ShellTab({required this.tab, required this.builder});

  final AppTab tab;
  final Widget Function(BuildContext context, ValueChanged<int> open) builder;
}

/// Lets something outside the shell choose a tab (an alert that opens Home, or
/// later the Help tab).
class ShellController {
  ValueChanged<int>? _open;

  /// Goes to the tab at [index]; nothing happens before the shell is built.
  void open(int index) => _open?.call(index);
}

/// The frame every signed-in screen sits in: the screen, and the bottom tabs.
class AppShell extends StatefulWidget {
  const AppShell({super.key, required this.tabs, this.controller});

  final List<ShellTab> tabs;

  /// Only set by a screen that must choose a tab from outside.
  final ShellController? controller;

  @override
  State<AppShell> createState() => _AppShellState();
}

class _AppShellState extends State<AppShell> {
  int _index = 0;

  void _open(int i) => setState(() => _index = i);

  @override
  void initState() {
    super.initState();
    widget.controller?._open = _open;
  }

  @override
  void didUpdateWidget(AppShell old) {
    super.didUpdateWidget(old);
    if (old.controller != widget.controller) {
      if (old.controller?._open == _open) old.controller?._open = null;
      widget.controller?._open = _open;
    }
  }

  @override
  void dispose() {
    if (widget.controller?._open == _open) widget.controller?._open = null;
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // A tab that has gone (Help, when the company has not opened it) sends
    // the person to the first one.
    if (_index >= widget.tabs.length) _index = 0;
    final cupertino = context.isCupertinoLook;
    final body = AnimatedSwitcher(
      duration: Motion.of(context, const Duration(milliseconds: 250)),
      transitionBuilder: (child, animation) => FadeTransition(
        opacity: animation,
        child: ScaleTransition(
          scale: Tween(begin: 0.985, end: 1.0).animate(animation),
          child: child,
        ),
      ),
      child: KeyedSubtree(
        key: ValueKey(_index),
        child: widget.tabs[_index].builder(context, _open),
      ),
    );
    final bar = AppTabBar(
      tabs: [for (final t in widget.tabs) t.tab],
      index: _index,
      onChanged: _open,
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
