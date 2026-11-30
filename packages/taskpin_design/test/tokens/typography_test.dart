// Type ramp: compact desktop developer instrument typography.

import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:taskpin_design/taskpin_design.dart';

void main() {
  group('type ramp', () {
    test('size, line height and weight', () {
      void expectSpec(TpTextStyleSpec s, double size, double line, FontWeight w) {
        expect(s.size, size);
        expect(s.lineHeight, line);
        expect(s.weight, w);
      }

      expectSpec(TpTypography.caption, 12, 16, FontWeight.w400);
      expectSpec(TpTypography.body, 14, 20, FontWeight.w400);
      expectSpec(TpTypography.bodyStrong, 14, 20, FontWeight.w600);
      expectSpec(TpTypography.bodyLarge, 18, 24, FontWeight.w400);
      expectSpec(TpTypography.subtitle, 16, 22, FontWeight.w600);
      expectSpec(TpTypography.title, 22, 28, FontWeight.w600);
      expectSpec(TpTypography.figure, 24, 30, FontWeight.w600);
      expectSpec(TpTypography.headline, 28, 36, FontWeight.w600);
      expectSpec(TpTypography.display, 36, 44, FontWeight.w700);
      expectSpec(TpTypography.mono, 13, 19, FontWeight.w400);
    });

    test('the ramp has all expected roles', () {
      expect(TpTypography.all.keys.toSet(), <String>{
        'caption',
        'body',
        'bodyStrong',
        'bodyLarge',
        'subtitle',
        'title',
        'figure',
        'headline',
        'display',
        'mono',
      });
    });

    test('UI roles use weights 400 and 600 only; 700 reserved for display', () {
      for (final MapEntry<String, TpTextStyleSpec> e
          in TpTypography.all.entries) {
        if (e.key == 'display') {
          expect(e.value.weight, FontWeight.w700, reason: e.key);
        } else {
          expect(
            e.value.weight == FontWeight.w400 ||
                e.value.weight == FontWeight.w600,
            isTrue,
            reason: e.key,
          );
        }
      }
    });

    test('title uses tight tracking; body does not', () {
      expect(TpTypography.title.tracking, -0.015);
      expect(TpTypography.body.tracking, 0);
    });

    test('no size is below 12', () {
      for (final TpTextStyleSpec s in TpTypography.all.values) {
        expect(s.size, greaterThanOrEqualTo(12));
      }
    });
  });

  group('font families', () {
    test('UI text uses Segoe UI Variable Text up to 18 px', () {
      expect(TpTypography.caption.family, 'Segoe UI Variable Text');
      expect(TpTypography.body.family, 'Segoe UI Variable Text');
      expect(TpTypography.subtitle.family, 'Segoe UI Variable Text');
      expect(TpTypography.bodyLarge.family, 'Segoe UI Variable Text');
    });

    test('UI display uses Segoe UI Variable Display from 20 px', () {
      expect(TpTypography.title.family, 'Segoe UI Variable Display');
      expect(TpTypography.figure.family, 'Segoe UI Variable Display');
      expect(TpTypography.headline.family, 'Segoe UI Variable Display');
    });

    test('UI fallback chain', () {
      expect(TpFontFamily.uiFallback,
          <String>['Segoe UI', 'Microsoft YaHei UI', 'PingFang SC']);
      expect(TpTypography.body.toTextStyle().fontFamilyFallback,
          TpFontFamily.uiFallback);
    });

    test('mono uses Cascadia Mono with its fallback chain', () {
      expect(TpTypography.mono.family, 'Cascadia Mono');
      expect(TpFontFamily.monoFallback,
          <String>['Consolas', 'SF Mono', 'Menlo', 'Microsoft YaHei UI']);
    });
  });

  group('style conversion', () {
    test('line height becomes a multiplier of the font size', () {
      final TextStyle s = TpTypography.body.toTextStyle();
      expect(s.fontSize, 14);
      expect(s.height, closeTo(20 / 14, 1e-9));
    });
  });

  group('tabular figures', () {
    test('title, figure and mono default to tabular figures', () {
      expect(
        TpTypography.tabularRoles,
        containsAll(<String>['title', 'figure', 'mono']),
      );
      expect(
        TpTypography.title.toTextStyle().fontFeatures,
        contains(const FontFeature.tabularFigures()),
      );
      expect(
        TpTypography.mono.toTextStyle().fontFeatures,
        contains(const FontFeature.tabularFigures()),
      );
    });

    test('body does not default to tabular figures', () {
      expect(TpTypography.body.toTextStyle().fontFeatures, isNull);
    });

    test('tabular can be forced on for a body role', () {
      expect(
        TpTypography.body.toTextStyle(tabular: true).fontFeatures,
        contains(const FontFeature.tabularFigures()),
      );
    });
  });
}
