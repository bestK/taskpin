// The config colour field: presents standard RGB (#RRGGBB) in the UI while
// serializing Win32 BGR COLORREF hex strings on disk (`ConfigColor`).
//
//   * DISPLAY: `ConfigColor.colorrefToArgb` converts the stored BGR COLORREF to
//     Flutter ARGB so both the swatch and `#RRGGBB` input reflect the true
//     colour the taskbar renders.
//   * COMMIT: User `#RRGGBB` input or picker selection converts back via
//     `ConfigColor.argbToColorref`, preserving 6-digit (`font_color`) or
//     8-digit (`bg_color` / `bar_bg_color`) width verbatim.
//   * SENTINEL: `"FFFFFFFF"` (`kColorUseGlobal`) passes through untouched.

import 'package:flutter/material.dart';
import 'package:taskpin_design/taskpin_design.dart';

import '../../../app/l10n.dart';
import '../../../core/config/config_schema.dart';
import 'color_picker_popup.dart';

/// Edits one config colour string. Shows and accepts standard RGB `#RRGGBB`,
/// while reading/writing the config's BGR COLORREF hex encoding.
class ConfigColorField extends StatefulWidget {
  const ConfigColorField({
    super.key,
    required this.wireValue,
    required this.onChanged,
    this.label,
    this.helper,
    this.error,
    this.enabled = true,
    this.allowInherit = true,
    this.inheritLabel,
  });

  /// The value as stored in config.json: 6 or 8 uppercase hex digits, BGR.
  final String wireValue;

  /// Receives the new value in the SAME BGR encoding, ready to persist.
  final ValueChanged<String> onChanged;

  final String? label;
  final String? helper;
  final String? error;
  final bool enabled;

  /// Offer the "use default" option. Only `bar_bg_color` has a sentinel; the
  /// global `font_color`/`bg_color` are always concrete.
  final bool allowInherit;

  /// Label of the "use default" switch. Defaults to the localized text.
  final String? inheritLabel;

  /// True when the stored value is the "use global default" sentinel.
  bool get isInherit => allowInherit && ConfigColor.isUseGlobal(wireValue);

  /// The stored value as the colour the taskbar will paint, or null when
  /// inheriting or unparsable.
  Color? get displayColor => displayColorFromWire(wireValue, allowInherit: allowInherit);

  /// Decodes a BGR COLORREF wire string to a display [Color], or null if
  /// inheriting/unparsable.
  static Color? displayColorFromWire(
    String wireValue, {
    bool allowInherit = true,
  }) {
    if (allowInherit && ConfigColor.isUseGlobal(wireValue)) return null;
    final int? raw = ConfigColor.tryParse(wireValue);
    if (raw == null) return null;
    return Color(ConfigColor.colorrefToArgb(raw));
  }

  /// Formats [color] as standard uppercase RGB `#RRGGBB`.
  static String rgbHexFromColor(Color color) {
    final int rgb = color.toARGB32() & 0xFFFFFF;
    return '#${rgb.toRadixString(16).toUpperCase().padLeft(6, '0')}';
  }

  /// Parses a user-typed RGB hex string (`#RRGGBB` or `RRGGBB`, or 8-digit
  /// `AARRGGBB`) into an opaque [Color], or null when incomplete/invalid.
  static Color? tryParseRgbHex(String raw) {
    String s = raw.trim();
    if (s.startsWith('#')) {
      s = s.substring(1);
    } else if (s.startsWith('0x') || s.startsWith('0X')) {
      s = s.substring(2);
    }
    if (!RegExp(r'^[0-9a-fA-F]{6}$').hasMatch(s) &&
        !RegExp(r'^[0-9a-fA-F]{8}$').hasMatch(s)) {
      return null;
    }
    final String rgbPart = s.length == 8 ? s.substring(2) : s;
    final int? rgb = int.tryParse(rgbPart, radix: 16);
    if (rgb == null) return null;
    return Color(0xFF000000 | rgb);
  }

  /// The on-disk BGR form of [color], which is what [onChanged] receives.
  static String wireFromColor(Color color, {bool withAlpha = true}) {
    final int colorref = ConfigColor.argbToColorref(color.toARGB32());
    return withAlpha
        ? ConfigColor.format8(colorref)
        : ConfigColor.format6(colorref);
  }

  /// The 6-digit BGR form used by `global.font_color`.
  static String wire6FromColor(Color color) =>
      wireFromColor(color, withAlpha: false);

  @override
  State<ConfigColorField> createState() => _ConfigColorFieldState();
}

class _ConfigColorFieldState extends State<ConfigColorField> {
  late final TextEditingController _controller = TextEditingController(
    text: _displayHexFor(widget),
  );
  final FocusNode _focusNode = FocusNode();

  static String _displayHexFor(ConfigColorField w) {
    if (w.isInherit) return '';
    final Color? c = w.displayColor;
    return c == null ? '' : ConfigColorField.rgbHexFromColor(c);
  }

  @override
  void didUpdateWidget(ConfigColorField oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.wireValue != widget.wireValue ||
        oldWidget.allowInherit != widget.allowInherit) {
      final String next = _displayHexFor(widget);
      // Do not clobber mid-typing input when the field has focus and already
      // represents the same RGB colour.
      final Color? currentParsed = ConfigColorField.tryParseRgbHex(_controller.text);
      final Color? nextColor = widget.displayColor;
      final bool sameColor = _focusNode.hasFocus &&
          currentParsed != null &&
          nextColor != null &&
          currentParsed.toARGB32() == nextColor.toARGB32();
      if (!sameColor && _controller.text != next) {
        _controller.text = next;
      }
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  void _commitColor(Color color) {
    // Preserve stored width: `font_color` is 6 digits, `bg_color` and
    // `bar_bg_color` are 8 digits.
    final String trimmed = widget.wireValue.trim();
    final int width = trimmed.isNotEmpty && trimmed.length <= 6 ? 6 : 8;
    final String nextWire = width == 6
        ? ConfigColorField.wire6FromColor(color)
        : ConfigColorField.wireFromColor(color);
    final String nextHex = ConfigColorField.rgbHexFromColor(color);
    if (!_focusNode.hasFocus && _controller.text != nextHex) {
      _controller.text = nextHex;
    }
    widget.onChanged(nextWire);
  }

  void _commitRgbText(String raw) {
    final String trimmed = raw.trim();
    if (trimmed.isEmpty) {
      if (widget.allowInherit) widget.onChanged(kColorUseGlobal);
      return;
    }
    final Color? parsed = ConfigColorField.tryParseRgbHex(trimmed);
    if (parsed == null) return;
    _commitColor(parsed);
  }

  Future<void> _openPicker(BuildContext context, Color? current) async {
    final Color? picked = await ColorPickerPopup.show(
      context,
      initial: current ?? Colors.black,
      title: widget.label,
    );
    if (picked != null && mounted) {
      _controller.text = ConfigColorField.rgbHexFromColor(picked);
      _commitColor(picked);
    }
  }

  @override
  Widget build(BuildContext context) {
    final Color? swatch = widget.displayColor;
    final bool isInherit = widget.isInherit;
    final String inherit = widget.inheritLabel ?? context.l10n.colorInherit;

    return TpFieldShell(
      label: widget.label,
      helper: widget.helper,
      error: widget.error,
      child: Row(
        children: <Widget>[
          _Swatch(
            color: swatch,
            inherit: isInherit,
            tooltip: isInherit
                ? context.l10n.colorInheritTip
                : context.l10n.colorPickTip,
            onTap: widget.enabled ? () => _openPicker(context, swatch) : null,
          ),
          const SizedBox(width: TpSpacing.s8),
          Expanded(
            child: TpTextField(
              controller: _controller,
              focusNode: _focusNode,
              enabled: widget.enabled && !isInherit,
              hint: isInherit ? inherit : '#RRGGBB',
              onSubmitted: _commitRgbText,
              onChanged: (String v) {
                if (ConfigColorField.tryParseRgbHex(v) != null) {
                  _commitRgbText(v);
                }
              },
              leading: Icon(TpIcons.palette),
            ),
          ),
          if (widget.allowInherit) ...<Widget>[
            const SizedBox(width: TpSpacing.s8),
            TpSwitch(
              value: isInherit,
              label: inherit,
              enabled: widget.enabled,
              onChanged: (bool v) => widget.onChanged(
                v
                    ? kColorUseGlobal
                    : ConfigColorField.wireFromColor(
                        const Color(0xFF1F2329),
                      ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// The colour swatch. Crossed-out when inheriting.
class _Swatch extends StatelessWidget {
  const _Swatch({
    required this.color,
    required this.inherit,
    required this.tooltip,
    this.onTap,
  });

  final Color? color;
  final bool inherit;
  final String tooltip;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final TaskPinTheme theme = TaskPinTheme.of(context);
    final Color? c = color;

    return TpTooltip(
      message: tooltip,
      child: TpFocusRing(
        radius: TpRadius.control,
        enabled: onTap != null,
        onTap: onTap,
        child: TpSurface(
          level: TpSurfaceLevel.inset,
          radius: TpRadius.control,
          clip: true,
          child: SizedBox(
            width: TpControlSize.control,
            height: TpControlSize.control,
            child: inherit
                ? Icon(TpIcons.close, size: 14, color: theme.text.tertiary)
                : (c == null
                    ? Center(
                        child: Icon(
                          TpIcons.warning,
                          size: 14,
                          color: theme.text.tertiary,
                        ),
                      )
                    : ColoredBox(color: c)),
          ),
        ),
      ),
    );
  }
}
