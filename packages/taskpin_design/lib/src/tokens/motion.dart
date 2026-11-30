// Motion durations, curves and the reduced-motion contract.
//
// Zero-ceremony motion: fast hover/press (83ms), smooth expand/toggle (167ms),
// crisp overlay/drawer transitions (220ms). No idle spotlight drift, no
// theatrical entrance lifts, no spring bounce.
//
// Components must call [resolve] or [resolveCurve] so that
// `MediaQuery.disableAnimations` is honoured.

import 'package:flutter/animation.dart';
import 'package:flutter/scheduler.dart' show TickerProvider;
import 'package:flutter/widgets.dart';

/// Motion scale.
class TpMotion {
  const TpMotion._();

  /// Hover and press colour changes.
  static const Duration fast = Duration(milliseconds: 83);

  /// Expand, switch toggle, fade.
  static const Duration base = Duration(milliseconds: 167);

  /// Drawers, dialogs, panel transitions.
  static const Duration slow = Duration(milliseconds: 220);

  /// Deprecated legacy stage constants (collapsed to zero ceremony).
  static const Duration entrance = Duration.zero;
  static const Duration stagger = Duration.zero;
  static const Duration drift = Duration.zero;

  /// Colour changes use a linear curve.
  static const Curve linear = Curves.linear;

  /// Expand, switch toggle, and fade.
  static const Curve standard = Cubic(0.0, 0.0, 0.0, 1.0);

  /// Drawers and dialogs. Same curve as [standard].
  static const Curve decelerate = Cubic(0.0, 0.0, 0.0, 1.0);

  /// Legacy aliases mapped to [standard] (no overshoot).
  static const Curve stage = standard;
  static const Curve spring = standard;

  /// Whether the platform has asked for reduced motion.
  static bool reduced(BuildContext context) =>
      MediaQuery.disableAnimationsOf(context);

  /// Collapse a duration to zero when reduced motion is requested.
  static Duration resolve(BuildContext context, Duration duration) =>
      reduced(context) ? Duration.zero : duration;

  /// Collapse a curve to linear when reduced motion is requested.
  static Curve resolveCurve(BuildContext context, Curve curve) =>
      reduced(context) ? Curves.linear : curve;

  /// An [AnimationController] whose duration respects reduced motion.
  static AnimationController controller(
    TickerProvider vsync, {
    required BuildContext context,
    required Duration duration,
    double value = 0.0,
  }) =>
      AnimationController(
        vsync: vsync,
        duration: resolve(context, duration),
        value: value,
      );
}
