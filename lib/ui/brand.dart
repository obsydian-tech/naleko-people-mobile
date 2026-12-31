import 'package:material_ui/material_ui.dart';

import 'motion.dart';
import 'theme.dart';

/// The three circles. The middle one takes the company colour.
class BrandMark extends StatelessWidget {
  const BrandMark({super.key, this.size = 1, this.progress = 1});

  /// 1 is 96 by 72, as on the sign-in screen.
  final double size;

  /// 0 to 1: the circles grow from one point, then split apart.
  final double progress;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: CustomPaint(
      size: Size(96 * size, 72 * size),
      painter: _MarkPainter(context.colors.accent, progress),
    ),
  );
}

class _MarkPainter extends CustomPainter {
  const _MarkPainter(this.accent, this.progress);

  final Color accent;
  final double progress;

  static const _start = Offset(25, 15);
  static const _together = 0.35;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 96);
    final double grow, split;
    if (progress < _together) {
      grow = 1.25 * Motion.spring.transform(progress / _together);
      split = 0;
    } else {
      split = Motion.spring.transform(
        (progress - _together) / (1 - _together),
      );
      grow = 1.25 - 0.25 * split;
    }
    void circle(Offset end, Color color) => canvas.drawCircle(
      Offset.lerp(_start, end, split)! + const Offset(23, 23),
      23 * grow,
      Paint()..color = color,
    );
    circle(const Offset(2, 24), const Color(0xFFFF7A59));
    circle(const Offset(25, 4), accent);
    circle(const Offset(48, 24), const Color(0xFF2BB3A3));
  }

  @override
  bool shouldRepaint(_MarkPainter old) =>
      old.progress != progress || old.accent != accent;
}

/// The opening: the circles split apart, then the app shows. Plays again while
/// the app is still waiting. With reduced motion the mark stands still.
class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key, required this.onPlayed});

  /// The circles have been seen once.
  final VoidCallback onPlayed;

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen>
    with SingleTickerProviderStateMixin {
  /// 1.6s of movement, then a short rest.
  late final _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1900),
  );
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    if (Motion.reduced(context)) {
      _controller.value = 1;
      WidgetsBinding.instance.addPostFrameCallback((_) => _played());
    } else {
      _controller.forward().whenComplete(() {
        _played();
        if (mounted) _controller.repeat();
      });
    }
  }

  void _played() {
    if (mounted) widget.onPlayed();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ColoredBox(
    color: context.colors.background,
    child: Center(
      child: AnimatedBuilder(
        animation: _controller,
        builder: (context, _) => BrandMark(
          size: 1.5,
          progress: (_controller.value * 1900 / 1600).clamp(0, 1),
        ),
      ),
    ),
  );
}
