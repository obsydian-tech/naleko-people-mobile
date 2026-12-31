import 'package:material_ui/material_ui.dart';

/// Movement rules (PH-01): every tap answers, but nothing moves when the
/// phone asks for reduced motion.
class Motion {
  /// The quick springy curve for presses and the tab blob.
  static const spring = Cubic(0.32, 1.35, 0.5, 1);

  /// The calm curve for sheets and screen changes.
  static const ease = Cubic(0.32, 0.72, 0, 1);

  /// True when the phone asks for less movement. Android sets "remove
  /// animations" (disableAnimations); iPhone sets "Reduce Motion"
  /// (reduceMotion). Either one counts.
  static bool reduced(BuildContext context) =>
      (MediaQuery.maybeDisableAnimationsOf(context) ?? false) ||
      (MediaQuery.maybeReduceMotionOf(context) ?? false);

  /// [normal] normally, [Duration.zero] when the phone asks for less movement.
  static Duration of(BuildContext context, Duration normal) =>
      reduced(context) ? Duration.zero : normal;
}
