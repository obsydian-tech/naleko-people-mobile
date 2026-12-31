import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'motion.dart';
import 'parts.dart';
import 'theme.dart';

/// Tab names stop growing past this size so three tabs always fit; the rest
/// of the app follows the phone's text size without a cap.
const tabLabelMaxScale = 1.3;

class AppTab {
  const AppTab({required this.label, required this.icon, this.activeIcon});

  final String label;
  final IconData icon;
  final IconData? activeIcon;
}

/// The bottom menu. Floating frosted pill on iPhone, full-width bar with a
/// pill behind the active icon on Android. Three tabs, no hamburger menu.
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

  static const _itemWidth = 92.0;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final bottom = MediaQuery.paddingOf(context).bottom;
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
                  left: index * _itemWidth,
                  top: 0,
                  bottom: 0,
                  width: _itemWidth,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: c.fill,
                      borderRadius: BorderRadius.circular(99),
                    ),
                  ),
                ),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    for (var i = 0; i < tabs.length; i++)
                      ConstrainedBox(
                        constraints: const BoxConstraints(
                          minWidth: _itemWidth,
                          maxWidth: _itemWidth,
                          minHeight: 54,
                        ),
                        child: Pressable(
                          haptic: false,
                          semanticLabel: tabs[i].label,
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
    final color = active ? c.accentInk : c.subtle;
    return MediaQuery.withClampedTextScaling(
      maxScaleFactor: tabLabelMaxScale,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(
            active ? (tab.activeIcon ?? tab.icon) : tab.icon,
            color: color,
            size: 24,
          ),
          const SizedBox(height: 2),
          Text(
            tab.label,
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w600,
              color: color,
            ),
          ),
        ],
      ),
    );
  }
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
                            decoration: BoxDecoration(
                              color: i == index
                                  ? c.accent.withValues(alpha: 0.22)
                                  : const Color(0x00000000),
                              borderRadius: BorderRadius.circular(99),
                            ),
                            child: Icon(
                              i == index
                                  ? (tabs[i].activeIcon ?? tabs[i].icon)
                                  : tabs[i].icon,
                              size: 24,
                              color: i == index ? c.ink : c.subtle,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            tabs[i].label,
                            style: TextStyle(
                              fontSize: 12,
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
