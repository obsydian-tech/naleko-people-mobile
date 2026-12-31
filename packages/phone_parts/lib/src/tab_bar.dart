import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'motion.dart';
import 'parts.dart';
import 'theme.dart';

/// Tab names stop growing past this size so three tabs always fit; the rest
/// of the app follows the phone's text size without a cap.
const tabLabelMaxScale = 1.3;

class AppTab {
  const AppTab({required this.label, required this.icon});

  final String label;
  final IconData icon;
}

/// The bottom menu. Floating frosted pill on iPhone, full-width bar with a
/// pill behind the active icon on Android. Three or four tabs, no hamburger menu.
class AppTabBar extends StatelessWidget {
  const AppTabBar({
    super.key,
    required this.tabs,
    required this.index,
    required this.onChanged,
  });

  final List<AppTab> tabs;
  final int index;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    return context.isCupertinoLook
        ? _FloatingBar(tabs: tabs, index: index, onChanged: onChanged)
        : _AndroidBar(tabs: tabs, index: index, onChanged: onChanged);
  }
}

void _select(int i, int current, ValueChanged<int> onChanged) {
  if (i == current) return;
  HapticFeedback.selectionClick();
  onChanged(i);
}

class _FloatingBar extends StatelessWidget {
  const _FloatingBar({
    required this.tabs,
    required this.index,
    required this.onChanged,
  });

  final List<AppTab> tabs;
  final int index;
  final ValueChanged<int> onChanged;

  static const _gap = 4.0;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final bottom = MediaQuery.paddingOf(context).bottom;
    // Narrow phones: the tabs share what there is.
    final room =
        (MediaQuery.sizeOf(context).width - 30 - _gap * (tabs.length - 1)) /
        tabs.length;
    final width = math.min(tabs.length > 3 ? 80.0 : 92.0, room);
    return Padding(
      padding: EdgeInsets.only(bottom: bottom + 10),
      child: Align(
        alignment: Alignment.bottomCenter,
        heightFactor: 1,
        child: Glass(
          child: Padding(
            padding: const EdgeInsets.all(5),
            child: Stack(
              children: [
                AnimatedPositioned(
                  duration: Motion.of(
                    context,
                    const Duration(milliseconds: 450),
                  ),
                  curve: Motion.spring,
                  left: index * (width + _gap),
                  top: 0,
                  bottom: 0,
                  width: width,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: c.fill,
                      borderRadius: BorderRadius.circular(99),
                    ),
                  ),
                ),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  spacing: _gap,
                  children: [
                    for (var i = 0; i < tabs.length; i++)
                      ConstrainedBox(
                        constraints: BoxConstraints(
                          minWidth: width,
                          maxWidth: width,
                          minHeight: 54,
                        ),
                        child: Pressable(
                          haptic: false,
                          semanticLabel: tabs[i].label,
                          selected: i == index,
                          radius: 99,
                          onTap: () => _select(i, index, onChanged),
                          child: _Item(tab: tabs[i], active: i == index),
                        ),
                      ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _Item extends StatelessWidget {
  const _Item({required this.tab, required this.active});

  final AppTab tab;
  final bool active;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final color = active ? c.accentWords : c.subtle;
    return MediaQuery.withClampedTextScaling(
      maxScaleFactor: tabLabelMaxScale,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          _Hop(
            active: active,
            child: Icon(tab.icon, color: color, size: 22),
          ),
          const SizedBox(height: 2),
          Text(
            tab.label,
            style: TextStyle(
              fontSize: 11,
              letterSpacing: 0,
              fontWeight: FontWeight.w600,
              color: color,
            ),
          ),
        ],
      ),
    );
  }
}

/// The chosen tab's icon hops once.
class _Hop extends StatefulWidget {
  const _Hop({required this.active, required this.child});

  final bool active;
  final Widget child;

  @override
  State<_Hop> createState() => _HopState();
}

class _HopState extends State<_Hop> with SingleTickerProviderStateMixin {
  late final _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 500),
  );

  @override
  void didUpdateWidget(_Hop old) {
    super.didUpdateWidget(old);
    if (widget.active && !old.active && !Motion.reduced(context)) {
      _controller.forward(from: 0);
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: _controller,
    builder: (context, child) {
      final t = _controller.value;
      // Up for the first 40%, then back.
      final up = t < 0.4
          ? Motion.spring.transform(t / 0.4)
          : 1 - Motion.spring.transform((t - 0.4) / 0.6);
      return Transform.translate(
        offset: Offset(0, -4 * up),
        child: Transform.scale(scale: 1 + 0.15 * up, child: child),
      );
    },
    child: widget.child,
  );
}

class _AndroidBar extends StatelessWidget {
  const _AndroidBar({
    required this.tabs,
    required this.index,
    required this.onChanged,
  });

  final List<AppTab> tabs;
  final int index;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final bottom = MediaQuery.paddingOf(context).bottom;
    return MediaQuery.withClampedTextScaling(
      maxScaleFactor: tabLabelMaxScale,
      child: ColoredBox(
        color: c.card,
        child: Padding(
          padding: EdgeInsets.fromLTRB(8, 10, 8, bottom + 12),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceAround,
            children: [
              for (var i = 0; i < tabs.length; i++)
                Expanded(
                  child: Pressable(
                    haptic: false,
                    semanticLabel: tabs[i].label,
                    selected: i == index,
                    radius: 26,
                    onTap: () => _select(i, index, onChanged),
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(minHeight: 52),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          AnimatedContainer(
                            duration: Motion.of(
                              context,
                              const Duration(milliseconds: 250),
                            ),
                            width: i == index ? 68 : 60,
                            height: 30,
                            alignment: Alignment.center,
                            decoration: BoxDecoration(
                              color: i == index
                                  ? c.accent.withValues(alpha: 0.22)
                                  : const Color(0x00000000),
                              borderRadius: BorderRadius.circular(99),
                            ),
                            child: Icon(
                              tabs[i].icon,
                              size: 22,
                              color: i == index ? c.ink : c.subtle,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            tabs[i].label,
                            style: TextStyle(
                              fontSize: 12,
                              letterSpacing: 0,
                              fontWeight: FontWeight.w500,
                              color: i == index ? c.ink : c.subtle,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
