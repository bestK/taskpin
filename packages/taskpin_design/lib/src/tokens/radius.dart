// Corner radii — machined instrument hierarchy.
//
// segment 4: taskbar hover plates, inner segmented tabs.
// control 6: buttons, inputs, selects, tooltips, nav items.
// card 8: panels, list groups, taskbar stage bezel.
// overlay 10: menus, popovers, dialogs.
// pill 999: switches and status dots only.
// Windows taskbar segments are square; those values live in `bar_tokens.dart`.

import 'dart:ui' show Radius;

import 'package:flutter/painting.dart';

/// Radius values and their `BorderRadius` forms.
class TpRadius {
  const TpRadius._();

  static const double controlValue = 6;
  static const double cardValue = 8;
  static const double overlayValue = 10;
  static const double windowValue = 8;

  /// The taskbar stage bezel and the individual segment plates inside it.
  static const double slabValue = 8;
  static const double segmentValue = 4;

  /// Fully rounded. Used for switches and status pills/dots.
  static const double pill = 999;

  /// Buttons, inputs, selects, tooltips, nav items.
  static const BorderRadius control =
      BorderRadius.all(Radius.circular(controlValue));

  /// Panels, cards, list groups.
  static const BorderRadius card = BorderRadius.all(Radius.circular(cardValue));

  /// Menus, flyouts, dialogs.
  static const BorderRadius overlay =
      BorderRadius.all(Radius.circular(overlayValue));

  /// Switches and pills.
  static const BorderRadius chip = BorderRadius.all(Radius.circular(pill));

  /// Taskbar stage bezel.
  static const BorderRadius slab = BorderRadius.all(Radius.circular(slabValue));

  /// One segment plate inside the taskbar stage or segmented control.
  static const BorderRadius segment =
      BorderRadius.all(Radius.circular(segmentValue));

  /// No radius.
  static const BorderRadius none = BorderRadius.zero;

  /// Windows taskbar segment. Frozen — see `bar_tokens.dart`.
  static const double barWindows = 0;

  /// macOS menu-bar segment. Frozen — see `bar_tokens.dart`.
  static const double barMacOS = 6;
}
