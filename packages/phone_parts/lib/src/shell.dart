import 'package:material_ui/material_ui.dart';

import 'motion.dart';
import 'tab_bar.dart';
import 'theme.dart';

/// One tab and the screen it opens. [id] names the tab for good: a tab is
/// chosen and opened by it, never by its place, because tabs come and go
/// (Help closing, Search arriving). [open] goes to another tab by its id.
class ShellTab {
  const ShellTab({
    required this.id,
    required this.tab,
    required this.builder,
    this.onSelect,
  });

  final String id;

  /// When given, choosing this tab runs it and the shell stays where it was:
  /// for a tab that opens a full screen of its own, such as Batsi (NH-547).
  final VoidCallback? onSelect;
  final AppTab tab;
  final Widget Function(BuildContext context, ValueChanged<String> open)
  builder;
}

/// Lets something outside the shell choose a tab (an alert that opens Home, or
/// later the Help tab).
class ShellController {
  ValueChanged<String>? _open;

  /// Goes to the tab with this [id]; nothing happens before the shell is built
  /// or when no such tab is there.
  void open(String id) => _open?.call(id);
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
  /// The chosen tab, kept by its id. When it has gone the first one shows.
  String? _id;

  int get _index {
    final at = widget.tabs.indexWhere((t) => t.id == _id);
    return at < 0 ? 0 : at;
  }

  void _open(String id) {
    final at = widget.tabs.indexWhere((t) => t.id == id);
    if (at < 0) return;
    final select = widget.tabs[at].onSelect;
    if (select != null) {
      select();
      return;
    }
    setState(() => _id = id);
  }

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
    final index = _index;
    if (_id != null && widget.tabs[index].id != _id) _id = null;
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
        key: ValueKey(widget.tabs[index].id),
        child: widget.tabs[index].builder(context, _open),
      ),
    );
    final bar = AppTabBar(
      tabs: [for (final t in widget.tabs) t.tab],
      index: index,
      onChanged: (i) => _open(widget.tabs[i].id),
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
