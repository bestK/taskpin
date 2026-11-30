// Layer 2 of 3 — SEMANTIC.
//
// Names a role, not a colour. Widget code reads these through `TaskPinTheme`.
// Every value comes from `primitives.dart`; this file has no literals.

import 'dart:ui' show Brightness, Color;

import 'primitives.dart';

/// Status kinds. `info` maps to `accent.text`; it is not a status colour.
enum TpStateKind {
  success,
  caution,
  critical,
  neutral,
  info,
}

/// Alpha of the tinted fill used by [TpStatusColors.subtleOf] and InfoBar.
const double kSubtleAlpha = 0.12;

/// Window and panel surfaces.
class TpBgColors {
  const TpBgColors({
    required this.window,
    required this.card,
    required this.cardSecondary,
    required this.flyout,
  });

  /// Window and navigation rail ground.
  final Color window;

  /// Primary panels, workspace panes, and list groups.
  final Color card;

  /// Recessed instrument wells: code blocks, log areas, segmented tracks.
  final Color cardSecondary;

  /// Menus, dropdowns, tooltips and dialogs.
  final Color flyout;
}

/// Panel and divider hairlines.
class TpStrokeColors {
  const TpStrokeColors({
    required this.card,
    required this.divider,
    required this.strong,
  });

  /// 1px panel/bezel outline.
  final Color card;

  /// 1px hairline between rows or split panes.
  final Color divider;

  /// Hovered or active bezel outline.
  final Color strong;
}

/// Button, input and switch surfaces.
class TpControlColors {
  const TpControlColors({
    required this.fill,
    required this.fillHover,
    required this.fillPressed,
    required this.fillInputActive,
    required this.stroke,
    required this.strokeBottom,
    required this.strokeStrong,
  });

  /// Resting background.
  final Color fill;
  final Color fillHover;
  final Color fillPressed;

  /// Input background while focused.
  final Color fillInputActive;

  /// Visible 1px outline.
  final Color stroke;

  /// Subtle bottom edge on standard buttons.
  final Color strokeBottom;

  /// Input resting bottom edge; switch off outline; checkbox outline.
  final Color strokeStrong;
}

/// Hover and pressed fills for elements without a border.
class TpSubtleColors {
  const TpSubtleColors({required this.hover, required this.pressed});

  final Color hover;
  final Color pressed;
}

/// Text colours, by descending emphasis.
class TpTextColors {
  const TpTextColors({
    required this.primary,
    required this.secondary,
    required this.tertiary,
    required this.disabled,
  });

  final Color primary;
  final Color secondary;

  /// Placeholders, units, and secondary metadata only.
  final Color tertiary;

  final Color disabled;
}

/// Accent colours ("Instrument Petrol"): orthogonal to status green/amber/red.
class TpAccentColors {
  const TpAccentColors({
    required this.fill,
    required this.fillHover,
    required this.onFill,
    required this.text,
  });

  /// Primary button, switch on, active rail indicator.
  final Color fill;

  /// [fill] on hover.
  final Color fillHover;

  /// Text and icons on [fill] (WCAG AA+ >= 6:1 in both themes).
  final Color onFill;

  /// Text-button label, links, and active rail icons.
  final Color text;
}

/// Status colours. [info] is `accent.text`, so [TpStateKind.info] reads as
/// accent text.
class TpStatusColors {
  const TpStatusColors({
    required this.success,
    required this.caution,
    required this.critical,
    required this.neutral,
    required this.info,
  });

  final Color success;
  final Color caution;
  final Color critical;
  final Color neutral;

  /// Equal to `accent.text`.
  final Color info;

  /// Base colour for [kind].
  Color colorOf(TpStateKind kind) {
    switch (kind) {
      case TpStateKind.success:
        return success;
      case TpStateKind.caution:
        return caution;
      case TpStateKind.critical:
        return critical;
      case TpStateKind.neutral:
        return neutral;
      case TpStateKind.info:
        return info;
    }
  }

  /// [colorOf] at [alpha] opacity, 12 % by default. Used as the InfoBar
  /// background and for status pills.
  Color subtleOf(TpStateKind kind, {double alpha = kSubtleAlpha}) =>
      colorOf(kind).withValues(alpha: alpha);
}

/// Manager-side simulated Windows taskbar backdrop palette.
///
/// Deliberately separate from [TaskPinTheme.brightness] because the OS taskbar
/// can be light or dark independently of the manager window, and separate from
/// frozen `TpBarColors` in `bar_tokens.dart` so native C++ parity stays intact.
class TpTaskbarSurfaceColors {
  const TpTaskbarSurfaceColors({
    required this.brightness,
    required this.surface,
    required this.segment,
    required this.segmentBorder,
    required this.divider,
    required this.trayMuted,
    required this.trayLabel,
    required this.defaultText,
    required this.defaultLabel,
  });

  final Brightness brightness;

  /// Simulated taskbar fill.
  final Color surface;

  /// Individual pinned strip segment fill (hover/selected plate).
  final Color segment;

  /// 1px outline around a segment plate.
  final Color segmentBorder;

  /// 1px separator between spans or segments.
  final Color divider;

  /// System tray clock/icons primary tone.
  final Color trayMuted;

  /// System tray date/secondary tone.
  final Color trayLabel;

  /// Default span text when the script does not specify a colour.
  final Color defaultText;

  /// Default muted/icon tone on the taskbar.
  final Color defaultLabel;

  static const TpTaskbarSurfaceColors dark = TpTaskbarSurfaceColors(
    brightness: Brightness.dark,
    surface: TpPrimitives.taskbarDarkSurface,
    segment: TpPrimitives.taskbarDarkSegment,
    segmentBorder: TpPrimitives.taskbarDarkSegmentBorder,
    divider: TpPrimitives.taskbarDarkDivider,
    trayMuted: TpPrimitives.taskbarDarkTrayMuted,
    trayLabel: TpPrimitives.taskbarDarkTrayLabel,
    defaultText: TpPrimitives.taskbarDarkDefaultText,
    defaultLabel: TpPrimitives.taskbarDarkDefaultLabel,
  );

  static const TpTaskbarSurfaceColors light = TpTaskbarSurfaceColors(
    brightness: Brightness.light,
    surface: TpPrimitives.taskbarLightSurface,
    segment: TpPrimitives.taskbarLightSegment,
    segmentBorder: TpPrimitives.taskbarLightSegmentBorder,
    divider: TpPrimitives.taskbarLightDivider,
    trayMuted: TpPrimitives.taskbarLightTrayMuted,
    trayLabel: TpPrimitives.taskbarLightTrayLabel,
    defaultText: TpPrimitives.taskbarLightDefaultText,
    defaultLabel: TpPrimitives.taskbarLightDefaultLabel,
  );

  /// Resolve by desired taskbar backdrop brightness.
  static TpTaskbarSurfaceColors of(Brightness brightness) =>
      brightness == Brightness.dark ? dark : light;
}

/// The complete semantic layer for one theme.
class TpSemanticColors {
  const TpSemanticColors({
    required this.bg,
    required this.stroke,
    required this.control,
    required this.subtle,
    required this.text,
    required this.accent,
    required this.status,
    required this.smoke,
    required this.focusInner,
    required this.navActive,
    required this.navActiveText,
    required this.taskbar,
    required this.taskbarLabel,
    required this.taskbarMuted,
    required this.taskbarPlaceholder,
    required this.taskbarChip,
    required this.taskbarChipBorder,
  });

  final TpBgColors bg;
  final TpStrokeColors stroke;
  final TpControlColors control;
  final TpSubtleColors subtle;
  final TpTextColors text;
  final TpAccentColors accent;
  final TpStatusColors status;

  /// Modal backdrop.
  final Color smoke;

  /// Keyboard focus ring inner line. The outer line is [TpTextColors.primary].
  final Color focusInner;

  /// Selected navigation item fill (`nav/active`).
  final Color navActive;

  /// Label on [navActive].
  final Color navActiveText;

  /// Default dark taskbar mock inside the manager window.
  final Color taskbar;
  final Color taskbarLabel;
  final Color taskbarMuted;
  final Color taskbarPlaceholder;
  final Color taskbarChip;
  final Color taskbarChipBorder;

  /// Keyboard focus ring outer line. Equal to `text.primary`.
  Color get focusOuter => text.primary;
}

/// Semantic colours, resolved per theme.
class TpSemantic {
  const TpSemantic._();

  static const TpSemanticColors dark = TpSemanticColors(
    bg: TpBgColors(
      window: TpPrimitives.darkBgWindow,
      card: TpPrimitives.darkBgCard,
      cardSecondary: TpPrimitives.darkBgCardSecondary,
      flyout: TpPrimitives.darkBgFlyout,
    ),
    stroke: TpStrokeColors(
      card: TpPrimitives.darkStrokeCard,
      divider: TpPrimitives.darkStrokeDivider,
      strong: TpPrimitives.darkStrokeStrong,
    ),
    control: TpControlColors(
      fill: TpPrimitives.darkControlFill,
      fillHover: TpPrimitives.darkControlFillHover,
      fillPressed: TpPrimitives.darkControlFillPressed,
      fillInputActive: TpPrimitives.darkControlFillInputActive,
      stroke: TpPrimitives.darkControlStroke,
      strokeBottom: TpPrimitives.darkControlStrokeBottom,
      strokeStrong: TpPrimitives.darkControlStrokeStrong,
    ),
    subtle: TpSubtleColors(
      hover: TpPrimitives.darkSubtleHover,
      pressed: TpPrimitives.darkSubtlePressed,
    ),
    text: TpTextColors(
      primary: TpPrimitives.darkTextPrimary,
      secondary: TpPrimitives.darkTextSecondary,
      tertiary: TpPrimitives.darkTextTertiary,
      disabled: TpPrimitives.darkTextDisabled,
    ),
    accent: TpAccentColors(
      fill: TpPrimitives.darkAccentFill,
      fillHover: TpPrimitives.darkAccentFillHover,
      onFill: TpPrimitives.darkAccentOnFill,
      text: TpPrimitives.darkAccentText,
    ),
    status: TpStatusColors(
      success: TpPrimitives.darkStatusSuccess,
      caution: TpPrimitives.darkStatusCaution,
      critical: TpPrimitives.darkStatusCritical,
      neutral: TpPrimitives.darkStatusNeutral,
      info: TpPrimitives.darkAccentText,
    ),
    smoke: TpPrimitives.smoke,
    focusInner: TpPrimitives.darkFocusInner,
    navActive: TpPrimitives.darkNavActive,
    navActiveText: TpPrimitives.darkNavActiveText,
    taskbar: TpPrimitives.taskbar,
    taskbarLabel: TpPrimitives.taskbarLabel,
    taskbarMuted: TpPrimitives.taskbarMuted,
    taskbarPlaceholder: TpPrimitives.taskbarPlaceholder,
    taskbarChip: TpPrimitives.taskbarChip,
    taskbarChipBorder: TpPrimitives.taskbarChipBorder,
  );

  static const TpSemanticColors light = TpSemanticColors(
    bg: TpBgColors(
      window: TpPrimitives.lightBgWindow,
      card: TpPrimitives.lightBgCard,
      cardSecondary: TpPrimitives.lightBgCardSecondary,
      flyout: TpPrimitives.lightBgFlyout,
    ),
    stroke: TpStrokeColors(
      card: TpPrimitives.lightStrokeCard,
      divider: TpPrimitives.lightStrokeDivider,
      strong: TpPrimitives.lightStrokeStrong,
    ),
    control: TpControlColors(
      fill: TpPrimitives.lightControlFill,
      fillHover: TpPrimitives.lightControlFillHover,
      fillPressed: TpPrimitives.lightControlFillPressed,
      fillInputActive: TpPrimitives.lightControlFillInputActive,
      stroke: TpPrimitives.lightControlStroke,
      strokeBottom: TpPrimitives.lightControlStrokeBottom,
      strokeStrong: TpPrimitives.lightControlStrokeStrong,
    ),
    subtle: TpSubtleColors(
      hover: TpPrimitives.lightSubtleHover,
      pressed: TpPrimitives.lightSubtlePressed,
    ),
    text: TpTextColors(
      primary: TpPrimitives.lightTextPrimary,
      secondary: TpPrimitives.lightTextSecondary,
      tertiary: TpPrimitives.lightTextTertiary,
      disabled: TpPrimitives.lightTextDisabled,
    ),
    accent: TpAccentColors(
      fill: TpPrimitives.lightAccentFill,
      fillHover: TpPrimitives.lightAccentFillHover,
      onFill: TpPrimitives.lightAccentOnFill,
      text: TpPrimitives.lightAccentText,
    ),
    status: TpStatusColors(
      success: TpPrimitives.lightStatusSuccess,
      caution: TpPrimitives.lightStatusCaution,
      critical: TpPrimitives.lightStatusCritical,
      neutral: TpPrimitives.lightStatusNeutral,
      info: TpPrimitives.lightAccentText,
    ),
    smoke: TpPrimitives.smoke,
    focusInner: TpPrimitives.lightFocusInner,
    navActive: TpPrimitives.lightNavActive,
    navActiveText: TpPrimitives.lightNavActiveText,
    taskbar: TpPrimitives.taskbar,
    taskbarLabel: TpPrimitives.taskbarLabel,
    taskbarMuted: TpPrimitives.taskbarMuted,
    taskbarPlaceholder: TpPrimitives.taskbarPlaceholder,
    taskbarChip: TpPrimitives.taskbarChip,
    taskbarChipBorder: TpPrimitives.taskbarChipBorder,
  );

  /// Resolve by brightness flag.
  static TpSemanticColors of(bool isDark) => isDark ? dark : light;
}
