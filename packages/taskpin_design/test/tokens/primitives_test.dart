// Primitive values are the "Calibrated Instrument Bay" colour table:
// Machined Graphite (dark), Cool Drafting Paper (light), and Instrument Petrol
// accent. Pinned here so a stray edit cannot quietly drift the palette.

import 'dart:ui' show Color;

import 'package:flutter_test/flutter_test.dart';
import 'package:taskpin_design/taskpin_design.dart';

void main() {
  group('dark primitives (Machined Graphite)', () {
    test('surfaces', () {
      expect(TpPrimitives.darkBgWindow, const Color(0xFF131518));
      expect(TpPrimitives.darkBgCard, const Color(0xFF1A1D21));
      expect(TpPrimitives.darkBgCardSecondary, const Color(0xFF0E1013));
      expect(TpPrimitives.darkBgFlyout, const Color(0xFF22262C));
    });

    test('strokes', () {
      expect(TpPrimitives.darkStrokeCard, const Color(0xFF2A2F37));
      expect(TpPrimitives.darkStrokeDivider, const Color(0xFF22262D));
      expect(TpPrimitives.darkStrokeStrong, const Color(0xFF414955));
    });

    test('controls have visible borders', () {
      expect(TpPrimitives.darkControlFill, const Color(0xFF22262C));
      expect(TpPrimitives.darkControlFillHover, const Color(0xFF2B3038));
      expect(TpPrimitives.darkControlFillPressed, const Color(0xFF181B1F));
      expect(
          TpPrimitives.darkControlFillInputActive, const Color(0xFF111316));
      expect(TpPrimitives.darkControlStroke, const Color(0xFF323842));
      expect(TpPrimitives.darkControlStrokeBottom, const Color(0xFF3C4450));
      expect(TpPrimitives.darkControlStrokeStrong, const Color(0xFF4E5866));
    });

    test('subtle, text, accent, status, nav', () {
      expect(TpPrimitives.darkSubtleHover, const Color(0x14FFFFFF));
      expect(TpPrimitives.darkSubtlePressed, const Color(0x0AFFFFFF));
      expect(TpPrimitives.darkTextPrimary, const Color(0xFFEEF1F5));
      expect(TpPrimitives.darkTextSecondary, const Color(0xFF9AA3B0));
      expect(TpPrimitives.darkTextTertiary, const Color(0xFF737D8C));
      expect(TpPrimitives.darkTextDisabled, const Color(0xFF505864));
      expect(TpPrimitives.darkAccentFill, const Color(0xFF2EB3CC));
      expect(TpPrimitives.darkAccentFillHover, const Color(0xFF41C2DA));
      expect(TpPrimitives.darkAccentOnFill, const Color(0xFF091013));
      expect(TpPrimitives.darkAccentText, const Color(0xFF47C3DA));
      expect(TpPrimitives.darkStatusSuccess, const Color(0xFF38C97E));
      expect(TpPrimitives.darkStatusCaution, const Color(0xFFE8AE38));
      expect(TpPrimitives.darkStatusCritical, const Color(0xFFF26363));
      expect(TpPrimitives.darkStatusNeutral, const Color(0xFF7D8796));
      expect(TpPrimitives.darkNavActive, const Color(0xFF1C2B31));
      expect(TpPrimitives.darkNavActiveText, const Color(0xFFEEF1F5));
    });

    test('focus inner ring matches dark window ground', () {
      expect(TpPrimitives.darkFocusInner, TpPrimitives.darkBgWindow);
    });
  });

  group('light primitives (Cool Drafting Paper)', () {
    test('surfaces', () {
      expect(TpPrimitives.lightBgWindow, const Color(0xFFECEFF3));
      expect(TpPrimitives.lightBgCard, const Color(0xFFFFFFFF));
      expect(TpPrimitives.lightBgCardSecondary, const Color(0xFFE4E8EE));
      expect(TpPrimitives.lightBgFlyout, const Color(0xFFFFFFFF));
    });

    test('controls have visible borders on white panels', () {
      expect(TpPrimitives.lightControlFill, const Color(0xFFF7F9FB));
      expect(TpPrimitives.lightControlFillHover, const Color(0xFFEDF1F6));
      expect(TpPrimitives.lightControlFillPressed, const Color(0xFFE2E8F0));
      expect(
          TpPrimitives.lightControlFillInputActive, const Color(0xFFFFFFFF));
      expect(TpPrimitives.lightControlStroke, const Color(0xFFCBD3DD));
      expect(TpPrimitives.lightControlStrokeBottom, const Color(0xFFB2BDCB));
      expect(TpPrimitives.lightControlStrokeStrong, const Color(0xFF8D99A8));
    });

    test('text, accent, status, nav', () {
      expect(TpPrimitives.lightTextPrimary, const Color(0xFF161A20));
      expect(TpPrimitives.lightTextSecondary, const Color(0xFF4F5966));
      expect(TpPrimitives.lightTextTertiary, const Color(0xFF6B7685));
      expect(TpPrimitives.lightTextDisabled, const Color(0xFF9BA5B2));
      expect(TpPrimitives.lightAccentFill, const Color(0xFF0B6B7F));
      expect(TpPrimitives.lightAccentFillHover, const Color(0xFF085768));
      expect(TpPrimitives.lightAccentOnFill, const Color(0xFFFFFFFF));
      expect(TpPrimitives.lightAccentText, const Color(0xFF0B6B7F));
      expect(TpPrimitives.lightStatusSuccess, const Color(0xFF16794B));
      expect(TpPrimitives.lightStatusCaution, const Color(0xFF9E6600));
      expect(TpPrimitives.lightStatusCritical, const Color(0xFFC42B2B));
      expect(TpPrimitives.lightStatusNeutral, const Color(0xFF6E7785));
      expect(TpPrimitives.lightNavActive, const Color(0xFFDDEBF0));
      expect(TpPrimitives.lightNavActiveText, const Color(0xFF0B6B7F));
    });

    test('focus inner ring matches light window ground', () {
      expect(TpPrimitives.lightFocusInner, TpPrimitives.lightBgWindow);
    });
  });

  test('smoke is a 60 % black scrim in both themes', () {
    expect(TpPrimitives.smoke, const Color(0x99000000));
  });
}
