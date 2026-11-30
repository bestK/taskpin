// WCAG contrast ratio helpers for checking Lua span legibility.

import 'dart:ui' show Color;

import 'package:flutter_test/flutter_test.dart';
import 'package:taskpin_design/taskpin_design.dart';

void main() {
  group('tpContrastRatio', () {
    test('black on white is 21:1 and identical colours are 1:1', () {
      expect(
        tpContrastRatio(const Color(0xFF000000), const Color(0xFFFFFFFF)),
        closeTo(21.0, 0.01),
      );
      expect(
        tpContrastRatio(const Color(0xFF14171C), const Color(0xFF14171C)),
        closeTo(1.0, 0.01),
      );
    });

    test('alpha-composites translucent foreground over background', () {
      final double translucent = tpContrastRatio(
        const Color(0x80FFFFFF),
        const Color(0xFF000000),
      );
      expect(translucent, greaterThan(3.0));
      expect(translucent, lessThan(10.0));
    });
  });

  group('tpLowestContentContrast', () {
    test('flags low-contrast yellow Lua span on a light taskbar', () {
      const TpBarContent content = TpBarContent(
        spans: <TpBarSpan>[
          TpBarSpan(text: 'OK', color: Color(0xFF16794B)),
          TpBarSpan(text: 'WARN', color: Color(0xFFE6E640)),
        ],
      );
      final double? ratio = tpLowestContentContrast(
        content,
        TpTaskbarSurfaceColors.light.surface,
      );
      expect(ratio, isNotNull);
      expect(ratio!, lessThan(kTpMinReadableContrast));
    });

    test('passes bright yellow Lua span on a dark taskbar', () {
      const TpBarContent content = TpBarContent(
        spans: <TpBarSpan>[
          TpBarSpan(text: 'WARN', color: Color(0xFFE6E640)),
        ],
      );
      final double? ratio = tpLowestContentContrast(
        content,
        TpTaskbarSurfaceColors.dark.surface,
      );
      expect(ratio, isNotNull);
      expect(ratio!, greaterThan(10.0));
    });

    test('returns null when no explicit colours are present and defaultTextColor is omitted',
        () {
      const TpBarContent content = TpBarContent(
        spans: <TpBarSpan>[TpBarSpan(text: 'CPU 12%')],
      );
      expect(
        tpLowestContentContrast(content, TpTaskbarSurfaceColors.dark.surface),
        isNull,
      );
    });

    test('evaluates uncoloured text against custom stripBackground when defaultTextColor is given',
        () {
      const TpBarContent content = TpBarContent(
        spans: <TpBarSpan>[TpBarSpan(text: 'CPU 12%')],
      );
      final double? ratio = tpLowestContentContrast(
        content,
        TpTaskbarSurfaceColors.dark.surface,
        stripBackground: const Color(0xFFFFFFFF),
        defaultTextColor: TpTaskbarSurfaceColors.dark.defaultText,
      );
      expect(ratio, isNotNull);
      expect(ratio!, lessThan(kTpMinReadableContrast));
    });
  });
}
