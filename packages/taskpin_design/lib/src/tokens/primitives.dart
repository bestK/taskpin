// Layer 1 of 3 — PRIMITIVES.
//
// Raw colour values for the "Calibrated Instrument Bay" palette:
//   - Dark ("Machined Graphite"): mineral charcoal ground (#131518), machined
//     panel (#1A1D21), recessed instrument well (#0E1013), crisp hairline rules.
//   - Light ("Cool Drafting Paper"): technical paper ground (#ECEFF3), matte
//     white panel (#FFFFFF), recessed well (#E4E8EE), graphite rules.
//   - Accent ("Instrument Petrol"): #2EB3CC (dark) / #0B6B7F (light) —
//     orthogonal to green/amber/red status signals.
//
// Widget code must not import this file; it reads `semantic.dart` through
// `TaskPinTheme`.
//
// Together with bar_tokens.dart this is the only file in the package that may
// contain `Color(0x...)` literals. Enforced by test/no_raw_colors_test.dart.

import 'dart:ui' show Color;

/// Raw palette. Each name is `<theme><role>` with the semantic token in the
/// comment. Alpha-composited colours keep their alpha byte.
class TpPrimitives {
  const TpPrimitives._();

  // -- Shared ---------------------------------------------------------------

  /// Modal backdrop, both themes. `smoke`.
  static const Color smoke = Color(0x99000000);

  /// Pure white.
  static const Color white = Color(0xFFFFFFFF);

  /// Pure black. Kept for Material shadows.
  static const Color black = Color(0xFF000000);

  /// Taskbar colour behind the detail-page preview strip, dark taskbar.
  static const Color taskbarPreviewDark = Color(0xFF14171C);

  /// Taskbar colour behind the detail-page preview strip, light taskbar.
  static const Color taskbarPreviewLight = Color(0xFFE7ECF2);

  // -- Simulated taskbar surfaces (independent of app theme) ----------------

  static const Color taskbarDarkSurface = Color(0xFF14171C);
  static const Color taskbarDarkSegment = Color(0xFF1D2129);
  static const Color taskbarDarkSegmentBorder = Color(0xFF2A303B);
  static const Color taskbarDarkDivider = Color(0xFF2A313C);
  static const Color taskbarDarkTrayMuted = Color(0xFFA3ACB9);
  static const Color taskbarDarkTrayLabel = Color(0xFF757E8C);
  static const Color taskbarDarkDefaultText = Color(0xFFE8ECF2);
  static const Color taskbarDarkDefaultLabel = Color(0xFF9EA7B3);

  static const Color taskbarLightSurface = Color(0xFFE7ECF2);
  static const Color taskbarLightSegment = Color(0xFFF4F7FA);
  static const Color taskbarLightSegmentBorder = Color(0xFFCFD7E2);
  static const Color taskbarLightDivider = Color(0xFFC7CFD9);
  static const Color taskbarLightTrayMuted = Color(0xFF424B57);
  static const Color taskbarLightTrayLabel = Color(0xFF646F7D);
  static const Color taskbarLightDefaultText = Color(0xFF161A20);
  static const Color taskbarLightDefaultLabel = Color(0xFF525C6A);

  // -- Legacy stage tokens (kept for migration compatibility) ---------------

  static const Color darkStageGlow = Color(0xFF1A1D21);
  static const Color darkStageMid = Color(0xFF131518);
  static const Color darkSpotlight = Color(0x00000000);

  static const Color lightStageGlow = Color(0xFFECEFF3);
  static const Color lightStageMid = Color(0xFFECEFF3);
  static const Color lightSpotlight = Color(0x00000000);

  static const Color darkSlabShadow = Color(0x52000000);
  static const Color lightSlabShadow = Color(0x14000000);
  static const Color slabHighlight = Color(0x0FFFFFFF);

  // -- Shared taskbar mock aliases ------------------------------------------

  static const Color taskbar = taskbarDarkSurface;
  static const Color taskbarLabel = taskbarDarkTrayLabel;
  static const Color taskbarMuted = taskbarDarkTrayMuted;
  static const Color taskbarPlaceholder = taskbarDarkDivider;
  static const Color taskbarChip = taskbarDarkSegment;
  static const Color taskbarChipBorder = taskbarDarkSegmentBorder;

  /// Low-saturation letter-avatar fills, indexed by name hash.
  static const List<Color> avatarFills = <Color>[
    Color(0xFFDCE6F7),
    Color(0xFFDDEEDF),
    Color(0xFFF6E3D7),
    Color(0xFFEAE2F6),
    Color(0xFFF4EBD3),
    Color(0xFFD9EDF0),
    Color(0xFFF4DDE4),
    Color(0xFFE6E7EA),
  ];

  /// Text on [avatarFills].
  static const Color avatarText = Color(0xFF161A20);

  // -- Dark ("Machined Graphite") -------------------------------------------

  static const Color darkBgWindow = Color(0xFF131518);
  static const Color darkBgCard = Color(0xFF1A1D21);
  static const Color darkBgCardSecondary = Color(0xFF0E1013);
  static const Color darkBgFlyout = Color(0xFF22262C);

  static const Color darkStrokeCard = Color(0xFF2A2F37);
  static const Color darkStrokeDivider = Color(0xFF22262D);
  static const Color darkStrokeStrong = Color(0xFF414955);

  static const Color darkControlFill = Color(0xFF22262C);
  static const Color darkControlFillHover = Color(0xFF2B3038);
  static const Color darkControlFillPressed = Color(0xFF181B1F);
  static const Color darkControlFillInputActive = Color(0xFF111316);
  static const Color darkControlStroke = Color(0xFF323842);
  static const Color darkControlStrokeBottom = Color(0xFF3C4450);
  static const Color darkControlStrokeStrong = Color(0xFF4E5866);

  static const Color darkSubtleHover = Color(0x14FFFFFF);
  static const Color darkSubtlePressed = Color(0x0AFFFFFF);

  static const Color darkTextPrimary = Color(0xFFEEF1F5);
  static const Color darkTextSecondary = Color(0xFF9AA3B0);
  static const Color darkTextTertiary = Color(0xFF737D8C);
  static const Color darkTextDisabled = Color(0xFF505864);

  static const Color darkAccentFill = Color(0xFF2EB3CC);
  static const Color darkAccentFillHover = Color(0xFF41C2DA);
  static const Color darkAccentOnFill = Color(0xFF091013);
  static const Color darkAccentText = Color(0xFF47C3DA);

  static const Color darkStatusSuccess = Color(0xFF38C97E);
  static const Color darkStatusCaution = Color(0xFFE8AE38);
  static const Color darkStatusCritical = Color(0xFFF26363);
  static const Color darkStatusNeutral = Color(0xFF7D8796);

  static const Color darkNavActive = Color(0xFF1C2B31);
  static const Color darkNavActiveText = Color(0xFFEEF1F5);

  /// Keyboard focus ring, inner 1px (matches dark window ground).
  static const Color darkFocusInner = Color(0xFF131518);

  // -- Light ("Cool Drafting Paper") ----------------------------------------

  static const Color lightBgWindow = Color(0xFFECEFF3);
  static const Color lightBgCard = Color(0xFFFFFFFF);
  static const Color lightBgCardSecondary = Color(0xFFE4E8EE);
  static const Color lightBgFlyout = Color(0xFFFFFFFF);

  static const Color lightStrokeCard = Color(0xFFD5DCE4);
  static const Color lightStrokeDivider = Color(0xFFDFE5EC);
  static const Color lightStrokeStrong = Color(0xFFAAB5C2);

  static const Color lightControlFill = Color(0xFFF7F9FB);
  static const Color lightControlFillHover = Color(0xFFEDF1F6);
  static const Color lightControlFillPressed = Color(0xFFE2E8F0);
  static const Color lightControlFillInputActive = Color(0xFFFFFFFF);
  static const Color lightControlStroke = Color(0xFFCBD3DD);
  static const Color lightControlStrokeBottom = Color(0xFFB2BDCB);
  static const Color lightControlStrokeStrong = Color(0xFF8D99A8);

  static const Color lightSubtleHover = Color(0x0F131A24);
  static const Color lightSubtlePressed = Color(0x1A131A24);

  static const Color lightTextPrimary = Color(0xFF161A20);
  static const Color lightTextSecondary = Color(0xFF4F5966);
  static const Color lightTextTertiary = Color(0xFF6B7685);
  static const Color lightTextDisabled = Color(0xFF9BA5B2);

  static const Color lightAccentFill = Color(0xFF0B6B7F);
  static const Color lightAccentFillHover = Color(0xFF085768);
  static const Color lightAccentOnFill = Color(0xFFFFFFFF);
  static const Color lightAccentText = Color(0xFF0B6B7F);

  static const Color lightStatusSuccess = Color(0xFF16794B);
  static const Color lightStatusCaution = Color(0xFF9E6600);
  static const Color lightStatusCritical = Color(0xFFC42B2B);
  static const Color lightStatusNeutral = Color(0xFF6E7785);

  static const Color lightNavActive = Color(0xFFDDEBF0);
  static const Color lightNavActiveText = Color(0xFF0B6B7F);

  /// Keyboard focus ring, inner 1px (matches light window ground).
  static const Color lightFocusInner = Color(0xFFECEFF3);
}
