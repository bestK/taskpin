// Semantic roles: completeness, wiring and WCAG AA contrast in both themes.

import 'dart:ui' show Brightness, Color;

import 'package:flutter_test/flutter_test.dart';
import 'package:taskpin_design/taskpin_design.dart';

/// Alpha-composites [fg] over [bg], giving the colour the eye sees.
Color _over(Color fg, Color bg) => Color.alphaBlend(fg, bg);

void main() {
  for (final MapEntry<String, TpSemanticColors> theme
      in <String, TpSemanticColors>{
    'dark': TpSemantic.dark,
    'light': TpSemantic.light,
  }.entries) {
    group('${theme.key} semantic layer', () {
      final TpSemanticColors c = theme.value;

      test('every documented role is wired', () {
        expect(c.bg.window, isNotNull);
        expect(c.bg.card, isNotNull);
        expect(c.bg.cardSecondary, isNotNull);
        expect(c.bg.flyout, isNotNull);
        expect(c.stroke.card, isNotNull);
        expect(c.stroke.divider, isNotNull);
        expect(c.stroke.strong, isNotNull);
        expect(c.control.fill, isNotNull);
        expect(c.control.fillHover, isNotNull);
        expect(c.control.fillPressed, isNotNull);
        expect(c.control.fillInputActive, isNotNull);
        expect(c.control.stroke.a, greaterThan(0));
        expect(c.control.strokeBottom.a, greaterThan(0));
        expect(c.control.strokeStrong.a, greaterThan(0));
        expect(c.subtle.hover, isNotNull);
        expect(c.subtle.pressed, isNotNull);
        expect(c.text.primary, isNotNull);
        expect(c.text.secondary, isNotNull);
        expect(c.text.tertiary, isNotNull);
        expect(c.text.disabled, isNotNull);
        expect(c.accent.fill, isNotNull);
        expect(c.accent.fillHover, isNotNull);
        expect(c.accent.onFill, isNotNull);
        expect(c.accent.text, isNotNull);
        expect(c.status.success, isNotNull);
        expect(c.status.caution, isNotNull);
        expect(c.status.critical, isNotNull);
        expect(c.status.neutral, isNotNull);
        expect(c.smoke, isNotNull);
        expect(c.focusInner, isNotNull);
        expect(c.navActive.a, greaterThan(0));
        expect(c.navActiveText, isNotNull);
      });

      test('focus outer is text.primary', () {
        expect(c.focusOuter, c.text.primary);
      });

      test('info status is accent text', () {
        expect(c.status.info, c.accent.text);
        expect(c.status.colorOf(TpStateKind.info), c.accent.text);
      });

      test('subtleOf is the base colour at 12 % alpha', () {
        for (final TpStateKind k in TpStateKind.values) {
          final Color base = c.status.colorOf(k);
          final Color subtle = c.status.subtleOf(k);
          expect(subtle.a, closeTo(0.12, 0.005), reason: k.name);
          expect(subtle.r, closeTo(base.r, 0.005), reason: k.name);
          expect(subtle.g, closeTo(base.g, 0.005), reason: k.name);
          expect(subtle.b, closeTo(base.b, 0.005), reason: k.name);
        }
      });

      test('subtleOf takes an explicit alpha', () {
        final Color base = c.status.colorOf(TpStateKind.critical);
        final Color subtle = c.status.subtleOf(TpStateKind.critical, alpha: 0.08);
        expect(subtle.a, closeTo(0.08, 0.005));
        expect(subtle.r, closeTo(base.r, 0.005));
      });

      test('text emphasis descends', () {
        final Color bg = c.bg.window;
        final double p = tpContrastRatio(c.text.primary, bg);
        final double s = tpContrastRatio(c.text.secondary, bg);
        final double t = tpContrastRatio(c.text.tertiary, bg);
        expect(p, greaterThan(s));
        expect(s, greaterThan(t));
      });

      test('primary text clears WCAG AA on window and card', () {
        expect(tpContrastRatio(c.text.primary, c.bg.window),
            greaterThanOrEqualTo(4.5));
        expect(tpContrastRatio(c.text.primary, c.bg.card),
            greaterThanOrEqualTo(4.5));
      });

      test('secondary text clears WCAG AA on window and card', () {
        expect(tpContrastRatio(c.text.secondary, c.bg.window),
            greaterThanOrEqualTo(4.5));
        expect(tpContrastRatio(c.text.secondary, c.bg.card),
            greaterThanOrEqualTo(4.5));
      });

      test('onFill text clears WCAG AA on accent fill', () {
        final Color fill = _over(c.accent.fill, c.bg.window);
        expect(tpContrastRatio(c.accent.onFill, fill),
            greaterThanOrEqualTo(4.5));
      });

      test('accent text clears WCAG AA on window and card', () {
        expect(tpContrastRatio(c.accent.text, c.bg.window),
            greaterThanOrEqualTo(4.5));
        expect(tpContrastRatio(c.accent.text, c.bg.card),
            greaterThanOrEqualTo(4.5));
      });

      test('focus inner ring matches the window so the outer ring floats', () {
        final Color bg = c.bg.window;
        expect(_over(c.focusInner, bg), bg);
        expect(c.focusOuter, c.text.primary);
      });
    });
  }

  test('dark and light are distinct on the window and the accent', () {
    expect(TpSemantic.dark.bg.window, isNot(TpSemantic.light.bg.window));
    expect(TpSemantic.dark.accent.fill, isNot(TpSemantic.light.accent.fill));
  });

  test('accent petrol is distinct from primary ink in both themes', () {
    expect(TpSemantic.dark.accent.fill, isNot(TpSemantic.dark.text.primary));
    expect(TpSemantic.light.accent.fill, isNot(TpSemantic.light.text.primary));
  });

  test('simulated taskbar surfaces provide high-contrast default text', () {
    for (final Brightness b in Brightness.values) {
      final TpTaskbarSurfaceColors s = TpTaskbarSurfaceColors.of(b);
      expect(s.brightness, b);
      expect(
        tpContrastRatio(s.defaultText, s.surface),
        greaterThanOrEqualTo(10.0),
        reason: b.name,
      );
      expect(
        tpContrastRatio(s.trayMuted, s.surface),
        greaterThanOrEqualTo(4.5),
        reason: b.name,
      );
    }
  });

  test('of() resolves by brightness', () {
    expect(TpSemantic.of(true).bg.window, TpSemantic.dark.bg.window);
    expect(TpSemantic.of(false).bg.window, TpSemantic.light.bg.window);
  });

  test('TpStateKind has exactly the five spec kinds', () {
    expect(
      TpStateKind.values.map((TpStateKind k) => k.name).toList(),
      <String>['success', 'caution', 'critical', 'neutral', 'info'],
    );
  });
}
