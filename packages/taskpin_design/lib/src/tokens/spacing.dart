// Spacing scale (4 px base) and compact desktop instrument control sizes.

import 'package:flutter/painting.dart';

/// Spacing values. Use these instead of bare doubles in padding and gaps.
class TpSpacing {
  const TpSpacing._();

  static const double s2 = 2;
  static const double s4 = 4;
  static const double s6 = 6;
  static const double s8 = 8;
  static const double s12 = 12;
  static const double s16 = 16;
  static const double s20 = 20;
  static const double s24 = 24;
  static const double s30 = 30;
  static const double s32 = 32;
  static const double s36 = 36;
  static const double s40 = 40;
  static const double s48 = 48;

  /// Every step, in order.
  static const List<double> steps = <double>[
    s2, s4, s6, s8, s12, s16, s20, s24, s30, s32, s36, s40, s48,
  ];

  /// Between adjacent buttons.
  static const double buttonGap = s8;

  /// Between a label and the control below it.
  static const double headerGap = s8;

  /// Between two content blocks.
  static const double blockGap = s12;

  /// Inside panels, cards and dialogs.
  static const double surfacePadding = s16;

  /// Between stacked settings rows/cards in a section.
  static const double settingsCardGap = s4;

  /// Above a settings section header.
  static const double sectionTop = s20;

  /// Below a settings section header.
  static const double sectionBottom = s8;

  /// Page side margin when the window is narrower than 1000.
  static const double pageMarginNarrow = s20;

  /// Page side margin otherwise.
  static const double pageMarginWide = s24;

  /// Maximum width of centered page content (Market / Settings).
  static const double pageMaxWidth = 1080;

  static const EdgeInsets cardPadding = EdgeInsets.all(surfacePadding);
  static const EdgeInsets controlPadding =
      EdgeInsets.symmetric(horizontal: s12);
}

/// Compact desktop instrument component dimensions.
class TpControlSize {
  const TpControlSize._();

  /// Standard buttons, inputs, selects.
  static const double control = 32;

  /// Dense toolbar buttons and inline controls.
  static const double controlCompact = 28;

  /// Single-line list / roster row.
  static const double listRow = 48;

  /// Two-line list row (title + subtitle).
  static const double listRowTwoLine = 60;

  /// Compact settings row/card minimum height.
  static const double settingsCardMin = 48;

  /// Navigation rail item height.
  static const double navItem = 36;

  /// Expanded left navigation rail width.
  static const double navWidth = 164;

  /// Collapsed left navigation rail width (icons only).
  static const double navCompactWidth = 52;

  /// Window width below which [TpNavRail] collapses to icons only.
  static const double navCollapseBreakpoint = 1040;

  /// Toolbar height.
  static const double titleBar = 32;

  /// Compact switch width.
  static const double switchWidth = 36;

  /// Compact switch height.
  static const double switchHeight = 20;

  /// Switch knob diameter.
  static const double switchKnob = 14;

  /// Legacy top nav bar height (kept for migration compatibility).
  static const double topNav = 44;

  /// Standard square icon button edge.
  static const double iconButton = 32;

  /// Compact square icon button edge.
  static const double iconButtonCompact = 28;

  /// Width of a settings card below which the trailing control wraps.
  static const double settingsCardWrapWidth = 440;

  /// Minimum width of a settings card trailing control.
  static const double settingsTrailingMinWidth = 120;
}
