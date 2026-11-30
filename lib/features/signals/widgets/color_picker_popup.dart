// True-colour picker dialog for config colours.
//
// Presents standard RGB (#RRGGBB) — no non-functional alpha rail (Win32
// COLORREF discards alpha) and no raw BGR byte-order exposure.
// `ConfigColorField` translates between RGB UI values and Win32 BGR COLORREF
// wire strings on disk.

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:taskpin_design/taskpin_design.dart';

import '../../../app/l10n.dart';
import 'config_color_field.dart';

/// The colour picker dialog.
class ColorPickerPopup extends StatefulWidget {
  const ColorPickerPopup({
    super.key,
    required this.initial,
    this.title,
  });

  /// The colour to start from.
  final Color initial;

  final String? title;

  /// Show the picker. Returns the chosen opaque RGB colour, or null when
  /// cancelled.
  static Future<Color?> show(
    BuildContext context, {
    required Color initial,
    String? title,
  }) {
    return showDialog<Color>(
      context: context,
      barrierColor: TaskPinTheme.of(context).smoke,
      builder: (BuildContext ctx) =>
          ColorPickerPopup(initial: initial, title: title),
    );
  }

  @override
  State<ColorPickerPopup> createState() => _ColorPickerPopupState();
}

class _ColorPickerPopupState extends State<ColorPickerPopup> {
  late HSVColor _hsv;

  @override
  void initState() {
    super.initState();
    _hsv = HSVColor.fromColor(widget.initial.withAlpha(0xFF));
  }

  Color get _color => _hsv.withAlpha(1).toColor();

  /// Standard RGB `#RRGGBB` display for the chosen colour.
  String get _rgbHex => ConfigColorField.rgbHexFromColor(_color);

  void _setHsv(HSVColor next) => setState(() => _hsv = next);

  @override
  Widget build(BuildContext context) {
    final TaskPinTheme theme = TaskPinTheme.of(context);
    final String? title = widget.title;

    return Center(
      child: TpSurface(
        level: TpSurfaceLevel.dialog,
        radius: TpRadius.overlay,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 380),
          child: Padding(
            padding: const EdgeInsets.all(TpSpacing.s20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  title ?? context.l10n.pickerTitle,
                  style: TpTypography.subtitle
                      .toTextStyle()
                      .copyWith(color: theme.text.primary),
                ),
                const SizedBox(height: TpSpacing.s16),

                // Saturation / value plane.
                _SvPlane(
                  hsv: _hsv,
                  onChanged: _setHsv,
                ),
                const SizedBox(height: TpSpacing.s12),

                // Hue rail.
                _HueStrip(
                  hue: _hsv.hue,
                  onChanged: (double h) => _setHsv(_hsv.withHue(h)),
                ),
                const SizedBox(height: TpSpacing.s16),

                // Preview swatch + standard RGB hex readout.
                Row(
                  children: <Widget>[
                    TpSurface(
                      level: TpSurfaceLevel.inset,
                      radius: TpRadius.control,
                      clip: true,
                      child: SizedBox(
                        width: 36,
                        height: 36,
                        child: ColoredBox(color: _color),
                      ),
                    ),
                    const SizedBox(width: TpSpacing.s12),
                    Expanded(
                      child: TpMetric(_rgbHex),
                    ),
                    TpButton(
                      label: context.l10n.editCancel,
                      compact: true,
                      onPressed: () => Navigator.of(context).pop(),
                    ),
                    const SizedBox(width: TpSpacing.s8),
                    TpButton(
                      label: context.l10n.pickerUse,
                      variant: TpButtonVariant.primary,
                      compact: true,
                      onPressed: () => Navigator.of(context).pop(_color),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// The saturation (x) / value (y) plane for the current hue.
class _SvPlane extends StatelessWidget {
  const _SvPlane({required this.hsv, required this.onChanged});

  final HSVColor hsv;
  final ValueChanged<HSVColor> onChanged;

  static const double _height = 160;

  void _handle(Offset local, Size size) {
    final double s = (local.dx / size.width).clamp(0.0, 1.0);
    final double v = 1 - (local.dy / size.height).clamp(0.0, 1.0);
    onChanged(hsv.withSaturation(s).withValue(v));
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (BuildContext context, BoxConstraints constraints) {
        final Size size = Size(constraints.maxWidth, _height);
        return _InteractiveSurface(
          semanticsLabel: context.l10n.pickerSaturation,
          onPointer: (Offset local) => _handle(local, size),
          onArrow: (int dx, int dy) => onChanged(
            hsv
                .withSaturation((hsv.saturation + dx * 0.02).clamp(0.0, 1.0))
                .withValue((hsv.value - dy * 0.02).clamp(0.0, 1.0)),
          ),
          child: SizedBox(
            height: _height,
            child: CustomPaint(
              painter: _SvPainter(hsv, TaskPinTheme.of(context)),
              child: const SizedBox.expand(),
            ),
          ),
        );
      },
    );
  }
}

class _SvPainter extends CustomPainter {
  _SvPainter(this.hsv, this.theme);

  final HSVColor hsv;
  final TaskPinTheme theme;

  @override
  void paint(Canvas canvas, Size size) {
    final Rect rect = Offset.zero & size;
    final RRect rr = RRect.fromRectAndRadius(
      rect,
      const Radius.circular(TpRadius.controlValue),
    );
    canvas.save();
    canvas.clipRRect(rr);

    // White -> hue horizontally, then black vertically.
    canvas.drawRect(
      rect,
      Paint()
        ..shader = LinearGradient(
          colors: <Color>[
            Colors.white,
            hsv.withSaturation(1).withValue(1).toColor(),
          ],
        ).createShader(rect),
    );
    canvas.drawRect(
      rect,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: <Color>[Color(0x00000000), Color(0xFF000000)],
        ).createShader(rect),
    );
    canvas.restore();

    // Marker.
    final Offset p = Offset(
      hsv.saturation * size.width,
      (1 - hsv.value) * size.height,
    );
    canvas.drawCircle(
      p,
      7,
      Paint()
        ..color = theme.bg.window
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2,
    );
    canvas.drawCircle(
      p,
      8.5,
      Paint()
        ..color = theme.text.primary
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1,
    );
  }

  @override
  bool shouldRepaint(_SvPainter old) => old.hsv != hsv;
}

/// The hue rail.
class _HueStrip extends StatelessWidget {
  const _HueStrip({required this.hue, required this.onChanged});

  final double hue;
  final ValueChanged<double> onChanged;

  static const double _height = 18;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (BuildContext context, BoxConstraints constraints) {
        final double width = constraints.maxWidth;
        return _InteractiveSurface(
          semanticsLabel: context.l10n.pickerHue,
          onPointer: (Offset local) =>
              onChanged((local.dx / width).clamp(0.0, 1.0) * 360),
          onArrow: (int dx, int dy) => onChanged((hue + dx * 4) % 360),
          child: SizedBox(
            height: _height,
            child: CustomPaint(
              painter: _HuePainter(hue, TaskPinTheme.of(context)),
              child: const SizedBox.expand(),
            ),
          ),
        );
      },
    );
  }
}

class _HuePainter extends CustomPainter {
  _HuePainter(this.hue, this.theme);

  final double hue;
  final TaskPinTheme theme;

  @override
  void paint(Canvas canvas, Size size) {
    final Rect rect = Offset.zero & size;
    final List<Color> colors = <Color>[
      for (int i = 0; i <= 6; i++)
        HSVColor.fromAHSV(1, (i * 60) % 360, 1, 1).toColor(),
    ];
    canvas.drawRRect(
      RRect.fromRectAndRadius(rect, const Radius.circular(4)),
      Paint()..shader = LinearGradient(colors: colors).createShader(rect),
    );

    final double x = (hue / 360) * size.width;
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromCenter(
          center: Offset(x, size.height / 2),
          width: 4,
          height: size.height + 4,
        ),
        const Radius.circular(2),
      ),
      Paint()
        ..color = theme.text.primary
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2,
    );
  }

  @override
  bool shouldRepaint(_HuePainter old) => old.hue != hue;
}

/// Pointer + arrow-key handling shared by the colour rails.
class _InteractiveSurface extends StatelessWidget {
  const _InteractiveSurface({
    required this.child,
    required this.onPointer,
    required this.onArrow,
    required this.semanticsLabel,
  });

  final Widget child;
  final ValueChanged<Offset> onPointer;
  final void Function(int dx, int dy) onArrow;
  final String semanticsLabel;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: semanticsLabel,
      slider: true,
      child: TpFocusRing(
        radius: TpRadius.control,
        onTap: () {},
        child: Actions(
          actions: <Type, Action<Intent>>{
            _ArrowIntent: CallbackAction<_ArrowIntent>(
              onInvoke: (_ArrowIntent i) {
                onArrow(i.dx, i.dy);
                return null;
              },
            ),
          },
          child: Shortcuts(
            shortcuts: const <ShortcutActivator, Intent>{
              SingleActivator(LogicalKeyboardKey.arrowLeft): _ArrowIntent(-1, 0),
              SingleActivator(LogicalKeyboardKey.arrowRight): _ArrowIntent(1, 0),
              SingleActivator(LogicalKeyboardKey.arrowUp): _ArrowIntent(0, -1),
              SingleActivator(LogicalKeyboardKey.arrowDown): _ArrowIntent(0, 1),
            },
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTapDown: (TapDownDetails d) => onPointer(d.localPosition),
              onPanUpdate: (DragUpdateDetails d) => onPointer(d.localPosition),
              child: child,
            ),
          ),
        ),
      ),
    );
  }
}

class _ArrowIntent extends Intent {
  const _ArrowIntent(this.dx, this.dy);
  final int dx;
  final int dy;
}
