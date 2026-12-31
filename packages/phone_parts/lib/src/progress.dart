import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import 'motion.dart';
import 'parts.dart';
import 'theme.dart';

/// How much is done, as a ring that fills from the top.
class ProgressRing extends StatelessWidget {
  const ProgressRing({super.key, required this.done, required this.of});

  final int done;
  final int of;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final share = of <= 0 ? 0.0 : (done / of).clamp(0.0, 1.0);
    return ExcludeSemantics(
      child: TweenAnimationBuilder(
        tween: Tween(begin: 0.0, end: share),
        duration: Motion.of(context, const Duration(seconds: 1)),
        curve: Motion.ease,
        builder: (context, value, _) => CustomPaint(
          size: const Size.square(52),
          painter: _Ring(value, c.accentInk, c.fill),
        ),
      ),
    );
  }
}

class _Ring extends CustomPainter {
  const _Ring(this.share, this.color, this.track);

  final double share;
  final Color color;
  final Color track;

  @override
  void paint(Canvas canvas, Size size) {
    // Drawn on 48 with a stroke of 4.5, as in the prototype.
    canvas.scale(size.width / 48);
    final line = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeWidth = 4.5;
    const middle = Offset(24, 24);
    canvas.drawCircle(middle, 20, line..color = track);
    if (share == 0) return;
    canvas.drawArc(
      Rect.fromCircle(center: middle, radius: 20),
      -math.pi / 2,
      2 * math.pi * share,
      false,
      line..color = color,
    );
  }

  @override
  bool shouldRepaint(_Ring old) =>
      old.share != share || old.color != color || old.track != track;
}

/// The card that says how far someone is, such as "1 of 2 required".
class ProgressCard extends StatelessWidget {
  const ProgressCard({
    super.key,
    required this.done,
    required this.of,
    required this.title,
    this.detail,
    this.onTap,
  });

  final int done;
  final int of;
  final String title;
  final String? detail;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => AppList(
    children: [
      AppListItem(
        leading: ProgressRing(done: done, of: of),
        title: title,
        subtitle: detail,
        tall: true,
        onTap: onTap,
      ),
    ],
  );
}

/// Where someone is in a run of steps: a bar for each, coloured up to [step].
class ProgressDashes extends StatelessWidget {
  const ProgressDashes({
    super.key,
    required this.step,
    required this.of,
    required this.label,
    this.onCamera = false,
  });

  /// Starts at 1.
  final int step;
  final int of;

  /// Read out, such as "Step 1 of 3".
  final String label;
  final bool onCamera;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    // The colour alone carries the meaning, so it is the readable one. The
    // camera is always dark, so it uses the dark look's.
    final done = onCamera ? AppColors.dark(c.company).accentInk : c.accentInk;
    return Semantics(
      label: label,
      child: Row(
        spacing: 6,
        children: [
          for (var i = 1; i <= of; i++)
            Expanded(
              child: Container(
                height: 5,
                decoration: BoxDecoration(
                  color: i <= step
                      ? done
                      : onCamera
                      ? const Color(0x40FFFFFF)
                      : c.fill,
                  borderRadius: BorderRadius.circular(9),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// Two buttons side by side: the second choice left, the main one right. They
/// stand under each other when the words are too large to fit.
class ButtonPair extends StatelessWidget {
  const ButtonPair({
    super.key,
    required this.second,
    required this.main,
    this.mainWider = false,
  });

  final Widget second;
  final Widget main;
  final bool mainWider;

  @override
  Widget build(BuildContext context) {
    if (MediaQuery.textScalerOf(context).scale(1) > 1.4) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 8,
        children: [main, second],
      );
    }
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: mainWider ? 10 : 8,
        children: [
          Expanded(flex: 10, child: second),
          Expanded(flex: mainWider ? 14 : 10, child: main),
        ],
      ),
    );
  }
}

/// One thing for HR to act on: who, what, and a button. When [leaving] turns
/// true it slides off to the right, closes up, then calls [onGone]. The key is
/// the thing's own id, so the next row in the list does not take over the
/// finished movement.
class ActionRow extends StatefulWidget {
  const ActionRow({
    required Key super.key,
    required this.icon,
    required this.title,
    required this.detail,
    required this.buttonLabel,
    required this.onPressed,
    this.leaving = false,
    this.onGone,
  });

  final IconData icon;
  final String title;
  final String detail;
  final String buttonLabel;
  final VoidCallback? onPressed;
  final bool leaving;
  final VoidCallback? onGone;

  @override
  State<ActionRow> createState() => _ActionRowState();
}

class _ActionRowState extends State<ActionRow>
    with SingleTickerProviderStateMixin {
  late final _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 650),
  );
  late final _slide = CurvedAnimation(
    parent: _controller,
    curve: const Interval(0, 0.62, curve: Motion.ease),
  );
  late final _close = CurvedAnimation(
    parent: _controller,
    curve: const Interval(0.62, 1, curve: Motion.ease),
  );

  @override
  void didUpdateWidget(ActionRow old) {
    super.didUpdateWidget(old);
    if (widget.leaving == old.leaving) return;
    if (!widget.leaving) {
      _controller.value = 0;
      return;
    }
    if (Motion.reduced(context)) {
      _controller.value = 1;
      WidgetsBinding.instance.addPostFrameCallback((_) => _gone());
    } else {
      _controller.forward().whenComplete(_gone);
    }
  }

  void _gone() {
    if (mounted) widget.onGone?.call();
  }

  @override
  void dispose() {
    _slide.dispose();
    _close.dispose();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => SizeTransition(
    sizeFactor: ReverseAnimation(_close),
    child: SlideTransition(
      position: Tween(
        begin: Offset.zero,
        end: const Offset(1.1, 0),
      ).animate(_slide),
      child: FadeTransition(
        opacity: ReverseAnimation(_slide),
        child: _row(context),
      ),
    ),
  );

  Widget _row(BuildContext context) {
    final c = context.colors;
    final large = MediaQuery.textScalerOf(context).scale(1) > 1.4;
    final button = Pressable(
      onTap: widget.leaving ? null : widget.onPressed,
      radius: 99,
      child: Container(
        constraints: const BoxConstraints(minHeight: 44),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        decoration: BoxDecoration(
          color: c.fill,
          borderRadius: BorderRadius.circular(99),
        ),
        child: Center(
          widthFactor: 1,
          heightFactor: 1,
          child: Text(
            widget.buttonLabel,
            textAlign: TextAlign.center,
            style: AppText.strong(context).copyWith(fontSize: 14),
          ),
        ),
      ),
    );
    final words = MergeSemantics(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            widget.title,
            style: AppText.strong(context).copyWith(fontSize: 16),
          ),
          Text(widget.detail, style: AppText.small(context)),
        ],
      ),
    );
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: c.card,
        borderRadius: BorderRadius.circular(22),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 10,
        children: [
          Row(
            spacing: 12,
            children: [
              LeadIcon(widget.icon),
              Expanded(child: words),
              if (!large) button,
            ],
          ),
          if (large) button,
        ],
      ),
    );
  }
}
