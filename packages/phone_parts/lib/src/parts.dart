import 'dart:async';
import 'dart:math' as math;
import 'dart:ui';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'brand.dart';
import 'icons.dart';
import 'motion.dart';
import 'theme.dart';

/// Anything tappable. It shrinks and darkens a little while it is held, and on
/// Android a ripple spreads from the finger. Nothing moves with reduced motion.
/// Min tap size 44.
class Pressable extends StatefulWidget {
  const Pressable({
    super.key,
    required this.child,
    required this.onTap,
    this.semanticLabel,
    this.semanticValue,
    this.selected,
    this.haptic = true,
    this.radius = 0,
    this.ink,
  });

  final Widget child;
  final VoidCallback? onTap;

  /// Read out instead of the words inside.
  final String? semanticLabel;

  /// Read out after the label, such as "hidden, last four digits 4417".
  final String? semanticValue;

  /// For tabs and choices: read out as chosen or not.
  final bool? selected;
  final bool haptic;

  /// Corners of the part, so the darkening and the ripple stay inside it.
  final double radius;

  /// Ripple colour. Null: the ink colour.
  final Color? ink;

  @override
  State<Pressable> createState() => _PressableState();
}

class _PressableState extends State<Pressable>
    with SingleTickerProviderStateMixin {
  late final _ripple = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 550),
  );
  bool _down = false;
  Offset _at = Offset.zero;

  @override
  void dispose() {
    _ripple.dispose();
    super.dispose();
  }

  void _set(bool v) {
    if (widget.onTap == null || !mounted) return;
    setState(() => _down = v);
  }

  void _press(TapDownDetails d) {
    _set(true);
    if (context.isCupertinoLook || Motion.reduced(context)) return;
    _at = d.localPosition;
    _ripple.forward(from: 0);
  }

  @override
  Widget build(BuildContext context) {
    final scale = (_down && !Motion.reduced(context)) ? 0.95 : 1.0;
    return Semantics(
      container: true,
      button: true,
      enabled: widget.onTap != null,
      selected: widget.selected,
      label: widget.semanticLabel,
      value: widget.semanticValue,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapDown: widget.onTap == null ? null : _press,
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
          child: CustomPaint(
            foregroundPainter: _PressPainter(
              down: _down,
              ripple: _ripple,
              at: _at,
              radius: widget.radius,
              ink: widget.ink ?? context.colors.ink,
            ),
            child: ExcludeSemantics(
              excluding:
                  widget.semanticLabel != null || widget.semanticValue != null,
              child: widget.child,
            ),
          ),
        ),
      ),
    );
  }
}

class _PressPainter extends CustomPainter {
  _PressPainter({
    required this.down,
    required this.ripple,
    required this.at,
    required this.radius,
    required this.ink,
  }) : super(repaint: ripple);

  final bool down;
  final Animation<double> ripple;
  final Offset at;
  final double radius;
  final Color ink;

  @override
  void paint(Canvas canvas, Size size) {
    if (!down && !ripple.isAnimating) return;
    canvas.save();
    canvas.clipRRect(
      RRect.fromRectAndRadius(Offset.zero & size, Radius.circular(radius)),
    );
    if (down) {
      canvas.drawColor(const Color(0x0F000000), BlendMode.srcOver);
    }
    if (ripple.isAnimating) {
      final t = Curves.easeOut.transform(ripple.value);
      canvas.drawCircle(
        at,
        size.longestSide * 1.1 * t,
        Paint()..color = ink.withValues(alpha: 0.18 * (1 - t)),
      );
    }
    canvas.restore();
  }

  @override
  bool? hitTest(Offset position) => false;

  @override
  bool shouldRepaint(_PressPainter old) =>
      old.down != down ||
      old.at != at ||
      old.radius != radius ||
      old.ink != ink;
}

/// Blocks on a screen rise in one after another when the screen opens.
class RiseIn extends StatefulWidget {
  const RiseIn({super.key, required this.child, this.order = 0});

  final Widget child;

  /// Its place on the screen: each block starts a little after the one above.
  final int order;

  @override
  State<RiseIn> createState() => _RiseInState();
}

class _RiseInState extends State<RiseIn> with SingleTickerProviderStateMixin {
  late final int _wait = 60 * widget.order.clamp(0, 5);
  late final _controller = AnimationController(
    vsync: this,
    duration: Duration(milliseconds: 500 + _wait),
  );
  late final _rise = CurvedAnimation(
    parent: _controller,
    curve: Interval(_wait / (500 + _wait), 1, curve: Motion.ease),
  );
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    Motion.reduced(context) ? _controller.value = 1 : _controller.forward();
  }

  @override
  void dispose() {
    _rise.dispose();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => FadeTransition(
    opacity: _rise,
    child: AnimatedBuilder(
      animation: _rise,
      builder: (context, child) => Transform.translate(
        offset: Offset(0, 18 * (1 - _rise.value)),
        child: child,
      ),
      child: widget.child,
    ),
  );
}

/// An icon that swells now and then to draw the eye: three times, then still.
class _PulsingIcon extends StatefulWidget {
  const _PulsingIcon(this.icon);

  final Widget icon;

  @override
  State<_PulsingIcon> createState() => _PulsingIconState();
}

class _PulsingIconState extends State<_PulsingIcon>
    with SingleTickerProviderStateMixin {
  late final _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 6600),
  );
  static final _scale = TweenSequence<double>([
    TweenSequenceItem(tween: ConstantTween(1), weight: 70),
    TweenSequenceItem(tween: Tween(begin: 1, end: 1.22), weight: 10),
    TweenSequenceItem(tween: Tween(begin: 1.22, end: 0.96), weight: 10),
    TweenSequenceItem(tween: Tween(begin: 0.96, end: 1), weight: 10),
  ]);
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started || Motion.reduced(context)) return;
    _started = true;
    _controller.forward();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: _controller,
    builder: (context, child) => Transform.scale(
      scale: _scale.transform(
        _controller.isCompleted ? 0 : (_controller.value * 3) % 1,
      ),
      child: child,
    ),
    child: widget.icon,
  );
}

/// The turning ring for a wait. Still with reduced motion.
class AppSpinner extends StatefulWidget {
  const AppSpinner({super.key, this.size = 32, this.color, this.track});

  final double size;
  final Color? color;
  final Color? track;

  @override
  State<AppSpinner> createState() => _AppSpinnerState();
}

class _AppSpinnerState extends State<AppSpinner>
    with SingleTickerProviderStateMixin {
  late final _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 800),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (Motion.reduced(context)) {
      _controller.stop();
    } else if (!_controller.isAnimating) {
      _controller.repeat();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => RotationTransition(
    turns: _controller,
    child: CustomPaint(
      size: Size.square(widget.size),
      painter: _RingPainter(
        widget.color ?? context.colors.accentInk,
        widget.track ?? context.colors.fill,
      ),
    ),
  );
}

class _RingPainter extends CustomPainter {
  const _RingPainter(this.color, this.track);

  final Color color;
  final Color track;

  @override
  void paint(Canvas canvas, Size size) {
    final width = size.width * 7 / 96;
    final rect = (Offset.zero & size).deflate(width / 2);
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = width;
    canvas.drawArc(rect, 0, math.pi * 2, false, paint..color = track);
    canvas.drawArc(
      rect,
      -math.pi * 3 / 4,
      math.pi / 2,
      false,
      paint..color = color,
    );
  }

  @override
  bool shouldRepaint(_RingPainter old) =>
      old.color != color || old.track != track;
}

/// `onAccent`: the button inside the Home card. White with dark words, or
/// dark with white words when white would vanish on a pale company colour.
/// `onDark`: always white with dark words, for black backgrounds (the camera).
enum BigButtonStyle { primary, quiet, onAccent, onDark }

/// The big button: one per screen, the most important action.
/// Pill on Android, rounded rectangle on iPhone.
class BigButton extends StatelessWidget {
  const BigButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon,
    this.style = BigButtonStyle.primary,
    this.pulse = false,
    this.busy = false,
    this.small = false,
  });

  final String label;
  final VoidCallback? onPressed;
  final IconData? icon;

  /// The icon swells a few times to draw the eye.
  final bool pulse;

  /// Shows a turning ring in place of the words, and cannot be tapped.
  final bool busy;

  /// Lower, for inside a card.
  final bool small;
  final BigButtonStyle style;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final (bg, fg) = switch (style) {
      BigButtonStyle.primary => (c.accent, c.onAccent),
      BigButtonStyle.quiet => (c.fill, c.ink),
      BigButtonStyle.onAccent => (c.homeButton.fill, c.homeButton.words),
      BigButtonStyle.onDark => (
        const Color(0xFFFFFFFF),
        const Color(0xFF16132B),
      ),
    };
    final radius = context.isCupertinoLook ? 16.0 : 28.0;
    return Opacity(
      opacity: onPressed == null && !busy ? 0.4 : 1,
      child: Pressable(
        onTap: busy ? null : onPressed,
        semanticLabel: busy ? label : null,
        radius: radius,
        ink: fg,
        child: Container(
          constraints: BoxConstraints(minHeight: small ? 46 : 56),
          padding: EdgeInsets.symmetric(
            horizontal: 12,
            vertical: small ? 8 : 12,
          ),
          decoration: BoxDecoration(
            color: bg,
            borderRadius: BorderRadius.circular(radius),
          ),
          alignment: Alignment.center,
          child: busy
              ? AppSpinner(
                  size: 24,
                  color: fg,
                  track: fg.withValues(alpha: 0.3),
                )
              : Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (icon != null) ...[
                      if (pulse)
                        _PulsingIcon(Icon(icon, color: fg, size: 22))
                      else
                        Icon(icon, color: fg, size: 22),
                      const SizedBox(width: 10),
                    ],
                    Flexible(
                      child: Text(
                        label,
                        textAlign: TextAlign.center,
                        style: AppText.label(context)
                            .copyWith(color: fg, fontSize: small ? 15 : 17),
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
    this.buttonLabel,
    this.onPressed,
    this.icon = AppIcons.check,
    this.detail,
    this.chip,
    this.chipIcon,
    this.buttonIcon,
    this.pulse = false,
    this.busy = false,
  });

  final String title;

  /// The button shows a turning ring and cannot be tapped: something is being
  /// read after the tap.
  final bool busy;

  /// Null: no button (a card with nothing to tap).
  final String? buttonLabel;
  final VoidCallback? onPressed;
  final IconData icon;

  /// One line under the title: the reason, or what happens next.
  final String? detail;

  /// Top right: when it is due, or which part of the app it comes from.
  final String? chip;
  final IconData? chipIcon;
  final IconData? buttonIcon;

  /// The button's icon swells a few times: something waits for the person.
  final bool pulse;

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
              Container(
                width: 64,
                height: 64,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: c.onAccent.withValues(alpha: 0.18),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Icon(icon, size: 34, color: c.onAccent),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: chip == null
                    ? const SizedBox.shrink()
                    : Align(
                        alignment: Alignment.topRight,
                        child: StatusChip(
                          chip!,
                          icon: chipIcon,
                          color: c.onAccent,
                          // Black at 20% under white words, white under dark.
                          fill: c.chipFill,
                        ),
                      ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Semantics(
            header: true,
            child: Text(
              title,
              style: AppText.heading(context).copyWith(
                fontSize: 28,
                height: 1.12,
                letterSpacing: -0.56,
                color: c.onAccent,
              ),
            ),
          ),
          if (detail != null) ...[
            const SizedBox(height: 6),
            Text(
              detail!,
              style: AppText.body(context)
                  .copyWith(fontSize: 16, color: c.onAccent),
            ),
          ],
          if (buttonLabel != null) ...[
            const SizedBox(height: 14),
            BigButton(
              label: buttonLabel!,
              icon: buttonIcon,
              pulse: pulse,
              busy: busy,
              onPressed: onPressed,
              style: BigButtonStyle.onAccent,
            ),
          ],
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
      radius: 22,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 62,
            height: 62,
            alignment: Alignment.center,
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
  const StatusChip(this.label, {super.key, this.icon, this.color, this.fill});

  final String label;
  final IconData? icon;

  /// Words and icon. Null: the ink colour.
  final Color? color;
  final Color? fill;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: fill ?? c.fill,
        borderRadius: BorderRadius.circular(99),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 14, color: color ?? c.ink),
            const SizedBox(width: 6),
          ],
          Flexible(
            child: Text(
              label,
              style: AppText.small(context)
                  .copyWith(color: color ?? c.ink, fontWeight: FontWeight.w600),
            ),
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
    this.leading,
    this.onTap,
    this.trailing,
    this.tall = false,
  });

  final String title;
  final String? subtitle;
  final IconData? icon;

  /// Instead of the icon square, such as a ring.
  final Widget? leading;
  final VoidCallback? onTap;

  /// Instead of the arrow, such as a [StatusChip].
  final Widget? trailing;

  /// More room above and below.
  final bool tall;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final large = MediaQuery.textScalerOf(context).scale(1) > 1.4;
    final row = ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 62),
      child: Padding(
        padding: EdgeInsets.symmetric(horizontal: 16, vertical: tall ? 16 : 10),
        child: Row(
          children: [
            if (leading ?? (icon == null ? null : LeadIcon(icon!))
                case final first?) ...[
              first,
              const SizedBox(width: 14),
            ],
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: AppText.strong(context)),
                  if (subtitle != null)
                    Text(subtitle!, style: AppText.small(context)),
                  // Very large text: under the words, where there is room.
                  if (trailing != null && large)
                    Padding(
                      padding: const EdgeInsets.only(top: 6),
                      child: trailing,
                    ),
                ],
              ),
            ),
            if (trailing != null) ...[
              if (!large) ...[const SizedBox(width: 10), trailing!],
            ] else if (onTap != null)
              Icon(AppIcons.chevronRight, size: 18, color: c.subtle),
          ],
        ),
      ),
    );
    // A row that opens nothing is words, not a button that does not work.
    if (onTap == null) return MergeSemantics(child: row);
    return Pressable(onTap: onTap, haptic: false, child: row);
  }
}

/// The small square with an icon at the start of a row.
class LeadIcon extends StatelessWidget {
  const LeadIcon(this.icon, {super.key});

  final IconData icon;

  @override
  Widget build(BuildContext context) => Container(
    width: 36,
    height: 36,
    alignment: Alignment.center,
    decoration: BoxDecoration(
      color: context.colors.fill,
      borderRadius: BorderRadius.circular(11),
    ),
    child: Icon(icon, size: 19, color: context.colors.accentInk),
  );
}

/// A round button with only an icon, such as back, add or send.
class RoundButton extends StatelessWidget {
  const RoundButton({
    super.key,
    required this.icon,
    required this.label,
    required this.onTap,
    this.size = 44,
    this.accent = false,
    this.clear = false,
  });

  final IconData icon;

  /// Read out.
  final String label;
  final VoidCallback? onTap;
  final double size;

  /// In the company colour.
  final bool accent;

  /// No circle behind it.
  final bool clear;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final fg = accent ? c.onAccent : c.ink;
    return Opacity(
      opacity: onTap == null ? 0.4 : 1,
      child: Pressable(
        onTap: onTap,
        semanticLabel: label,
        radius: size / 2,
        ink: fg,
        child: Container(
          width: size,
          height: size,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: accent ? c.accent : (clear ? null : c.card),
            shape: BoxShape.circle,
          ),
          child: Icon(icon, size: 22, color: fg),
        ),
      ),
    );
  }
}

/// The top row of a screen opened from another: back, its name, and room for
/// one button. Push such a screen with [openScreen].
class BackBar extends StatelessWidget {
  const BackBar({
    super.key,
    required this.title,
    required this.backLabel,
    this.trailing,
  });

  final String title;
  final String backLabel;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(18, 10, 18, 8),
    child: Row(
      spacing: 8,
      children: [
        RoundButton(
          icon: AppIcons.chevronLeft,
          label: backLabel,
          onTap: () => Navigator.of(context).maybePop(),
        ),
        Expanded(
          child: Semantics(
            header: true,
            child: Text(
              title,
              textAlign: TextAlign.center,
              style: AppText.body(context)
                  .copyWith(fontSize: 16, fontWeight: FontWeight.w700),
            ),
          ),
        ),
        trailing ?? const SizedBox(width: 44),
      ],
    ),
  );
}

/// Opens a screen over this one. On iPhone it comes from the right and a swipe
/// from the left edge goes back; on Android the phone's own back does.
Future<T?> openScreen<T>(BuildContext context, WidgetBuilder builder) =>
    Navigator.of(context).push<T>(
      context.isCupertinoLook
          ? _SideRoute<T>(builder: builder, still: Motion.reduced(context))
          : _RisingRoute<T>(builder),
    );

/// The iPhone's own way of opening a screen, with its swipe back.
class _SideRoute<T> extends MaterialPageRoute<T> {
  _SideRoute({required super.builder, required this.still});

  final bool still;

  @override
  Duration get transitionDuration =>
      still ? Duration.zero : const Duration(milliseconds: 420);

  @override
  Duration get reverseTransitionDuration => transitionDuration;
}

class _RisingRoute<T> extends PageRouteBuilder<T> {
  _RisingRoute(WidgetBuilder builder)
    : super(
        transitionDuration: const Duration(milliseconds: 350),
        reverseTransitionDuration: const Duration(milliseconds: 200),
        pageBuilder: (context, _, _) => builder(context),
        transitionsBuilder: (context, animation, _, child) {
          if (Motion.reduced(context)) return child;
          final t = CurvedAnimation(parent: animation, curve: Motion.ease);
          return FadeTransition(
            opacity: t,
            child: AnimatedBuilder(
              animation: t,
              builder: (context, child) => Transform.translate(
                offset: Offset(0, 18 * (1 - t.value)),
                child: child,
              ),
              child: child,
            ),
          );
        },
      );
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

/// The person's initials in the company colour.
class Avatar extends StatelessWidget {
  const Avatar(this.initials, {super.key, this.size = 44});

  final String initials;
  final double size;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(color: c.accent, shape: BoxShape.circle),
      child: Text(
        initials,
        textScaler: TextScaler.noScaling,
        style: TextStyle(
          fontSize: size / 3,
          fontWeight: FontWeight.w600,
          color: c.onAccent,
        ),
      ),
    );
  }
}

/// A screen. The top row stays: the mark on the left (Home only) and the
/// person's initials on the right. Under it, blocks that scroll and rise in.
/// Leaves room at the bottom for the tab bar.
class AppPage extends StatelessWidget {
  const AppPage({
    super.key,
    this.title,
    required this.children,
    this.mark = false,
    this.initials,
    this.accountLabel = 'Account',
    this.onAccount,
    this.onRefresh,
  });

  /// Pulling the page down runs this; null: the page does not refresh.
  final Future<void> Function()? onRefresh;

  /// The large title. Null when the first block says who or what this is.
  final String? title;
  final List<Widget> children;
  final bool mark;

  /// Null: no badge.
  final String? initials;
  final String accountLabel;
  final VoidCallback? onAccount;

  @override
  Widget build(BuildContext context) {
    final bottom = MediaQuery.paddingOf(context).bottom;
    final blocks = [
      if (title != null)
        Semantics(
          header: true,
          child: Text(title!, style: AppText.title(context)),
        ),
      ...children,
    ];
    return SafeArea(
      bottom: false,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 10, 18, 8),
            child: ConstrainedBox(
              // With nothing in it the header is 4 shorter, as in the
              // prototype.
              constraints: BoxConstraints(
                minHeight: mark || initials != null ? 44 : 40,
              ),
              child: Row(
                children: [
                  if (mark) const BrandMark(size: 0.42),
                  const Spacer(),
                  if (initials != null)
                    Pressable(
                      key: const Key('account'),
                      semanticLabel: accountLabel,
                      radius: 22,
                      ink: context.colors.onAccent,
                      onTap: onAccount,
                      child: Avatar(initials!),
                    ),
                ],
              ),
            ),
          ),
          Expanded(
            child: () {
              final scroll = SingleChildScrollView(
                physics: onRefresh == null
                    ? null
                    : const AlwaysScrollableScrollPhysics(),
                padding: EdgeInsets.fromLTRB(18, 6, 18, bottom + 110),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (var i = 0; i < blocks.length; i++) ...[
                      if (i > 0) const SizedBox(height: 14),
                      RiseIn(order: i, child: blocks[i]),
                    ],
                  ],
                ),
              );
              return onRefresh == null
                  ? scroll
                  : RefreshIndicator(onRefresh: onRefresh!, child: scroll);
            }(),
          ),
        ],
      ),
    );
  }
}

/// A filled, rounded field. The name of the field stands inside it until
/// something is typed; it is always read out.
class AppField extends StatefulWidget {
  const AppField({
    super.key,
    required this.label,
    required this.controller,
    this.fieldKey,
    this.enabled = true,
    this.obscure = false,
    this.keyboardType,
    this.action,
    this.autofillHints,
    this.onSubmitted,
    this.error,
    this.inputFormatters,
    this.onToggleObscure,
    this.revealLabel,
    this.hideLabel,
    this.help,
  });

  final String label;
  final TextEditingController controller;

  /// Stands under the field in the warning colour and is read out.
  final String? error;

  /// A line of help under the field, above any error.
  final String? help;
  final List<TextInputFormatter>? inputFormatters;

  /// When set, an eye button shows at the end of the field. [obscure] says
  /// whether the words are hidden now; the one who owns it changes it.
  final VoidCallback? onToggleObscure;
  final String? revealLabel;
  final String? hideLabel;

  /// For tests: the key of the text field itself.
  final Key? fieldKey;
  final bool enabled;
  final bool obscure;
  final TextInputType? keyboardType;
  final TextInputAction? action;
  final Iterable<String>? autofillHints;
  final ValueChanged<String>? onSubmitted;

  @override
  State<AppField> createState() => _AppFieldState();
}

class _AppFieldState extends State<AppField> {
  final _focus = FocusNode();

  @override
  void dispose() {
    _focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final style = AppText.body(context);
    final toggle = widget.onToggleObscure;
    final field = MergeSemantics(
      child: Semantics(
        label: widget.label,
        child: ListenableBuilder(
          listenable: _focus,
          builder: (context, field) => DecoratedBox(
            position: DecorationPosition.foreground,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(16),
              border: _focus.hasFocus
                  ? Border.all(color: c.accentInk, width: 2)
                  : null,
            ),
            child: field,
          ),
          child: TextField(
            key: widget.fieldKey,
            controller: widget.controller,
            focusNode: _focus,
            enabled: widget.enabled,
            obscureText: widget.obscure,
            keyboardType: widget.keyboardType,
            textInputAction: widget.action,
            autofillHints: widget.autofillHints,
            inputFormatters: widget.inputFormatters,
            onSubmitted: widget.onSubmitted,
            autocorrect: false,
            enableSuggestions: false,
            cursorColor: c.accentInk,
            style: style,
            decoration: InputDecoration(
              hint: ExcludeSemantics(
                child: Text(
                  widget.label,
                  style: style.copyWith(color: c.subtle),
                ),
              ),
              filled: true,
              fillColor: c.card,
              hoverColor: c.card,
              constraints: const BoxConstraints(minHeight: 54),
              contentPadding: EdgeInsets.only(
                left: 16,
                right: toggle == null ? 16 : 52,
                top: 15.5,
                bottom: 15.5,
              ),
              border: OutlineInputBorder(
                gapPadding: 0,
                borderRadius: BorderRadius.circular(16),
                borderSide: BorderSide.none,
              ),
            ),
          ),
        ),
      ),
    );
    final help = widget.help;
    final error = widget.error;
    if (toggle == null && help == null && error == null) return field;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      spacing: 6,
      children: [
        if (toggle == null)
          field
        else
          Stack(
            alignment: Alignment.centerRight,
            children: [
              field,
              Pressable(
                onTap: toggle,
                radius: 16,
                semanticLabel: widget.obscure
                    ? (widget.revealLabel ?? 'Show')
                    : (widget.hideLabel ?? 'Hide'),
                child: SizedBox(
                  width: 48,
                  height: 48,
                  child: Icon(
                    widget.obscure ? AppIcons.eye : AppIcons.eyeOff,
                    size: 22,
                    color: c.subtle,
                  ),
                ),
              ),
            ],
          ),
        if (help != null)
          Text(help, style: AppText.small(context).copyWith(color: c.subtle)),
        if (error != null)
          Semantics(
            liveRegion: true,
            child: Text(
              error,
              style: AppText.body(context)
                  .copyWith(fontSize: 15, color: c.warn),
            ),
          ),
      ],
    );
  }
}

/// A quiet line of words that can be tapped, such as "Forgot password?".
class QuietLink extends StatelessWidget {
  const QuietLink({super.key, required this.label, required this.onTap});

  final String label;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => Pressable(
    onTap: onTap,
    radius: 16,
    child: Container(
      constraints: const BoxConstraints(minHeight: 44),
      alignment: Alignment.center,
      child: Text(
        label,
        textAlign: TextAlign.center,
        style: AppText.body(context)
            .copyWith(fontSize: 16, color: context.colors.subtle),
      ),
    ),
  );
}

/// A tick box with its words. The whole row can be tapped.
class AppCheckbox extends StatelessWidget {
  const AppCheckbox({
    super.key,
    required this.label,
    required this.value,
    required this.onChanged,
  });

  final String label;
  final bool value;
  final ValueChanged<bool>? onChanged;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    void toggle() => onChanged!(!value);
    return Semantics(
      container: true,
      checked: value,
      enabled: onChanged != null,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onChanged == null
            ? null
            : () {
                HapticFeedback.selectionClick();
                toggle();
              },
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 52),
          child: Row(
            children: [
              AnimatedContainer(
                duration: Motion.of(context, const Duration(milliseconds: 150)),
                width: 28,
                height: 28,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: value ? c.accent : c.card,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(
                    color: value ? c.accent : c.subtle,
                    width: 2,
                  ),
                ),
                child: value
                    ? Icon(AppIcons.check, size: 18, color: c.onAccent)
                    : null,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  label,
                  style: AppText.label(context).copyWith(fontSize: 16),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Two or three choices side by side, one chosen.
class AppSegments<T> extends StatelessWidget {
  const AppSegments({
    super.key,
    required this.choices,
    required this.chosen,
    required this.onChanged,
  });

  final Map<T, String> choices;
  final T chosen;
  final ValueChanged<T> onChanged;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: c.fill,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: [
          for (final MapEntry(:key, :value) in choices.entries)
            Expanded(
              child: Pressable(
                onTap: () => onChanged(key),
                selected: key == chosen,
                radius: 10,
                child: AnimatedContainer(
                  duration: Motion.of(
                    context,
                    const Duration(milliseconds: 200),
                  ),
                  constraints: const BoxConstraints(minHeight: 44),
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: key == chosen ? c.card : c.card.withValues(alpha: 0),
                    borderRadius: BorderRadius.circular(10),
                    boxShadow: [
                      if (key == chosen)
                        const BoxShadow(
                          color: Color(0x26000000),
                          blurRadius: 4,
                          offset: Offset(0, 1),
                        ),
                    ],
                  ),
                  child: Text(
                    value,
                    textAlign: TextAlign.center,
                    style: AppText.strong(context).copyWith(fontSize: 14),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// A short notice above the tabs, gone after 2.6 seconds. The tick says
/// something was done: pass [done] false when it was not.
void showAppToast(BuildContext context, String text, {bool done = true}) {
  final overlay = Overlay.of(context);
  late final OverlayEntry entry;
  entry = OverlayEntry(
    builder: (context) {
      final c = context.colors;
      return Positioned(
        left: 18,
        right: 18,
        bottom: MediaQuery.paddingOf(context).bottom + 92,
        child: RiseIn(
          child: Semantics(
            liveRegion: true,
            child: Material(
              color: c.ink,
              borderRadius: BorderRadius.circular(16),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 14,
                ),
                child: Row(
                  children: [
                    if (done) ...[
                      Icon(AppIcons.check, size: 22, color: c.background),
                      const SizedBox(width: 10),
                    ],
                    Expanded(
                      child: Text(
                        text,
                        style: AppText.label(context)
                            .copyWith(fontSize: 16, color: c.background),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
    },
  );
  overlay.insert(entry);
  Timer(const Duration(milliseconds: 2600), () {
    if (entry.mounted) entry.remove();
    entry.dispose();
  });
}

/// The bottom panel: slides up over the screen, dims what is behind it.
/// Detail opens here, not on a new page (PH-01). While [locked] is true it
/// cannot be closed by the person, such as while something is being sent.
Future<T?> showAppSheet<T>(
  BuildContext context, {
  required WidgetBuilder builder,
  ValueListenable<bool>? locked,
}) {
  return showModalBottomSheet<T>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    // The built-in drag closes the panel without asking; the handle asks.
    enableDrag: locked == null,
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
    builder: (ctx) {
      final media = MediaQuery.of(ctx);
      final panel = Padding(
        padding: EdgeInsets.fromLTRB(
          18,
          8,
          18,
          // Above the keyboard when it is open.
          math.max(media.padding.bottom, media.viewInsets.bottom) + 18,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            GestureDetector(
              behavior: HitTestBehavior.opaque,
              onVerticalDragEnd: locked == null
                  ? null
                  : (d) {
                      if ((d.primaryVelocity ?? 0) > 300) {
                        Navigator.of(ctx).maybePop();
                      }
                    },
              child: Center(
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
            ),
            Flexible(child: SingleChildScrollView(child: builder(ctx))),
          ],
        ),
      );
      if (locked == null) return panel;
      return ValueListenableBuilder(
        valueListenable: locked,
        builder: (context, held, child) =>
            PopScope(canPop: !held, child: child!),
        child: panel,
      );
    },
  );
}

/// A plain panel for a part of the app that is not built yet.
Future<void> showComingSoon(BuildContext context, String title) =>
    showAppSheet<void>(
      context,
      builder: (ctx) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Semantics(
            header: true,
            child: Text(title, style: AppText.heading(ctx)),
          ),
          const SizedBox(height: 14),
          Text(comingSoon, style: AppText.body(ctx)),
          const SizedBox(height: 14),
          BigButton(
            label: 'Close',
            style: BigButtonStyle.quiet,
            onPressed: () => Navigator.of(ctx).pop(),
          ),
        ],
      ),
    );

const comingSoon = 'This is coming soon.';

/// Frosted background used by the floating iPhone tab bar.
class Glass extends StatelessWidget {
  const Glass({super.key, required this.child, this.radius = 99});

  final Widget child;
  final double radius;

  @override
  Widget build(BuildContext context) {
    final corners = BorderRadius.circular(radius);
    return CustomPaint(
      painter: _ShadowAround(corners),
      child: ClipRRect(
        borderRadius: corners,
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 24, sigmaY: 24),
          child: ColoredBox(color: context.colors.glass, child: child),
        ),
      ),
    );
  }
}

/// The bar's shadow, cut out where the bar is, so it does not grey the glass.
class _ShadowAround extends CustomPainter {
  const _ShadowAround(this.corners);

  final BorderRadius corners;

  @override
  void paint(Canvas canvas, Size size) {
    final bar = corners.toRRect(Offset.zero & size);
    canvas
      ..save()
      ..clipPath(
        Path()
          ..fillType = PathFillType.evenOdd
          ..addRect((Offset.zero & size).inflate(60))
          ..addRRect(bar),
      )
      ..drawRRect(
        bar.shift(const Offset(0, 8)),
        Paint()
          ..color = const Color(0x29000000)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 14),
      )
      ..restore();
  }

  @override
  bool shouldRepaint(_ShadowAround old) => old.corners != corners;
}
