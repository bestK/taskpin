// Shell components: AppShell, NavRail, PageHeader, Toolbar, SplitPane.
//
// These define the frame the management window lives in. The layout is a
// fixed navigation rail plus a content column (docs/VISUAL_SPEC.md §5.1).

import 'package:flutter/material.dart';
import 'package:flutter/services.dart'
    show LogicalKeyboardKey, SystemMouseCursors;

import '../theme/taskpin_theme.dart';
import '../tokens/motion.dart';
import '../tokens/radius.dart';
import '../tokens/spacing.dart';
import '../tokens/typography.dart';
import '../util/focus.dart';
import 'ui.dart';

/// One destination in the [TpNavRail].
class TpNavDestination {
  const TpNavDestination({
    required this.label,
    required this.icon,
    required this.route,
    this.badgeCount,
    this.badgeCritical = false,
  });

  final String label;
  final IconData icon;

  /// Route path this destination navigates to. The shell does not own the
  /// router; it just reports the path.
  final String route;

  /// Optional count shown at the trailing edge. Null or 0 hides it.
  final int? badgeCount;

  /// When true the badge is a `status/critical` pill with white text, used for
  /// the error count on the log destination.
  final bool badgeCritical;
}

/// Collapsible left navigation rail for the desktop workbench.
///
/// Expands to [TpControlSize.navWidth] (164 px) on wide windows and collapses
/// to [TpControlSize.navCompactWidth] (52 px, icon-only with tooltips) below
/// [collapseBreakpoint] (default 1040 px), unless [compact] is forced.
///
/// Active items show a 2 px left [TaskPinTheme.accent] indicator bar and
/// [TaskPinTheme.navActive] fill. Both critical and non-critical [badgeCount]
/// values are rendered.
class TpNavRail extends StatelessWidget {
  const TpNavRail({
    super.key,
    required this.destinations,
    required this.selectedRoute,
    required this.onSelect,
    this.compact,
    this.collapseBreakpoint = TpControlSize.navCollapseBreakpoint,
    this.footer = const <Widget>[],
  });

  final List<TpNavDestination> destinations;
  final String selectedRoute;
  final ValueChanged<String> onSelect;

  /// Explicit compact override. When null, collapses automatically below
  /// [collapseBreakpoint].
  final bool? compact;

  /// Window width below which the rail collapses to icons only.
  final double collapseBreakpoint;

  /// Bottom-anchored actions (e.g. Diagnostics, Bars Active, Theme toggle).
  final List<Widget> footer;

  @override
  Widget build(BuildContext context) {
    final TaskPinTheme theme = TaskPinTheme.of(context);
    final bool isCompact =
        compact ?? (MediaQuery.sizeOf(context).width < collapseBreakpoint);
    final double width =
        isCompact ? TpControlSize.navCompactWidth : TpControlSize.navWidth;

    return Container(
      width: width,
      decoration: BoxDecoration(
        color: theme.bg.window,
        border: Border(right: BorderSide(color: theme.stroke.divider)),
      ),
      padding: EdgeInsets.symmetric(
        horizontal: isCompact ? TpSpacing.s6 : TpSpacing.s8,
        vertical: TpSpacing.s8,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          for (int i = 0; i < destinations.length; i++) ...<Widget>[
            if (i > 0) const SizedBox(height: TpSpacing.s2),
            _TpNavRailItem(
              destination: destinations[i],
              selected: destinations[i].route == selectedRoute,
              compact: isCompact,
              onTap: () => onSelect(destinations[i].route),
            ),
          ],
          const Spacer(),
          if (footer.isNotEmpty) ...<Widget>[
            const Padding(
              padding: EdgeInsets.symmetric(vertical: TpSpacing.s8),
              child: TpDivider(),
            ),
            for (int i = 0; i < footer.length; i++) ...<Widget>[
              if (i > 0) const SizedBox(height: TpSpacing.s4),
              footer[i],
            ],
          ],
        ],
      ),
    );
  }
}

class _TpNavRailItem extends StatelessWidget {
  const _TpNavRailItem({
    required this.destination,
    required this.selected,
    required this.compact,
    required this.onTap,
  });

  final TpNavDestination destination;
  final bool selected;
  final bool compact;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final TaskPinTheme theme = TaskPinTheme.of(context);
    final int? count = destination.badgeCount;
    final bool hasBadge = count != null && count > 0;
    final bool critical = destination.badgeCritical;

    return TpHoverBuilder(
      builder: (BuildContext context, bool hovered) {
        final Color bg = selected
            ? theme.navActive
            : (hovered ? theme.subtle.hover : Colors.transparent);
        final Color iconColor = selected
            ? theme.accent.text
            : (hovered ? theme.text.primary : theme.text.secondary);
        final Color labelColor = selected
            ? theme.navActiveText
            : (hovered ? theme.text.primary : theme.text.secondary);

        final Widget item = TpFocusRing(
          radius: TpRadius.control,
          onTap: onTap,
          child: AnimatedContainer(
            duration: TpMotion.resolve(context, TpMotion.fast),
            curve: TpMotion.linear,
            height: TpControlSize.navItem,
            decoration: BoxDecoration(
              color: bg,
              borderRadius: TpRadius.control,
            ),
            child: Stack(
              children: <Widget>[
                if (selected)
                  Positioned(
                    left: 0,
                    top: 8,
                    bottom: 8,
                    child: Container(
                      width: 2,
                      decoration: BoxDecoration(
                        color: theme.accent.fill,
                        borderRadius: TpRadius.chip,
                      ),
                    ),
                  ),
                if (compact)
                  Center(
                    child: Stack(
                      clipBehavior: Clip.none,
                      children: <Widget>[
                        Icon(destination.icon, size: 16, color: iconColor),
                        if (hasBadge)
                          Positioned(
                            right: -7,
                            top: -6,
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 4,
                                vertical: 1,
                              ),
                              decoration: BoxDecoration(
                                color: critical
                                    ? theme.status.critical
                                    : theme.bg.cardSecondary,
                                borderRadius: TpRadius.chip,
                                border: critical
                                    ? null
                                    : Border.all(color: theme.stroke.card),
                              ),
                              child: Text(
                                count > 99 ? '99+' : '$count',
                                style: TpTypography.caption
                                    .toTextStyle(tabular: true)
                                    .copyWith(
                                      fontSize: 10,
                                      height: 1.1,
                                      fontWeight: FontWeight.w600,
                                      color: critical
                                          ? theme.accent.onFill
                                          : theme.text.secondary,
                                    ),
                              ),
                            ),
                          ),
                      ],
                    ),
                  )
                else
                  Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: TpSpacing.s12,
                    ),
                    child: Row(
                      children: <Widget>[
                        Icon(destination.icon, size: 16, color: iconColor),
                        const SizedBox(width: TpSpacing.s8),
                        Expanded(
                          child: Text(
                            destination.label,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: (selected
                                    ? TpTypography.bodyStrong
                                    : TpTypography.body)
                                .toTextStyle()
                                .copyWith(color: labelColor),
                          ),
                        ),
                        if (hasBadge) ...<Widget>[
                          const SizedBox(width: TpSpacing.s6),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: TpSpacing.s6,
                              vertical: 1,
                            ),
                            decoration: BoxDecoration(
                              color: critical
                                  ? theme.status.critical
                                  : theme.bg.cardSecondary,
                              borderRadius: TpRadius.chip,
                              border: critical
                                  ? null
                                  : Border.all(color: theme.stroke.card),
                            ),
                            child: Text(
                              '$count',
                              style: TpTypography.caption
                                  .toTextStyle(tabular: true)
                                  .copyWith(
                                    fontWeight: FontWeight.w600,
                                    color: critical
                                        ? theme.accent.onFill
                                        : theme.text.secondary,
                                  ),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
              ],
            ),
          ),
        );

        if (compact) {
          return Tooltip(
            message: hasBadge ? '${destination.label} ($count)' : destination.label,
            child: item,
          );
        }
        return item;
      },
    );
  }
}

/// Legacy centered top navigation bar retained for migration compatibility.
class TpTopNav extends StatelessWidget {
  const TpTopNav({
    super.key,
    required this.destinations,
    required this.selectedRoute,
    required this.onSelect,
    this.leading,
    this.trailing,
  });

  final List<TpNavDestination> destinations;
  final String selectedRoute;
  final ValueChanged<String> onSelect;
  final Widget? leading;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final TaskPinTheme theme = TaskPinTheme.of(context);
    return Container(
      height: TpControlSize.topNav,
      foregroundDecoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: theme.stroke.divider)),
      ),
      child: Stack(
        children: <Widget>[
          Center(
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                for (int i = 0; i < destinations.length; i++) ...<Widget>[
                  if (i > 0) const SizedBox(width: TpSpacing.s8),
                  _TpTopNavItem(
                    destination: destinations[i],
                    selected: destinations[i].route == selectedRoute,
                    onTap: () => onSelect(destinations[i].route),
                  ),
                ],
              ],
            ),
          ),
          if (leading != null)
            Positioned(
              left: TpSpacing.s24,
              top: 0,
              bottom: 0,
              child: Center(child: leading),
            ),
          if (trailing != null)
            Positioned(
              right: TpSpacing.s24,
              top: 0,
              bottom: 0,
              child: Center(child: trailing),
            ),
        ],
      ),
    );
  }
}

class _TpTopNavItem extends StatelessWidget {
  const _TpTopNavItem({
    required this.destination,
    required this.selected,
    required this.onTap,
  });

  final TpNavDestination destination;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final TaskPinTheme theme = TaskPinTheme.of(context);
    final int? count = destination.badgeCount;
    final bool showBadge =
        destination.badgeCritical && count != null && count > 0;

    return TpHoverBuilder(
      builder: (BuildContext context, bool hovered) {
        final Color fg =
            selected || hovered ? theme.text.primary : theme.text.secondary;
        return TpFocusRing(
          radius: TpRadius.chip,
          onTap: onTap,
          child: SizedBox(
            height: TpControlSize.topNav,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: TpSpacing.s12),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  const SizedBox(height: TpSpacing.s6),
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      Text(
                        destination.label,
                        style: TpTypography.body.toTextStyle().copyWith(
                              fontSize: 13,
                              color: fg,
                              fontWeight:
                                  selected ? FontWeight.w600 : FontWeight.w400,
                            ),
                      ),
                      if (showBadge) ...<Widget>[
                        const SizedBox(width: TpSpacing.s6),
                        Text(
                          '$count',
                          style: TpTypography.caption
                              .toTextStyle(tabular: true)
                              .copyWith(color: theme.status.critical),
                        ),
                      ],
                    ],
                  ),
                  const SizedBox(height: TpSpacing.s4),
                  AnimatedContainer(
                    duration: TpMotion.resolve(context, TpMotion.slow),
                    curve: TpMotion.resolveCurve(context, TpMotion.stage),
                    width: selected ? 16 : 0,
                    height: 2,
                    decoration: BoxDecoration(
                      color: theme.text.primary,
                      borderRadius: TpRadius.chip,
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

/// Legacy stage backdrop retained as a zero-overhead static wrapper during
/// migration (no spotlight drift or radial glow).
class TpStageBackdrop extends StatelessWidget {
  const TpStageBackdrop({super.key, this.animate = false});

  final bool animate;

  @override
  Widget build(BuildContext context) => const SizedBox.shrink();
}

/// Legacy entrance wrapper retained as a zero-ceremony pass-through during
/// migration (no fade/rise stagger).
class TpEntrance extends StatelessWidget {
  const TpEntrance({
    super.key,
    required this.child,
    this.delay = Duration.zero,
    this.duration = Duration.zero,
    this.lift = false,
  });

  final Widget child;
  final Duration delay;
  final Duration duration;
  final bool lift;

  @override
  Widget build(BuildContext context) => child;
}

/// One segment of a breadcrumb. [onTap] is null on the last segment.
class TpBreadcrumbSegment {
  const TpBreadcrumbSegment({required this.label, this.onTap});

  final String label;
  final VoidCallback? onTap;
}

/// Title-sized breadcrumb, for example "Projects > Rich". Earlier segments
/// are tappable text.secondary. The last segment is text.primary.
class TpBreadcrumb extends StatelessWidget {
  const TpBreadcrumb({
    super.key,
    required this.segments,
    this.role = TpTypography.title,
  });

  final List<TpBreadcrumbSegment> segments;

  /// Type role for every segment. Second-level pages pass `headline`.
  final TpTextStyleSpec role;

  @override
  Widget build(BuildContext context) {
    final TaskPinTheme theme = TaskPinTheme.of(context);
    final List<Widget> parts = <Widget>[];
    for (int i = 0; i < segments.length; i++) {
      final TpBreadcrumbSegment s = segments[i];
      final bool last = i == segments.length - 1;
      if (i > 0) {
        parts.add(Padding(
          padding: const EdgeInsets.symmetric(horizontal: TpSpacing.s8),
          child: Text(
            '›',
            style: role
                .toTextStyle()
                .copyWith(color: theme.text.tertiary),
          ),
        ));
      }
      final TextStyle style = role.toTextStyle().copyWith(
            color: last ? theme.text.primary : theme.text.secondary,
          );
      if (last || s.onTap == null) {
        parts.add(Text(s.label, style: style));
      } else {
        parts.add(TpFocusRing(
          radius: TpRadius.control,
          onTap: s.onTap,
          child: Text(s.label, style: style),
        ));
      }
    }
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: parts,
    );
  }
}

/// Page title row: title (or breadcrumb) on the left, actions on the right.
class TpPageHeader extends StatelessWidget {
  const TpPageHeader({
    super.key,
    this.title,
    this.breadcrumb,
    this.description,
    this.subtitle,
    this.actions = const <Widget>[],
    this.padding = const EdgeInsets.fromLTRB(
      TpSpacing.s24,
      TpSpacing.s20,
      TpSpacing.s24,
      TpSpacing.s16,
    ),
  }) : assert(title != null || breadcrumb != null);

  /// Page title (title role). Ignored when [breadcrumb] is set.
  final String? title;

  /// Path segments, shown instead of [title].
  final List<TpBreadcrumbSegment>? breadcrumb;

  /// One line under the title.
  final String? description;

  /// A widget under the title, for content the description cannot express
  /// (the status line with coloured dots).
  final Widget? subtitle;

  /// Right-aligned actions, 8 apart.
  final List<Widget> actions;

  /// Space around the header row.
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    final TaskPinTheme theme = TaskPinTheme.of(context);
    final String? descriptionText = description;
    final List<TpBreadcrumbSegment>? crumbs = breadcrumb;

    final Widget heading = crumbs != null && crumbs.isNotEmpty
        ? TpBreadcrumb(segments: crumbs)
        : Text(
            title ?? '',
            style: TpTypography.title
                .toTextStyle()
                .copyWith(color: theme.text.primary),
          );

    final Widget headingBlock = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        heading,
        if (descriptionText != null) ...<Widget>[
          const SizedBox(height: TpSpacing.s4),
          Text(
            descriptionText,
            style: TpTypography.body
                .toTextStyle()
                .copyWith(color: theme.text.secondary),
          ),
        ],
        if (subtitle != null) ...<Widget>[
          const SizedBox(height: TpSpacing.s8),
          subtitle!,
        ],
      ],
    );

    final Widget actionRow = Row(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        for (int i = 0; i < actions.length; i++) ...<Widget>[
          if (i > 0) const SizedBox(width: TpSpacing.buttonGap),
          actions[i],
        ],
      ],
    );

    return Padding(
      padding: padding,
      child: LayoutBuilder(
        builder: (BuildContext context, BoxConstraints constraints) {
          // Narrow: the actions move under the title instead of squeezing it.
          if (actions.isNotEmpty && constraints.maxWidth < 760) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                headingBlock,
                const SizedBox(height: TpSpacing.s16),
                actionRow,
              ],
            );
          }
          return Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: <Widget>[
              Expanded(child: headingBlock),
              if (actions.isNotEmpty) ...<Widget>[
                const SizedBox(width: TpSpacing.s16),
                actionRow,
              ],
            ],
          );
        },
      ),
    );
  }
}

/// A horizontal toolbar: leading content, a flexible gap, trailing actions.
class TpToolbar extends StatelessWidget {
  const TpToolbar({
    super.key,
    this.leading = const <Widget>[],
    this.trailing = const <Widget>[],
    this.height = TpControlSize.titleBar,
  });

  final List<Widget> leading;
  final List<Widget> trailing;
  final double height;

  @override
  Widget build(BuildContext context) {
    final TaskPinTheme theme = TaskPinTheme.of(context);

    return Container(
      height: height,
      padding: const EdgeInsets.symmetric(horizontal: TpSpacing.s16),
      decoration: BoxDecoration(
        color: theme.bg.window,
        border: Border(bottom: BorderSide(color: theme.stroke.divider)),
      ),
      child: Row(
        children: <Widget>[
          for (int i = 0; i < leading.length; i++) ...<Widget>[
            if (i > 0) const SizedBox(width: TpSpacing.s8),
            leading[i],
          ],
          const Spacer(),
          for (int i = 0; i < trailing.length; i++) ...<Widget>[
            if (i > 0) const SizedBox(width: TpSpacing.s8),
            trailing[i],
          ],
        ],
      ),
    );
  }
}

/// A two-pane split: a fixed-width master and a flexible detail.
///
/// Draggable, and keyboard-operable: arrow keys nudge the divider. A resize
/// affordance that only works with a mouse is exactly the kind of thing the
/// focus work is meant to eliminate.
class TpSplitPane extends StatefulWidget {
  const TpSplitPane({
    super.key,
    required this.master,
    required this.detail,
    this.initialMasterWidth = 320,
    this.minMasterWidth = 240,
    this.maxMasterWidth = 560,
    this.masterWidth,
    this.onMasterWidthChanged,
  });

  final Widget master;
  final Widget detail;
  final double initialMasterWidth;
  final double minMasterWidth;
  final double maxMasterWidth;

  /// Controlled width. When provided the widget follows it.
  final double? masterWidth;
  final ValueChanged<double>? onMasterWidthChanged;

  @override
  State<TpSplitPane> createState() => _TpSplitPaneState();
}

class _TpSplitPaneState extends State<TpSplitPane> {
  late double _width = widget.masterWidth ?? widget.initialMasterWidth;

  @override
  void didUpdateWidget(TpSplitPane oldWidget) {
    super.didUpdateWidget(oldWidget);
    final double? controlled = widget.masterWidth;
    if (controlled != null && controlled != _width) {
      setState(() => _width = controlled);
    }
  }

  void _setWidth(double next) {
    final double clamped =
        next.clamp(widget.minMasterWidth, widget.maxMasterWidth);
    if (clamped == _width) {
      return;
    }
    setState(() => _width = clamped);
    widget.onMasterWidthChanged?.call(clamped);
  }

  @override
  Widget build(BuildContext context) {
    final TaskPinTheme theme = TaskPinTheme.of(context);

    return Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        SizedBox(width: _width, child: widget.master),
        MouseRegion(
          cursor: SystemMouseCursors.resizeLeftRight,
          child: TpFocusRing(
            radius: TpRadius.controlValue == 0
                ? BorderRadius.zero
                : const BorderRadius.all(Radius.circular(TpRadius.controlValue)),
            onActivate: () {},
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onHorizontalDragUpdate: (DragUpdateDetails d) =>
                  _setWidth(_width + d.delta.dx),
              child: Actions(
                actions: <Type, Action<Intent>>{
                  // Arrow keys nudge the divider, so the pane is resizable
                  // without a mouse.
                  _TpResizeIntent: CallbackAction<_TpResizeIntent>(
                    onInvoke: (_TpResizeIntent i) {
                      _setWidth(_width + i.delta);
                      return null;
                    },
                  ),
                },
                child: Shortcuts(
                  shortcuts: const <ShortcutActivator, Intent>{
                    SingleActivator(LogicalKeyboardKey.arrowLeft):
                        _TpResizeIntent(-16.0),
                    SingleActivator(LogicalKeyboardKey.arrowRight):
                        _TpResizeIntent(16.0),
                  },
                  child: SizedBox(
                    width: TpSpacing.s6,
                    child: Center(
                      child: Container(
                        width: 1,
                        color: theme.stroke.divider,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
        Expanded(child: widget.detail),
      ],
    );
  }
}

/// Intent for keyboard resizing of [TpSplitPane].
class _TpResizeIntent extends Intent {
  const _TpResizeIntent(this.delta);

  final double delta;
}
