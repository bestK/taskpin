// Typography — compact desktop developer instrument ramp.
//
// Weights 400 and 600 for UI text; 700 only for legacy `display`.
// System fonts only (Segoe UI Variable / Microsoft YaHei UI + Cascadia Mono).

import 'dart:ui' show FontFeature;

import 'package:flutter/foundation.dart'
    show TargetPlatform, defaultTargetPlatform;
import 'package:flutter/painting.dart';

/// Font family names and fallback chains.
class TpFontFamily {
  const TpFontFamily._();

  /// UI text at sizes up to 18.
  static const String uiText = 'Segoe UI Variable Text';

  /// UI text at sizes 20 and up.
  static const String uiDisplay = 'Segoe UI Variable Display';

  /// Code, paths, hex values, durations, expressions.
  static const String mono = 'Cascadia Mono';

  /// Fallback for both UI families.
  static const List<String> uiFallback = <String>[
    'Segoe UI',
    'Microsoft YaHei UI',
    'PingFang SC',
  ];

  /// Fallback for [mono].
  static const List<String> monoFallback = <String>[
    'Consolas',
    'SF Mono',
    'Menlo',
    'Microsoft YaHei UI',
  ];
}

/// One entry in the type scale.
class TpTextStyleSpec {
  const TpTextStyleSpec({
    required this.size,
    required this.lineHeight,
    required this.weight,
    required this.family,
    this.fallback = TpFontFamily.uiFallback,
    this.useTabularFigures = false,
    this.tracking = 0,
  });

  final double size;
  final double lineHeight;
  final FontWeight weight;
  final String family;
  final List<String> fallback;

  /// Whether this role uses tabular figures by default.
  final bool useTabularFigures;

  /// Letter spacing as a fraction of [size] (CSS `em`). Negative tightens.
  final double tracking;

  /// Materialise a [TextStyle].
  ///
  /// [tabular] forces tabular figures on or off; null keeps the role default.
  TextStyle toTextStyle({bool? tabular}) {
    final bool figures = tabular ?? useTabularFigures;
    final bool mac = defaultTargetPlatform == TargetPlatform.macOS;
    final String resolved = mac ? _macEquivalent(family) : family;
    final List<String> resolvedFallback =
        mac ? _macFallback(fallback) : fallback;
    return TextStyle(
      fontFamily: resolved,
      fontFamilyFallback: resolvedFallback,
      fontSize: size,
      height: lineHeight / size,
      fontWeight: weight,
      letterSpacing: tracking == 0 ? null : tracking * size,
      fontFeatures: figures
          ? const <FontFeature>[FontFeature.tabularFigures()]
          : null,
    );
  }
}

String _macEquivalent(String family) {
  switch (family) {
    case 'Segoe UI Variable Text':
    case 'Segoe UI':
      return 'SF Pro Text';
    case 'Segoe UI Variable Display':
      return 'SF Pro Display';
    case 'Cascadia Mono':
    case 'Consolas':
      return 'SF Mono';
    default:
      return family;
  }
}

List<String> _macFallback(List<String> fallback) {
  if (fallback.contains('SF Pro Text') || fallback.contains('SF Mono')) {
    return fallback;
  }
  if (fallback.contains('Consolas') || fallback.contains('Cascadia Mono')) {
    return const <String>['Menlo', 'Monaco', 'PingFang SC'];
  }
  return const <String>['SF Pro Text', 'PingFang SC', 'Helvetica Neue'];
}

/// The type ramp.
class TpTypography {
  const TpTypography._();

  /// 12/16 · 400. Timestamps, units, contrast warnings, quiet metadata.
  static const TpTextStyleSpec caption = TpTextStyleSpec(
    size: 12,
    lineHeight: 16,
    weight: FontWeight.w400,
    family: TpFontFamily.uiText,
  );

  /// 14/20 · 400. Body text, control text, list primary text (crisp CJK).
  static const TpTextStyleSpec body = TpTextStyleSpec(
    size: 14,
    lineHeight: 20,
    weight: FontWeight.w400,
    family: TpFontFamily.uiText,
  );

  /// 14/20 · 600. Script names, section titles, primary button labels.
  static const TpTextStyleSpec bodyStrong = TpTextStyleSpec(
    size: 14,
    lineHeight: 20,
    weight: FontWeight.w600,
    family: TpFontFamily.uiText,
  );

  /// 18/24 · 400. Rarely used.
  static const TpTextStyleSpec bodyLarge = TpTextStyleSpec(
    size: 18,
    lineHeight: 24,
    weight: FontWeight.w400,
    family: TpFontFamily.uiText,
  );

  /// 16/22 · 600. Inspector item header, dialog titles.
  static const TpTextStyleSpec subtitle = TpTextStyleSpec(
    size: 16,
    lineHeight: 22,
    weight: FontWeight.w600,
    family: TpFontFamily.uiText,
  );

  /// 22/28 · 600. Top-level page titles (Market, Logs, Settings).
  static const TpTextStyleSpec title = TpTextStyleSpec(
    size: 22,
    lineHeight: 28,
    weight: FontWeight.w600,
    family: TpFontFamily.uiDisplay,
    useTabularFigures: true,
    tracking: -0.015,
  );

  /// 24/30 · 600 · tabular. Highlighted numeric metrics.
  static const TpTextStyleSpec figure = TpTextStyleSpec(
    size: 24,
    lineHeight: 30,
    weight: FontWeight.w600,
    family: TpFontFamily.uiDisplay,
    useTabularFigures: true,
    tracking: -0.02,
  );

  /// 28/36 · 600. Legacy role retained for migration compatibility.
  static const TpTextStyleSpec headline = TpTextStyleSpec(
    size: 28,
    lineHeight: 36,
    weight: FontWeight.w600,
    family: TpFontFamily.uiDisplay,
    tracking: -0.02,
  );

  /// 36/44 · 700. Legacy display role retained for migration compatibility.
  static const TpTextStyleSpec display = TpTextStyleSpec(
    size: 36,
    lineHeight: 44,
    weight: FontWeight.w700,
    family: TpFontFamily.uiDisplay,
    tracking: -0.025,
  );

  /// 13/19 · 400 · tabular. Code, paths, hex values, durations, error traces.
  static const TpTextStyleSpec mono = TpTextStyleSpec(
    size: 13,
    lineHeight: 19,
    weight: FontWeight.w400,
    family: TpFontFamily.mono,
    fallback: TpFontFamily.monoFallback,
    useTabularFigures: true,
  );

  /// All roles, keyed by name.
  static const Map<String, TpTextStyleSpec> all = <String, TpTextStyleSpec>{
    'caption': caption,
    'body': body,
    'bodyStrong': bodyStrong,
    'bodyLarge': bodyLarge,
    'subtitle': subtitle,
    'title': title,
    'figure': figure,
    'headline': headline,
    'display': display,
    'mono': mono,
  };

  /// Roles that render metrics and therefore use tabular figures.
  static const List<String> tabularRoles = <String>['title', 'figure', 'mono'];
}
