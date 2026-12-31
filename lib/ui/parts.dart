import 'dart:ui';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'motion.dart';
import 'theme.dart';

/// Anything tappable: presses in on touch, small tap feedback, no movement
/// when reduced motion is on. Min tap size 44.
class Pressable extends StatefulWidget {
  const Pressable({
    super.key,
    required this.child,
    required this.onTap,
    this.semanticLabel,
    this.haptic = true,
  });

  final Widget child;
  final VoidCallback? onTap;
  final String? semanticLabel;
  final bool haptic;

  @override
  State<Pressable> createState() => _PressableState();
}

class _PressableState extends State<Pressable> {
  bool _down = false;

  void _set(bool v) {
    if (widget.onTap == null) return;
    setState(() => _down = v);
  }

  @override
  Widget build(BuildContext context) {
    final scale = (_down && !Motion.reduced(context)) ? 0.95 : 1.0;
    return Semantics(
      button: true,
      enabled: widget.onTap != null,
      label: widget.semanticLabel,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapDown: (_) => _set(true),
        onTapCancel: () => _set(false),
        onTapUp: (_) => _set(false),
        onTap: widget.onTap == null
            ? null
            : () {
                if (widget.haptic) HapticFeedback.selectionClick();
                widget.onTap!();
              },
        child: AnimatedScale(
          scale: scale,
          duration: Motion.of(
            context,
            Duration(milliseconds: _down ? 80 : 250),
          ),
          curve: Motion.spring,
          child: widget.child,
        ),
      ),
    );
  }
}

enum BigButtonStyle { primary, quiet, onAccent }

/// The big button: one per screen, the most important action.
/// Pill on Android, rounded rectangle on iPhone.
class BigButton extends StatelessWidget {
  const BigButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon,
    this.style = BigButtonStyle.primary,
  });

  final String label;
  final VoidCallback? onPressed;
  final IconData? icon;
  final BigButtonStyle style;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final (bg, fg) = switch (style) {
      BigButtonStyle.primary => (c.accent, c.onAccent),
      BigButtonStyle.quiet => (c.fill, c.ink),
      BigButtonStyle.onAccent => (
        const Color(0xFFFFFFFF),
        const Color(0xFF16132B),
      ),
    };
    final radius = context.isCupertinoLook ? 16.0 : 28.0;
    return Opacity(
      opacity: onPressed == null ? 0.4 : 1,
      child: Pressable(
        onTap: onPressed,
        child: Container(
          constraints: const BoxConstraints(minHeight: 56),
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
          decoration: BoxDecoration(
            color: bg,
            borderRadius: BorderRadius.circular(radius),
          ),
          alignment: Alignment.center,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (icon != null) ...[
                Icon(icon, color: fg, size: 22),
                const SizedBox(width: 10),
              ],
              Flexible(
                child: Text(
                  label,
                  textAlign: TextAlign.center,
                  style: AppText.label(context).copyWith(color: fg),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// A rounded white (or dark grey) block.
class AppCard extends StatelessWidget {
  const AppCard({super.key, required this.child, this.padding = 16});

  final Widget child;
  final double padding;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: EdgeInsets.all(padding),
      decoration: BoxDecoration(
        color: context.colors.card,
        borderRadius: BorderRadius.circular(context.isCupertinoLook ? 22 : 16),
      ),
      child: child,
    );
  }
}

/// The "one thing to do now" block on Home. The company accent colour fills it.
class NowCard extends StatelessWidget {
  const NowCard({
    super.key,
    required this.title,
    required this.buttonLabel,
    required this.onPressed,
    this.icon = Icons.check_circle_outline,
  });

  final String title;
  final String buttonLabel;
  final VoidCallback? onPressed;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Container(
      padding: const EdgeInsets.all(22),
      decoration: BoxDecoration(
        color: c.accent,
        borderRadius: BorderRadius.circular(context.isCupertinoLook ? 28 : 16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Text(
                  title,
                  style: AppText.heading(context)
                      .copyWith(fontSize: 28, height: 1.12, color: c.onAccent),
                ),
              ),
              const SizedBox(width: 12),
              Container(
                width: 64,
                height: 64,
                decoration: BoxDecoration(
                  color: c.onAccent.withValues(alpha: 0.18),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Icon(icon, size: 34, color: c.onAccent),
              ),
            ],
          ),
          const SizedBox(height: 14),
          BigButton(
            label: buttonLabel,
            onPressed: onPressed,
            style: BigButtonStyle.onAccent,
          ),
        ],
      ),
    );
  }
}

/// A square icon with a label under it, for everyday jobs one tap from Home.
class IconTile extends StatelessWidget {
  const IconTile({
    super.key,
    required this.icon,
    required this.label,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Pressable(
      onTap: onTap,
      semanticLabel: label,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 62,
            height: 62,
            decoration: BoxDecoration(
              color: c.card,
              borderRadius: BorderRadius.circular(22),
            ),
            child: Icon(icon, size: 26, color: c.accentInk),
          ),
          const SizedBox(height: 7),
          Text(
            label,
            textAlign: TextAlign.center,
            style: AppText.small(context)
                .copyWith(color: c.ink, fontWeight: FontWeight.w500),
          ),
        ],
      ),
    );
  }
}

/// A small rounded status label.
class StatusChip extends StatelessWidget {
  const StatusChip(this.label, {super.key, this.icon});

  final String label;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: c.fill,
        borderRadius: BorderRadius.circular(99),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 14, color: c.ink),
            const SizedBox(width: 6),
          ],
          Text(
            label,
            style: AppText.small(context)
                .copyWith(color: c.ink, fontWeight: FontWeight.w600),
          ),
        ],
      ),
    );
  }
}

/// One row inside an [AppList].
class AppListItem extends StatelessWidget {
  const AppListItem({
    super.key,
    required this.title,
    this.subtitle,
    this.icon,
    this.onTap,
  });

  final String title;
  final String? subtitle;
  final IconData? icon;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Pressable(
      onTap: onTap,
      haptic: false,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 62),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          child: Row(
            children: [
              if (icon != null) ...[
                Container(
                  width: 36,
                  height: 36,
                  decoration: BoxDecoration(
                    color: c.fill,
                    borderRadius: BorderRadius.circular(11),
                  ),
                  child: Icon(icon, size: 19, color: c.accentInk),
                ),
                const SizedBox(width: 14),
              ],
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title, style: AppText.label(context)),
                    if (subtitle != null)
                      Text(subtitle!, style: AppText.small(context)),
                  ],
                ),
              ),
              if (onTap != null)
                Icon(Icons.chevron_right, size: 18, color: c.subtle),
            ],
          ),
        ),
      ),
    );
  }
}

/// Rows grouped in one rounded block with thin lines between them.
class AppList extends StatelessWidget {
  const AppList({super.key, required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final rows = <Widget>[];
    for (var i = 0; i < children.length; i++) {
      if (i > 0) rows.add(Divider(height: 0.5, thickness: 0.5, color: c.line));
      rows.add(children[i]);
    }
    return ClipRRect(
      borderRadius: BorderRadius.circular(context.isCupertinoLook ? 22 : 16),
      child: ColoredBox(
        color: c.card,
        child: Column(children: rows),
      ),
    );
  }
}

/// A screen with a large title that scrolls with the content.
/// Leaves room at the bottom for the tab bar.
class AppPage extends StatelessWidget {
  const AppPage({super.key, required this.title, required this.children});

  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final bottom = MediaQuery.paddingOf(context).bottom;
    return SafeArea(
      bottom: false,
      child: ListView(
        padding: EdgeInsets.fromLTRB(18, 14, 18, bottom + 110),
        children: [
          Semantics(
            header: true,
            child: Text(title, style: AppText.title(context)),
          ),
          const SizedBox(height: 14),
          for (final w in children) ...[w, const SizedBox(height: 14)],
        ],
      ),
    );
  }
}

/// The bottom panel: slides up over the screen, dims what is behind it.
/// Detail opens here, not on a new page (PH-01).
Future<T?> showAppSheet<T>(
  BuildContext context, {
  required WidgetBuilder builder,
}) {
  return showModalBottomSheet<T>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: context.colors.background,
    barrierColor: const Color(0x61000000),
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(
        top: Radius.circular(context.isCupertinoLook ? 34 : 28),
      ),
    ),
    sheetAnimationStyle: Motion.reduced(context)
        ? const AnimationStyle(duration: Duration.zero)
        : const AnimationStyle(
            duration: Duration(milliseconds: 450),
            curve: Motion.ease,
          ),
    builder: (ctx) => Padding(
      padding: EdgeInsets.fromLTRB(
        18,
        8,
        18,
        MediaQuery.paddingOf(ctx).bottom + 18,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Center(
            child: Container(
              width: 38,
              height: 5,
              margin: const EdgeInsets.only(bottom: 14),
              decoration: BoxDecoration(
                color: ctx.colors.line,
                borderRadius: BorderRadius.circular(9),
              ),
            ),
          ),
          Flexible(child: SingleChildScrollView(child: builder(ctx))),
        ],
      ),
    ),
  );
}

/// Frosted background used by the floating iPhone tab bar.
class Glass extends StatelessWidget {
  const Glass({super.key, required this.child, this.radius = 99});

  final Widget child;
  final double radius;

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(radius),
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 24, sigmaY: 24),
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: context.colors.glass,
            borderRadius: BorderRadius.circular(radius),
            boxShadow: const [
              BoxShadow(
                color: Color(0x26000000),
                blurRadius: 24,
                offset: Offset(0, 8),
              ),
            ],
          ),
          child: child,
        ),
      ),
    );
  }
}
