// Authentic 1:1 Hero Taskbar Stage.
//
// Renders pinned strips at exact Windows 11 taskbar height (48 px, 1:1 scale),
// honoring per-item `bar_bg_color`, `bar_width`, and `TpBarState` bottom status
// indicators against an independently toggleable Dark / Light Windows taskbar
// backdrop (`taskbarBackdropBrightnessProvider`).

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:taskpin_design/taskpin_design.dart';

import '../../../app/l10n.dart';
import '../../../core/app/app_providers.dart';
import '../../../core/config/config_schema.dart';

/// Authentic Windows 11 taskbar strip height.
const double kStageSegmentHeight = 48;

/// Maximum width of an auto-sized preview segment on the horizontal track.
const double kTaskbarSegmentMaxWidth = 320;

/// One segment in the 1:1 Hero Taskbar Stage.
class TaskbarPreviewSegment {
  const TaskbarPreviewSegment({
    required this.key,
    required this.index,
    required this.label,
    required this.content,
    required this.onTap,
    this.state = TpBarState.running,
    this.backgroundOverride,
    this.width,
    this.selected = false,
  });

  /// Stable key: the item index.
  final int key;

  /// Item index in `config.items`.
  final int index;

  /// Fallback label shown before the first run produces spans.
  final String label;

  /// Latest output spans.
  final TpBarContent content;

  /// Operational bar state (running / loading / stale / error).
  final TpBarState state;

  /// Per-item or global background override (null follows the simulated taskbar).
  final Color? backgroundOverride;

  /// Fixed width when `bar_width > 0`; null sizes to content.
  final double? width;

  /// True when this item is active in the workbench inspector.
  final bool selected;

  final VoidCallback onTap;
}

/// Anchored Hero Taskbar Stage: slim status/backdrop header + 1:1 taskbar bar.
class HeroTaskbarStage extends ConsumerWidget {
  const HeroTaskbarStage({
    super.key,
    required this.segments,
    required this.onReorder,
    this.emptyHint,
  });

  final List<TaskbarPreviewSegment> segments;
  final void Function(int oldIndex, int newIndex) onReorder;
  final String? emptyHint;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AppLocalizations l10n = context.l10n;
    final TaskPinTheme theme = TaskPinTheme.of(context);
    final Brightness backdrop = ref.watch(taskbarBackdropBrightnessProvider);
    final bool atCap = segments.length >= ConfigLimits.maxBars;

    return Container(
      color: theme.bg.cardSecondary,
      padding: const EdgeInsets.fromLTRB(
        TpSpacing.s16,
        TpSpacing.s8,
        TpSpacing.s16,
        TpSpacing.s12,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Row(
            children: <Widget>[
              Text(
                l10n.taskbarPinnedCount(segments.length, ConfigLimits.maxBars),
                style: TpTypography.caption.toTextStyle(tabular: true).copyWith(
                      color:
                          atCap ? theme.status.caution : theme.text.secondary,
                      fontWeight: atCap ? FontWeight.w600 : FontWeight.w400,
                    ),
              ),
              const Spacer(),
              _BackdropToggle(
                brightness: backdrop,
                onChanged: (Brightness next) {
                  ref.read(taskbarBackdropBrightnessProvider.notifier).state =
                      next;
                },
              ),
            ],
          ),
          const SizedBox(height: TpSpacing.s6),
          TaskbarStageStrip(
            segments: segments,
            onReorder: onReorder,
            emptyHint: emptyHint,
            backdropBrightness: backdrop,
          ),
        ],
      ),
    );
  }
}

/// Compact `[Dark | Light]` segmented toggle for the simulated Windows taskbar.
class _BackdropToggle extends StatelessWidget {
  const _BackdropToggle({
    required this.brightness,
    required this.onChanged,
  });

  final Brightness brightness;
  final ValueChanged<Brightness> onChanged;

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = context.l10n;
    final TaskPinTheme theme = TaskPinTheme.of(context);

    Widget pill(Brightness value, IconData icon, String label) {
      final bool active = brightness == value;
      return TpFocusRing(
        radius: TpRadius.segment,
        onTap: () => onChanged(value),
        child: Container(
          height: 22,
          padding: const EdgeInsets.symmetric(horizontal: TpSpacing.s8),
          decoration: BoxDecoration(
            color: active ? theme.bg.card : Colors.transparent,
            borderRadius: TpRadius.segment,
            border: Border.all(
              color: active ? theme.stroke.card : Colors.transparent,
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Icon(
                icon,
                size: 12,
                color: active ? theme.text.primary : theme.text.tertiary,
              ),
              const SizedBox(width: TpSpacing.s4),
              Text(
                label,
                style: TpTypography.caption.toTextStyle().copyWith(
                      color:
                          active ? theme.text.primary : theme.text.secondary,
                      fontWeight: active ? FontWeight.w600 : FontWeight.w400,
                    ),
              ),
            ],
          ),
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.all(TpSpacing.s2),
      decoration: BoxDecoration(
        color: theme.bg.window,
        borderRadius: TpRadius.control,
        border: Border.all(color: theme.stroke.divider),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          pill(Brightness.dark, TpIcons.darkMode, l10n.taskbarDark),
          pill(Brightness.light, TpIcons.lightMode, l10n.taskbarLight),
        ],
      ),
    );
  }
}

/// The 1:1 simulated Windows taskbar bar: scrollable segments left, live tray
/// clock right.
class TaskbarStageStrip extends StatelessWidget {
  const TaskbarStageStrip({
    super.key,
    required this.segments,
    required this.onReorder,
    this.emptyHint,
    this.backdropBrightness = Brightness.dark,
  });

  final List<TaskbarPreviewSegment> segments;

  /// Called with (oldIndex, newIndex) when a segment is dropped on another.
  final void Function(int oldIndex, int newIndex) onReorder;

  /// Shown when nothing is pinned.
  final String? emptyHint;

  /// Simulated Windows taskbar theme (independent of manager app theme).
  final Brightness backdropBrightness;

  @override
  Widget build(BuildContext context) {
    final TaskPinTheme theme = TaskPinTheme.of(context);
    final TpTaskbarSurfaceColors palette =
        theme.taskbarSurface(backdropBrightness);

    return Container(
      height: kStageSegmentHeight,
      decoration: BoxDecoration(
        color: palette.surface,
        borderRadius: TpRadius.slab,
        border: Border.all(color: palette.segmentBorder),
      ),
      clipBehavior: Clip.antiAlias,
      child: Row(
        children: <Widget>[
          Expanded(
            child: segments.isEmpty
                ? Align(
                    alignment: Alignment.centerLeft,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: TpSpacing.s12,
                      ),
                      child: Text(
                        emptyHint ?? '',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TpTypography.caption
                            .toTextStyle()
                            .copyWith(color: palette.defaultLabel),
                      ),
                    ),
                  )
                : SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    padding: const EdgeInsets.symmetric(
                      horizontal: TpSpacing.s4,
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: <Widget>[
                        for (int i = 0; i < segments.length; i++) ...<Widget>[
                          if (i > 0)
                            Center(
                              child: Container(
                                width: 1,
                                height: 20,
                                margin: const EdgeInsets.symmetric(
                                  horizontal: TpSpacing.s2,
                                ),
                                color: palette.divider,
                              ),
                            ),
                          _StageSegment(
                            segment: segments[i],
                            position: i,
                            palette: palette,
                            onReorder: onReorder,
                          ),
                        ],
                      ],
                    ),
                  ),
          ),
          Container(
            width: 1,
            height: 24,
            color: palette.divider,
          ),
          _TrayClock(palette: palette),
        ],
      ),
    );
  }
}

class _StageSegment extends StatefulWidget {
  const _StageSegment({
    required this.segment,
    required this.position,
    required this.palette,
    required this.onReorder,
  });

  final TaskbarPreviewSegment segment;
  final int position;
  final TpTaskbarSurfaceColors palette;
  final void Function(int oldIndex, int newIndex) onReorder;

  @override
  State<_StageSegment> createState() => _StageSegmentState();
}

class _StageSegmentState extends State<_StageSegment> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final TaskPinTheme theme = TaskPinTheme.of(context);
    final Widget chip = _SegmentChip(
      segment: widget.segment,
      palette: widget.palette,
      hovered: _hovered,
      elevated: false,
    );

    return DragTarget<int>(
      onWillAcceptWithDetails: (DragTargetDetails<int> d) =>
          d.data != widget.position,
      onAcceptWithDetails: (DragTargetDetails<int> d) =>
          widget.onReorder(d.data, widget.position),
      builder: (BuildContext context, List<int?> candidates, _) {
        final bool dropTarget = candidates.isNotEmpty;
        return Stack(
          alignment: Alignment.centerLeft,
          children: <Widget>[
            Draggable<int>(
              data: widget.position,
              feedback: Material(
                color: Colors.transparent,
                child: MouseRegion(
                  cursor: SystemMouseCursors.grabbing,
                  child: _SegmentChip(
                    segment: widget.segment,
                    palette: widget.palette,
                    hovered: true,
                    elevated: true,
                  ),
                ),
              ),
              childWhenDragging: Opacity(opacity: 0.35, child: chip),
              child: MouseRegion(
                cursor: SystemMouseCursors.click,
                onEnter: (_) => setState(() => _hovered = true),
                onExit: (_) => setState(() => _hovered = false),
                child: TpFocusRing(
                  radius: TpRadius.segment,
                  onTap: widget.segment.onTap,
                  child: chip,
                ),
              ),
            ),
            if (dropTarget)
              Positioned(
                left: 0,
                top: 4,
                bottom: 4,
                child: Container(
                  width: 2,
                  decoration: BoxDecoration(
                    color: theme.accent.fill,
                    borderRadius: TpRadius.chip,
                  ),
                ),
              ),
          ],
        );
      },
    );
  }
}

/// One 1:1 48 px plugin segment on the taskbar stage.
class _SegmentChip extends StatelessWidget {
  const _SegmentChip({
    required this.segment,
    required this.palette,
    required this.hovered,
    required this.elevated,
  });

  final TaskbarPreviewSegment segment;
  final TpTaskbarSurfaceColors palette;
  final bool hovered;
  final bool elevated;

  @override
  Widget build(BuildContext context) {
    final TaskPinTheme theme = TaskPinTheme.of(context);
    final bool empty = segment.content.isEmpty;
    final double? fixedWidth = segment.width;

    final Widget strip = empty
        ? Container(
            height: kStageSegmentHeight,
            width: fixedWidth,
            constraints: fixedWidth == null
                ? const BoxConstraints(
                    minWidth: 72,
                    maxWidth: kTaskbarSegmentMaxWidth,
                  )
                : null,
            color: segment.backgroundOverride ??
                (hovered ? palette.segment : palette.surface),
            child: Stack(
              fit: StackFit.passthrough,
              children: <Widget>[
                Align(
                  alignment: Alignment.centerLeft,
                  widthFactor: fixedWidth == null ? 1.0 : null,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: TpSpacing.s12,
                    ),
                    child: Text(
                      segment.label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TpTypography.caption.toTextStyle().copyWith(
                            color: palette.defaultLabel,
                          ),
                    ),
                  ),
                ),
                if (segment.state == TpBarState.error ||
                    segment.state == TpBarState.stale)
                  Positioned(
                    left: 0,
                    right: 0,
                    bottom: 2,
                    child: Center(
                      child: Container(
                        width: 16,
                        height: 2,
                        decoration: BoxDecoration(
                          color: TpBarPreviewStrip.stateColor(segment.state),
                          borderRadius: TpRadius.chip,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          )
        : ConstrainedBox(
            constraints: BoxConstraints(
              maxWidth: fixedWidth ?? kTaskbarSegmentMaxWidth,
            ),
            child: TpBarPreviewStrip(
              content: segment.content,
              height: kStageSegmentHeight,
              width: fixedWidth,
              backgroundOverride: segment.backgroundOverride,
              surfacePalette: palette,
              hovered: hovered,
              state: segment.state,
              showStateStrip: false,
              showBottomStatusBar: true,
            ),
          );

    return Container(
      height: kStageSegmentHeight,
      decoration: BoxDecoration(
        boxShadow: elevated ? theme.shadowDialog : null,
      ),
      foregroundDecoration: segment.selected
          ? BoxDecoration(
              border: Border.all(color: theme.accent.fill, width: 1.5),
              borderRadius: TpRadius.segment,
            )
          : null,
      child: strip,
    );
  }
}

/// Live-ticking simulated Windows tray clock at the right end of the taskbar.
class _TrayClock extends StatefulWidget {
  const _TrayClock({required this.palette});

  final TpTaskbarSurfaceColors palette;

  @override
  State<_TrayClock> createState() => _TrayClockState();
}

class _TrayClockState extends State<_TrayClock> {
  Timer? _timer;
  DateTime _now = DateTime.now();

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(const Duration(seconds: 30), (_) {
      if (mounted) {
        setState(() => _now = DateTime.now());
      }
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final String time = '${_now.hour.toString().padLeft(2, '0')}:'
        '${_now.minute.toString().padLeft(2, '0')}';
    final String date = '${_now.year}/${_now.month.toString().padLeft(2, '0')}/'
        '${_now.day.toString().padLeft(2, '0')}';

    return IgnorePointer(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: TpSpacing.s12),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Icon(TpIcons.network, size: 12, color: widget.palette.trayMuted),
            const SizedBox(width: TpSpacing.s6),
            Icon(TpIcons.volume, size: 12, color: widget.palette.trayMuted),
            const SizedBox(width: TpSpacing.s12),
            Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.end,
              children: <Widget>[
                Text(
                  time,
                  style: TpTypography.caption
                      .toTextStyle(tabular: true)
                      .copyWith(color: widget.palette.trayMuted),
                ),
                Text(
                  date,
                  style: TpTypography.caption
                      .toTextStyle(tabular: true)
                      .copyWith(
                        fontSize: 10,
                        color: widget.palette.trayLabel,
                      ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// Legacy caption header kept for compatibility.
class TaskbarPreviewHeader extends StatelessWidget {
  const TaskbarPreviewHeader({super.key, required this.count});

  final int count;

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = context.l10n;
    final TaskPinTheme theme = TaskPinTheme.of(context);
    return Text(
      l10n.taskbarPinnedCount(count, ConfigLimits.maxBars),
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: TpTypography.caption
          .toTextStyle(tabular: true)
          .copyWith(color: theme.text.secondary),
    );
  }
}
