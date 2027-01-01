import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import 'icons.dart';
import 'motion.dart';
import 'parts.dart';
import 'theme.dart';

/// Something someone said. Yours stand on the right in the company colour.
class ChatBubble extends StatelessWidget {
  const ChatBubble(this.text, {super.key, this.mine = false, this.icon});

  final String text;
  final bool mine;

  /// Before the words, such as for a file.
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final fg = mine ? c.onAccent : c.ink;
    return _Bubble(
      mine: mine,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        spacing: 10,
        children: [
          if (icon != null) Icon(icon, size: 22, color: fg),
          Flexible(
            child: Text(
              text,
              style: AppText.body(context).copyWith(fontSize: 16, color: fg),
            ),
          ),
        ],
      ),
    );
  }
}

class _Bubble extends StatelessWidget {
  const _Bubble({required this.child, this.mine = false});

  final Widget child;
  final bool mine;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final corner = mine ? Alignment.bottomRight : Alignment.bottomLeft;
    return Align(
      alignment: mine ? Alignment.centerRight : Alignment.centerLeft,
      child: FractionallySizedBox(
        widthFactor: 0.8,
        alignment: corner,
        child: Align(
          alignment: corner,
          child: _PopIn(
            from: corner,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 11),
              decoration: BoxDecoration(
                color: mine ? c.accent : c.card,
                borderRadius: BorderRadius.circular(22),
              ),
              child: child,
            ),
          ),
        ),
      ),
    );
  }
}

/// Grows from a corner the first time it is shown.
class _PopIn extends StatelessWidget {
  const _PopIn({required this.child, required this.from});

  final Widget child;
  final Alignment from;

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder(
    tween: Tween(begin: 0.0, end: 1.0),
    duration: Motion.of(context, const Duration(milliseconds: 400)),
    curve: Motion.spring,
    builder: (context, t, child) => Opacity(
      opacity: t.clamp(0, 1),
      child: Transform.scale(
        scale: 0.5 + 0.5 * t,
        alignment: from,
        child: child,
      ),
    ),
    child: child,
  );
}

/// Turns [duration] over and over for the parts that keep moving, and stands
/// still with reduced motion.
class _Loop extends StatefulWidget {
  const _Loop({required this.duration, required this.builder});

  final Duration duration;
  final Widget Function(BuildContext context, double t) builder;

  @override
  State<_Loop> createState() => _LoopState();
}

class _LoopState extends State<_Loop> with SingleTickerProviderStateMixin {
  late final _controller = AnimationController(
    vsync: this,
    duration: widget.duration,
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (Motion.reduced(context)) {
      _controller
        ..stop()
        ..value = 0;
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
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: _controller,
    builder: (context, _) => widget.builder(context, _controller.value),
  );
}

/// Three hopping dots while the other person is writing.
class TypingBubble extends StatelessWidget {
  const TypingBubble({super.key, required this.label});

  /// Read out, such as "HR is writing".
  final String label;

  @override
  Widget build(BuildContext context) => Semantics(
    label: label,
    liveRegion: true,
    child: _Bubble(
      child: SizedBox(
        height: 22,
        child: _Loop(
          duration: const Duration(seconds: 1),
          builder: (context, t) => Row(
            mainAxisSize: MainAxisSize.min,
            spacing: 4,
            children: [
              for (var i = 0; i < 3; i++)
                Transform.translate(
                  offset: Offset(0, -4 * _hop((t - i * 0.15) % 1)),
                  child: Container(
                    width: 7,
                    height: 7,
                    decoration: BoxDecoration(
                      color: context.colors.subtle,
                      shape: BoxShape.circle,
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    ),
  );

  /// Up by 40% of the time, then back down.
  static double _hop(double t) =>
      Curves.easeInOut.transform(t < 0.4 ? t / 0.4 : (1 - t) / 0.6);
}

/// Where a message is typed, with a round send button.
class MessageBox extends StatefulWidget {
  const MessageBox({
    super.key,
    required this.label,
    required this.sendLabel,
    required this.controller,
    required this.onSend,
  });

  final String label;
  final String sendLabel;
  final TextEditingController controller;

  /// Null while something is being sent.
  final ValueChanged<String>? onSend;

  @override
  State<MessageBox> createState() => _MessageBoxState();
}

class _MessageBoxState extends State<MessageBox> {
  void _send() {
    final text = widget.controller.text.trim();
    if (text.isNotEmpty) widget.onSend?.call(text);
  }

  @override
  Widget build(BuildContext context) => Row(
    crossAxisAlignment: CrossAxisAlignment.end,
    spacing: 8,
    children: [
      Expanded(
        child: Container(
          constraints: const BoxConstraints(minHeight: 48),
          padding: const EdgeInsets.symmetric(horizontal: 16),
          decoration: BoxDecoration(
            color: context.colors.card,
            borderRadius: BorderRadius.circular(24),
          ),
          child: _MessageField(
            label: widget.label,
            controller: widget.controller,
          ),
        ),
      ),
      RoundButton(
        icon: AppIcons.arrowUp,
        label: widget.sendLabel,
        size: 48,
        accent: true,
        onTap: widget.onSend == null ? null : _send,
      ),
    ],
  );
}

class _MessageField extends StatelessWidget {
  const _MessageField({required this.label, required this.controller});

  final String label;
  final TextEditingController controller;

  @override
  Widget build(BuildContext context) => TextField(
    controller: controller,
    minLines: 1,
    maxLines: 5,
    textCapitalization: TextCapitalization.sentences,
    cursorColor: context.colors.accentInk,
    style: AppText.body(context),
    decoration: InputDecoration(
      isCollapsed: true,
      border: InputBorder.none,
      contentPadding: const EdgeInsets.symmetric(vertical: 12.5),
      hintText: label,
      hintStyle: AppText.body(context).copyWith(color: context.colors.subtle),
    ),
  );
}

/// Batsi's box: add a document, ask, send. The send button stops the answer
/// while [busy].
class AskBox extends StatelessWidget {
  const AskBox({
    super.key,
    required this.label,
    required this.controller,
    required this.addLabel,
    required this.sendLabel,
    required this.stopLabel,
    required this.onAdd,
    required this.onSend,
    required this.onStop,
    this.busy = false,
  });

  final String label;
  final TextEditingController controller;
  final String addLabel;
  final String sendLabel;
  final String stopLabel;
  final VoidCallback? onAdd;
  final ValueChanged<String> onSend;
  final VoidCallback onStop;
  final bool busy;

  void _send() {
    final text = controller.text.trim();
    if (text.isNotEmpty) onSend(text);
  }

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(6),
    decoration: BoxDecoration(
      color: context.colors.card,
      borderRadius: BorderRadius.circular(30),
      boxShadow: const [
        BoxShadow(
          color: Color(0x14000000),
          blurRadius: 20,
          offset: Offset(0, 4),
        ),
      ],
    ),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.end,
      spacing: 8,
      children: [
        RoundButton(
          icon: AppIcons.paperclip,
          label: addLabel,
          clear: true,
          onTap: onAdd,
        ),
        Expanded(
          child: _MessageField(label: label, controller: controller),
        ),
        RoundButton(
          icon: busy ? AppIcons.stop : AppIcons.arrowUp,
          label: busy ? stopLabel : sendLabel,
          accent: true,
          onTap: busy ? onStop : _send,
        ),
      ],
    ),
  );
}

/// An answer in plain words, with no bubble round it.
///
/// With [typing] the words come in one by one (0.06 s a word, at most
/// [maxTyping] in all, so a long answer goes faster), the rest already taking
/// its place so nothing jumps. A tap shows all of it. With reduced motion the
/// whole answer is there at once. A screen reader hears the whole answer
/// once, never the words as they come (NH-547).
class AnswerText extends StatefulWidget {
  const AnswerText(
    this.text, {
    super.key,
    this.typing = false,
    this.onProgress,
    this.onDone,
    this.maxTyping = const Duration(seconds: 6),
  });

  final String text;
  final bool typing;

  /// Called as more words appear, so the list can follow them.
  final VoidCallback? onProgress;

  /// Called once, when every word is there (also on a tap).
  final VoidCallback? onDone;
  final Duration maxTyping;

  @override
  State<AnswerText> createState() => _AnswerTextState();
}

class _AnswerTextState extends State<AnswerText>
    with SingleTickerProviderStateMixin {
  AnimationController? _controller;
  late final List<String> _words = _split(widget.text);
  bool _finished = false;

  static List<String> _split(String text) =>
      RegExp(r'\S+\s*').allMatches(text).map((m) => m[0]!).toList();

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!widget.typing || _finished || _controller != null) return;
    if (Motion.reduced(context) || _words.isEmpty) {
      _finish();
      return;
    }
    final each = math.min(60, widget.maxTyping.inMilliseconds / _words.length);
    _controller =
        AnimationController(
            vsync: this,
            duration: Duration(milliseconds: (each * _words.length).ceil()),
          )
          ..addListener(() => widget.onProgress?.call())
          ..addStatusListener((status) {
            if (status == AnimationStatus.completed) _finish();
          })
          ..forward();
  }

  void _finish() {
    if (_finished) return;
    _finished = true;
    _controller?.stop();
    if (mounted) setState(() {});
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) widget.onDone?.call();
    });
  }

  @override
  void dispose() {
    _controller?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final style = AppText.body(context).copyWith(height: 1.5);
    if (!widget.typing || _finished) {
      return RiseIn(child: Text(widget.text, style: style));
    }
    final shown = ((_controller?.value ?? 0) * _words.length).floor();
    final ink = style.color ?? context.colors.ink;
    return Semantics(
      label: widget.text,
      liveRegion: true,
      child: ExcludeSemantics(
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: _finish,
          child: Text.rich(
            TextSpan(
              style: style,
              children: [
                for (var i = 0; i < _words.length; i++)
                  TextSpan(
                    text: _words[i],
                    style: TextStyle(
                      color: i < shown
                          ? ink
                          : i == shown
                          ? ink.withValues(alpha: 0.45)
                          : const Color(0x00000000),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// What is happening while an answer is made: the three circles turn, and a
/// light passes over the words.
class ThinkingLine extends StatelessWidget {
  const ThinkingLine(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final words = Text(
      text,
      style: AppText.strong(context).copyWith(fontSize: 16, color: c.ink),
    );
    return Semantics(
      liveRegion: true,
      child: Row(
        spacing: 12,
        children: [
          ExcludeSemantics(
            child: _Loop(
              duration: const Duration(milliseconds: 1400),
              builder: (context, t) => Transform.rotate(
                angle: 2 * math.pi * t,
                child: CustomPaint(
                  size: const Size.square(30),
                  painter: _Orb(t, c.accent),
                ),
              ),
            ),
          ),
          Flexible(
            child: Motion.reduced(context)
                ? words
                : _Loop(
                    duration: const Duration(milliseconds: 1600),
                    builder: (context, t) => ShaderMask(
                      blendMode: BlendMode.srcIn,
                      shaderCallback: (box) => LinearGradient(
                        colors: [c.subtle, c.ink, c.subtle],
                        stops: const [0.3, 0.5, 0.7],
                        tileMode: TileMode.clamp,
                        transform: _Slide(1.4 * t - 0.7),
                      ).createShader(box),
                      child: words,
                    ),
                  ),
          ),
        ],
      ),
    );
  }
}

class _Slide extends GradientTransform {
  const _Slide(this.by);

  final double by;

  @override
  Matrix4 transform(Rect bounds, {TextDirection? textDirection}) =>
      Matrix4.translationValues(bounds.width * by, 0, 0);
}

class _Orb extends CustomPainter {
  const _Orb(this.t, this.accent);

  final double t;
  final Color accent;

  @override
  void paint(Canvas canvas, Size size) {
    void dot(double x, double y, Color color, double late) {
      final beat = math.sin(math.pi * ((t * 1.4 - late) % 1));
      canvas.drawCircle(
        Offset(x + 7.5, y + 7.5),
        7.5 * (1 + 0.14 * beat),
        Paint()..color = color.withValues(alpha: 1 - 0.3 * beat),
      );
    }

    dot(0, 13, const Color(0xFFFF7A59), 0);
    dot(8, 0, accent, 0.2);
    dot(15, 13, const Color(0xFF2BB3A3), 0.4);
  }

  @override
  bool shouldRepaint(_Orb old) => old.t != t || old.accent != accent;
}

/// Something Batsi suggests. Nothing happens until a person approves it.
class SuggestionCard extends StatelessWidget {
  const SuggestionCard({
    super.key,
    required this.chip,
    required this.title,
    required this.detail,
    required this.approveLabel,
    required this.declineLabel,
    required this.onApprove,
    required this.onDecline,
  });

  final String chip;
  final String title;
  final String detail;
  final String approveLabel;
  final String declineLabel;
  final VoidCallback? onApprove;
  final VoidCallback? onDecline;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final large = MediaQuery.textScalerOf(context).scale(1) > 1.4;
    final approve = BigButton(
      label: approveLabel,
      small: true,
      onPressed: onApprove,
    );
    final decline = BigButton(
      label: declineLabel,
      small: true,
      style: BigButtonStyle.quiet,
      onPressed: onDecline,
    );
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: c.card,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(
          color: c.accentInk.withValues(alpha: 0.45),
          width: 1.5,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 12,
        children: [
          Align(
            alignment: Alignment.centerLeft,
            child: StatusChip(chip, icon: AppIcons.sparkles),
          ),
          Text(title, style: AppText.strong(context)),
          Text(detail, style: AppText.small(context)),
          if (large) ...[
            approve,
            decline,
          ] else
            Row(
              spacing: 8,
              children: [
                Expanded(flex: 14, child: approve),
                Expanded(flex: 10, child: decline),
              ],
            ),
        ],
      ),
    );
  }
}

/// Past chats under one heading, such as "Yesterday".
class ChatGroup {
  const ChatGroup(this.heading, this.chats);

  final String heading;
  final List<ChatEntry> chats;
}

class ChatEntry {
  const ChatEntry(this.title, {required this.onOpen, this.open = false});

  final String title;
  final VoidCallback onOpen;

  /// The one on the screen now.
  final bool open;
}

/// Past chats, from the left edge. Swipe left or tap beside it to close.
Future<void> showChatDrawer(
  BuildContext context, {
  required String closeLabel,
  required WidgetBuilder builder,
}) => showGeneralDialog<void>(
  context: context,
  barrierDismissible: true,
  barrierLabel: closeLabel,
  barrierColor: const Color(0x61000000),
  transitionDuration: Motion.of(context, const Duration(milliseconds: 400)),
  transitionBuilder: (context, animation, _, child) => SlideTransition(
    position: Tween(
      begin: const Offset(-1, 0),
      end: Offset.zero,
    ).animate(CurvedAnimation(parent: animation, curve: Motion.ease)),
    child: child,
  ),
  pageBuilder: (context, _, _) => Align(
    alignment: Alignment.centerLeft,
    child: FractionallySizedBox(
      widthFactor: 0.84,
      child: GestureDetector(
        onHorizontalDragEnd: (d) {
          if ((d.primaryVelocity ?? 0) < -300) Navigator.of(context).maybePop();
        },
        child: Material(
          color: context.colors.background,
          child: SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(14, 14, 14, 12),
              child: Builder(builder: builder),
            ),
          ),
        ),
      ),
    ),
  ),
);

/// What is inside the drawer: a new chat, a search box, and past chats.
class ChatDrawer extends StatelessWidget {
  const ChatDrawer({
    super.key,
    required this.newLabel,
    required this.onNew,
    required this.search,
    required this.groups,
    this.foot,
  });

  final String newLabel;
  final VoidCallback onNew;

  /// A [SearchBox].
  final Widget search;
  final List<ChatGroup> groups;
  final Widget? foot;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 12,
      children: [
        BigButton(label: newLabel, icon: AppIcons.write, onPressed: onNew),
        search,
        Expanded(
          child: ListView(
            padding: EdgeInsets.zero,
            children: [
              for (final group in groups) ...[
                Padding(
                  padding: const EdgeInsets.fromLTRB(10, 12, 10, 4),
                  child: Semantics(
                    header: true,
                    child: Text(group.heading, style: AppText.small(context)),
                  ),
                ),
                for (final chat in group.chats)
                  Pressable(
                    onTap: chat.onOpen,
                    selected: chat.open,
                    haptic: false,
                    radius: 12,
                    child: Container(
                      constraints: const BoxConstraints(minHeight: 46),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 8,
                      ),
                      alignment: Alignment.centerLeft,
                      decoration: BoxDecoration(
                        color: chat.open ? c.fill : null,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Text(
                        chat.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppText.body(context).copyWith(fontSize: 16),
                      ),
                    ),
                  ),
              ],
            ],
          ),
        ),
        ?foot,
      ],
    );
  }
}
