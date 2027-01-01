import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import 'icons.dart';
import 'motion.dart';
import 'parts.dart';
import 'theme.dart';

/// Parts for photographing a document (NH-524), as in the approved prototype.
/// They only draw: the camera, the check and the sending belong to the screen.

/// An ID card is this much wider than it is high.
const idCardShape = 1.586;

/// An upright A4 page is this much wider than it is high (1 to 1.414): the
/// shape of a bank letter or a certificate (NH-541).
const letterShape = 1 / 1.414;

const _night = Color(0xFF050507);
const _white = Color(0xFFFFFFFF);

/// Over the live picture, outside the frame, so white words and corners can
/// be read over a white page or a pale desk (NH-541).
const _scrim = Color(0x8C000000);

/// Darkens everything round the frame, and leaves the frame itself clear.
class _ScrimPainter extends CustomPainter {
  const _ScrimPainter(this.frame);

  final Size frame;

  @override
  void paint(Canvas canvas, Size size) {
    final hole = Rect.fromCenter(
      center: size.center(Offset.zero),
      width: frame.width,
      height: frame.height,
    );
    canvas.drawPath(
      Path()
        ..fillType = PathFillType.evenOdd
        ..addRect(Offset.zero & size)
        ..addRect(hole),
      Paint()..color = _scrim,
    );
  }

  @override
  bool shouldRepaint(_ScrimPainter old) => old.frame != frame;
}

/// The camera screen: black in light and dark, close on the left, choose a
/// file on the right, a four-corner frame over [preview], and the shutter.
class CameraLayout extends StatelessWidget {
  const CameraLayout({
    super.key,
    required this.title,
    required this.hint,
    required this.chooseLabel,
    required this.shutterLabel,
    required this.closeLabel,
    required this.onClose,
    required this.onChoose,
    required this.onShoot,
    this.preview,
    this.action,
    this.reason,
    this.shape = idCardShape,
    this.progress,
    this.skipLabel,
    this.onSkip,
  });

  final String title;

  /// The line of bars that shows how far a run of documents has got, under
  /// the title (NH-541). Null: none.
  final Widget? progress;

  /// "Skip" under the shutter, on a document that is not required. Null:
  /// none.
  final String? skipLabel;
  final VoidCallback? onSkip;

  /// The frame's width over its height: [idCardShape], or [letterShape] for a
  /// page, which fills as much of the room as fits.
  final double shape;

  /// HR's own words for why a new photo is needed, above the hint: two lines
  /// at most, then "…" (NH-529). Null: no line.
  final String? reason;

  /// "Fit all four corners".
  final String hint;
  final String chooseLabel;
  final String shutterLabel;
  final String closeLabel;
  final VoidCallback onClose;
  final VoidCallback? onChoose;

  /// Null while a photo is being taken.
  final VoidCallback? onShoot;

  /// What the camera sees, filling the screen behind the frame.
  final Widget? preview;

  /// Takes the shutter's place when there is something else to do.
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final words = AppText.body(context).copyWith(fontSize: 16, color: _white);
    final block = Column(
      spacing: 18,
      children: [
        if (reason != null && reason!.isNotEmpty)
          Text(
            reason!,
            key: const Key('camera-reason'),
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.center,
            style: words,
          ),
        Semantics(
          liveRegion: true,
          child: Text(hint, textAlign: TextAlign.center, style: words),
        ),
        Pressable(
          onTap: onChoose,
          radius: 12,
          ink: _white,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 44),
            child: Center(
              widthFactor: 1,
              heightFactor: 1,
              child: Text(
                chooseLabel,
                style: words.copyWith(
                  decoration: TextDecoration.underline,
                  decorationColor: _white,
                ),
              ),
            ),
          ),
        ),
        action ??
            Opacity(
              opacity: onShoot == null ? 0.4 : 1,
              child: Pressable(
                onTap: onShoot,
                semanticLabel: shutterLabel,
                radius: 40,
                child: Container(
                  width: 80,
                  height: 80,
                  padding: const EdgeInsets.all(5),
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: Border.all(color: _white, width: 4),
                  ),
                  child: const DecoratedBox(
                    decoration: BoxDecoration(
                      color: _white,
                      shape: BoxShape.circle,
                    ),
                  ),
                ),
              ),
            ),
        if (onSkip != null && skipLabel != null)
          Pressable(
            key: const Key('camera-skip'),
            onTap: onSkip,
            radius: 12,
            ink: _white,
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 44, minWidth: 88),
              child: Center(
                widthFactor: 1,
                heightFactor: 1,
                child: Text(
                  skipLabel!,
                  style: words.copyWith(
                    decoration: TextDecoration.underline,
                    decorationColor: _white,
                  ),
                ),
              ),
            ),
          ),
      ],
    );
    final edges = MediaQuery.paddingOf(context);
    return ColoredBox(
      color: _night,
      child: Stack(
        fit: StackFit.expand,
        children: [
          ?preview,
          // The dark layer reaches the screen's own edges (NH-541 S-5): the
          // safe gaps at the top and bottom are part of it, so no lighter
          // strip shows there.
          SafeArea(
            top: false,
            bottom: false,
            child: LayoutBuilder(
              builder: (context, room) => Column(
                children: [
                  ColoredBox(
                    color: _scrim,
                    child: Padding(
                      padding: EdgeInsets.fromLTRB(18, edges.top + 10, 18, 8),
                      child: Column(
                        spacing: 10,
                        children: [
                          Row(
                            children: [
                              _Round(AppIcons.close, closeLabel, onClose),
                              Expanded(
                                child: Text(
                                  title,
                                  textAlign: TextAlign.center,
                                  style: AppText.label(context)
                                      .copyWith(fontSize: 16, color: _white),
                                ),
                              ),
                              _Round(AppIcons.fileText, chooseLabel, onChoose),
                            ],
                          ),
                          ?progress,
                        ],
                      ),
                    ),
                  ),
                  Expanded(
                    child: LayoutBuilder(
                      builder: (context, box) {
                        // The frame: as wide as fits between the edges, and
                        // no taller than the room.
                        final width = math.min(
                          math.max(0.0, box.maxWidth - 52),
                          box.maxHeight * shape,
                        );
                        final frame = Size(width, width / shape);
                        return CustomPaint(
                          painter: _ScrimPainter(frame),
                          child: Center(
                            child: SizedBox.fromSize(
                              size: frame,
                              child: const _Corners(),
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                  // With very large text the words scroll; the shutter,
                  // at the end, stays in view.
                  ConstrainedBox(
                    constraints: BoxConstraints(
                      maxHeight: room.maxHeight * 0.65,
                    ),
                    child: ColoredBox(
                      color: _scrim,
                      child: shape < 1
                          // An upright frame takes all the room the words
                          // leave, so the words take only what they need.
                          ? ListView(
                              shrinkWrap: true,
                              reverse: true,
                              padding: EdgeInsets.fromLTRB(
                                24,
                                24,
                                24,
                                28 + edges.bottom,
                              ),
                              children: [block],
                            )
                          : SingleChildScrollView(
                              reverse: true,
                              padding: EdgeInsets.fromLTRB(
                                24,
                                24,
                                24,
                                28 + edges.bottom,
                              ),
                              child: block,
                            ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _Round extends StatelessWidget {
  const _Round(this.icon, this.label, this.onTap);

  final IconData icon;
  final String label;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => Pressable(
    onTap: onTap,
    semanticLabel: label,
    radius: 22,
    ink: _white,
    child: Container(
      width: 44,
      height: 44,
      alignment: Alignment.center,
      decoration: const BoxDecoration(
        color: Color(0x29FFFFFF),
        shape: BoxShape.circle,
      ),
      child: Icon(icon, size: 22, color: _white),
    ),
  );
}

/// Four white corners that breathe gently. Still with reduced motion.
class _Corners extends StatefulWidget {
  const _Corners();

  @override
  State<_Corners> createState() => _CornersState();
}

class _CornersState extends State<_Corners>
    with SingleTickerProviderStateMixin {
  late final _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 900),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (Motion.reduced(context)) {
      _controller.value = 0;
    } else if (!_controller.isAnimating) {
      _controller.repeat(reverse: true);
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => CustomPaint(
    painter: _CornerPainter(
      CurvedAnimation(parent: _controller, curve: Curves.easeInOut),
    ),
  );
}

class _CornerPainter extends CustomPainter {
  _CornerPainter(this.breath) : super(repaint: breath);

  final Animation<double> breath;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = _white.withValues(alpha: 1 - 0.3 * breath.value)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 4;
    // A dark edge under the white, so the corners show on a white page.
    final edge = Paint()
      ..color = const Color(0x99000000)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 8
      ..strokeCap = StrokeCap.round;
    final scale = 1 + 0.14 * breath.value;
    final corner = Path()
      ..moveTo(2, 38)
      ..lineTo(2, 16)
      ..arcToPoint(const Offset(16, 2), radius: const Radius.circular(14))
      ..lineTo(38, 2);
    for (final (x, y, sx, sy) in [
      (0.0, 0.0, 1.0, 1.0),
      (size.width, 0.0, -1.0, 1.0),
      (0.0, size.height, 1.0, -1.0),
      (size.width, size.height, -1.0, -1.0),
    ]) {
      canvas
        ..save()
        ..translate(x, y)
        ..scale(sx, sy)
        // Each 38 square swells about its own middle.
        ..translate(19, 19)
        ..scale(scale)
        ..translate(-19, -19)
        ..drawPath(corner, edge)
        ..drawPath(corner, paint)
        ..restore();
    }
  }

  @override
  bool shouldRepaint(_CornerPainter old) => old.breath != breath;
}

/// The photo in its ID-card shape. While [scanning], a beam moves down it.
class PhotoCard extends StatefulWidget {
  const PhotoCard({
    super.key,
    required this.image,
    required this.label,
    this.scanning = false,
    this.shape = idCardShape,
  });

  final ImageProvider image;

  /// Width over height: [idCardShape], or [letterShape] for a page.
  final double shape;

  /// Read out: "The photo you took".
  final String label;
  final bool scanning;

  @override
  State<PhotoCard> createState() => _PhotoCardState();
}

class _PhotoCardState extends State<PhotoCard>
    with SingleTickerProviderStateMixin {
  late final _beam = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1200),
  );

  void _sync() {
    if (widget.scanning && !Motion.reduced(context)) {
      if (!_beam.isAnimating) _beam.repeat();
    } else {
      _beam.stop();
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _sync();
  }

  @override
  void didUpdateWidget(PhotoCard old) {
    super.didUpdateWidget(old);
    _sync();
  }

  @override
  void dispose() {
    _beam.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final accent = context.colors.accent;
    return AspectRatio(
      aspectRatio: widget.shape,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(12),
        child: ColoredBox(
          color: context.colors.fill,
          child: Stack(
            fit: StackFit.expand,
            children: [
              // Whole, never cropped: the person judges the corners here.
              Image(
                image: widget.image,
                fit: BoxFit.contain,
                semanticLabel: widget.label,
              ),
              if (widget.scanning && !Motion.reduced(context))
                LayoutBuilder(
                  builder: (context, room) => AnimatedBuilder(
                    animation: _beam,
                    builder: (context, beam) => Stack(
                      children: [
                        Positioned(
                          left: 0,
                          right: 0,
                          height: room.maxHeight * 0.34,
                          top:
                              room.maxHeight *
                              (-0.34 +
                                  1.34 *
                                      Curves.easeInOut.transform(_beam.value)),
                          child: beam!,
                        ),
                      ],
                    ),
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [
                            accent.withValues(alpha: 0),
                            accent.withValues(alpha: 0.55),
                          ],
                        ),
                        border: Border(
                          bottom: BorderSide(color: accent, width: 2),
                        ),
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

/// One line of a check, and whether it passed.
class CheckRow {
  const CheckRow(this.label, {required this.ok}) : unsure = false;

  /// Neither a tick nor a cross: it could not be told (not read, nothing to
  /// compare with).
  const CheckRow.unsure(this.label) : ok = false, unsure = true;

  final String label;
  final bool ok;
  final bool unsure;
}

/// Lines that turn from a small ring into a tick or a cross, one after another.
/// Show it when the answers are known; [onDone] is called after the last one.
class CheckList extends StatefulWidget {
  const CheckList({super.key, required this.rows, this.onDone});

  final List<CheckRow> rows;
  final VoidCallback? onDone;

  @override
  State<CheckList> createState() => _CheckListState();
}

class _CheckListState extends State<CheckList>
    with SingleTickerProviderStateMixin {
  /// A line starts every 0.6s, turns for 0.7s, then its mark pops in.
  static const _step = 600, _turn = 700, _pop = 450;

  late final int _length = _step * (widget.rows.length - 1) + _turn + _pop;
  late final _controller = AnimationController(
    vsync: this,
    duration: Duration(milliseconds: _length),
  );
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    if (Motion.reduced(context)) {
      _controller.value = 1;
      WidgetsBinding.instance.addPostFrameCallback((_) => _done());
    } else {
      _controller.forward().whenComplete(_done);
    }
  }

  void _done() {
    if (mounted) widget.onDone?.call();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
      decoration: BoxDecoration(
        color: c.card,
        borderRadius: BorderRadius.circular(22),
      ),
      child: AnimatedBuilder(
        animation: _controller,
        builder: (context, _) {
          final now = _controller.value * _length;
          return Column(
            children: [
              for (final (i, row) in widget.rows.indexed)
                _line(context, row, now - i * _step),
            ],
          );
        },
      ),
    );
  }

  /// [t]: milliseconds since this line started.
  Widget _line(BuildContext context, CheckRow row, double t) {
    final c = context.colors;
    final shown = Motion.ease.transform((t / 400).clamp(0, 1));
    final marked = t >= _turn;
    return Opacity(
      opacity: shown,
      child: Transform.translate(
        offset: Offset(0, 18 * (1 - shown)),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 48),
          child: Row(
            children: [
              SizedBox.square(
                dimension: 26,
                child: marked
                    ? Transform.scale(
                        scale:
                            0.2 +
                            0.8 *
                                Motion.spring.transform(
                                  ((t - _turn) / _pop).clamp(0, 1),
                                ),
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: row.unsure
                                ? c.subtle
                                : row.ok
                                ? const Color(0xFF0F7B3F)
                                : const Color(0xFFC4320A),
                          ),
                          child: Center(
                            child: Icon(
                              row.unsure
                                  ? AppIcons.info
                                  : row.ok
                                  ? AppIcons.check
                                  : AppIcons.close,
                              size: 16,
                              color: _white,
                            ),
                          ),
                        ),
                      )
                    : const Center(child: AppSpinner(size: 20)),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  row.label,
                  style: AppText.label(context).copyWith(
                    fontSize: 16,
                    color: marked && !row.ok && !row.unsure ? c.warn : c.ink,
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

/// The big ring and one word while something is on its way.
class SendingView extends StatelessWidget {
  const SendingView({super.key, required this.label});

  final String label;

  @override
  Widget build(BuildContext context) => Center(
    child: Semantics(
      liveRegion: true,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        spacing: 18,
        children: [
          AppSpinner(size: 96, color: context.colors.accentInk),
          Text(label, style: AppText.heading(context)),
        ],
      ),
    ),
  );
}

/// The big round tick that pops in: "all done". Used by [SentView] and by a
/// list with nothing left in it.
class BigTick extends StatefulWidget {
  const BigTick({super.key});

  @override
  State<BigTick> createState() => _BigTickState();
}

class _BigTickState extends State<BigTick> with SingleTickerProviderStateMixin {
  late final _pop = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 600),
  );
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    Motion.reduced(context) ? _pop.value = 1 : _pop.forward();
  }

  @override
  void dispose() {
    _pop.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return ExcludeSemantics(
      child: AnimatedBuilder(
        animation: _pop,
        builder: (context, child) => Opacity(
          opacity: _pop.value,
          child: Transform.scale(
            scale: 0.2 + 0.8 * Motion.spring.transform(_pop.value),
            child: child,
          ),
        ),
        child: Container(
          width: 120,
          height: 120,
          alignment: Alignment.center,
          decoration: BoxDecoration(color: c.accent, shape: BoxShape.circle),
          child: Icon(AppIcons.check, size: 62, color: c.onAccent),
        ),
      ),
    );
  }
}

/// The big tick that pops in, "Sent", one line, and Done at the bottom.
/// Give it the whole screen or a height.
class SentView extends StatefulWidget {
  const SentView({
    super.key,
    required this.title,
    required this.line,
    required this.buttonLabel,
    required this.onDone,
  });

  final String title;
  final String line;
  final String buttonLabel;
  final VoidCallback onDone;

  @override
  State<SentView> createState() => _SentViewState();
}

class _SentViewState extends State<SentView> {
  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(24),
              child: Semantics(
                liveRegion: true,
                child: Column(
                  spacing: 18,
                  children: [
                    const BigTick(),
                    Text(widget.title, style: AppText.title(context)),
                    Text(
                      widget.line,
                      textAlign: TextAlign.center,
                      style: AppText.body(context)
                          .copyWith(fontSize: 16, color: c.subtle),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
        Padding(
          padding: EdgeInsets.fromLTRB(
            18,
            0,
            18,
            MediaQuery.paddingOf(context).bottom + 18,
          ),
          child: BigButton(label: widget.buttonLabel, onPressed: widget.onDone),
        ),
      ],
    );
  }
}
