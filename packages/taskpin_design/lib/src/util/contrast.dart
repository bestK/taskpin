// WCAG contrast ratio helpers for checking user-authored Lua strip colours
// against simulated Windows taskbar backdrops (Dark or Light).
//
// Pure colour math: no literals, no Flutter widget dependencies.

import 'dart:ui' show Color;

import '../models/bar_span.dart';

/// Minimum contrast ratio below which a strip span triggers a low-contrast
/// caution indicator on the Calibration Bay.
const double kTpMinReadableContrast = 3.0;

/// WCAG 2.1 contrast ratio between [foreground] and [background].
///
/// If [foreground] is translucent it is alpha-composited over [background]
/// before computing relative luminance. Returns a value in `[1.0, 21.0]`.
double tpContrastRatio(Color foreground, Color background) {
  final Color fg = Color.alphaBlend(foreground, background);
  final double la = fg.computeLuminance();
  final double lb = background.computeLuminance();
  final double hi = la > lb ? la : lb;
  final double lo = la > lb ? lb : la;
  return (hi + 0.05) / (lo + 0.05);
}

/// Returns the lowest WCAG contrast ratio among text spans in [content]
/// rendered over [background] (optionally compositing a translucent
/// [stripBackground] over [background] first).
///
/// - When [defaultTextColor] is null, only spans with an explicit `span.color`
///   are evaluated (returns null when no text spans specify a colour).
/// - When [defaultTextColor] is supplied, uncoloured text spans are evaluated
///   using [defaultTextColor], catching illegible custom `bar_bg_color` fills.
double? tpLowestContentContrast(
  TpBarContent content,
  Color background, {
  Color? stripBackground,
  Color? defaultTextColor,
}) {
  final Color effectiveBg = stripBackground == null
      ? background
      : Color.alphaBlend(stripBackground, background);

  double? lowest;
  for (final TpBarSpan span in content.spans) {
    if (span.isImage || span.text.trim().isEmpty) continue;
    final Color? fg = span.color ?? defaultTextColor;
    if (fg == null) continue;
    final double ratio = tpContrastRatio(fg, effectiveBg);
    if (lowest == null || ratio < lowest) {
      lowest = ratio;
    }
  }
  return lowest;
}
