// Page frame: compact single-row 22 px header + scrollable content, or
// full-bleed workbench mode for Master-Detail views.

import 'package:flutter/material.dart';
import 'package:taskpin_design/taskpin_design.dart';

/// Content width above which the wider page margin applies.
const double kPageWideBreakpoint = 1000;

/// Maximum width of centered page content.
const double kPageMaxContentWidth = TpSpacing.pageMaxWidth;

/// A routed page: compact single-row header and scrollable column of
/// [children], or a [fullBleed] container for split workbenches.
class AppPage extends StatelessWidget {
  const AppPage({
    super.key,
    this.title,
    this.breadcrumb,
    this.subtitle,
    this.headerTrailing = const <Widget>[],
    this.actions = const <Widget>[],
    this.children = const <Widget>[],
    this.stage,
    this.hero,
    this.fullBleed = false,
    this.body,
  }) : assert(
          fullBleed || title != null || breadcrumb != null || hero != null,
        );

  /// Page title (`TpTypography.title`, 22/28 w600). Ignored when [breadcrumb]
  /// is set.
  final String? title;

  /// Path shown instead of [title] on a detail page.
  final List<TpBreadcrumbSegment>? breadcrumb;

  /// Optional concise line or status widget under the title.
  final Widget? subtitle;

  /// Controls placed inline to the left of [actions] on the title row.
  final List<Widget> headerTrailing;

  /// Right-aligned header actions on the title row.
  final List<Widget> actions;

  /// Page content under the header.
  final List<Widget> children;

  /// Deprecated legacy backdrop parameter (ignored — no spotlight chrome).
  final Widget? stage;

  /// Optional replacement for the title widget.
  final Widget? hero;

  /// Removes outer padding, maxWidth clamping, header chrome, and scroll view
  /// so Master-Detail workbenches own the full pane height.
  final bool fullBleed;

  /// Single child used when [fullBleed] is true (falls back to [children]).
  final Widget? body;

  @override
  Widget build(BuildContext context) {
    if (fullBleed) {
      return body ??
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: children,
          );
    }

    return LayoutBuilder(
      builder: (BuildContext context, BoxConstraints constraints) {
        final double margin = constraints.maxWidth < kPageWideBreakpoint
            ? TpSpacing.pageMarginNarrow
            : TpSpacing.pageMarginWide;
        final List<Widget> allActions = <Widget>[
          ...headerTrailing,
          ...actions,
        ];

        return SingleChildScrollView(
          padding: EdgeInsets.fromLTRB(margin, TpSpacing.s16, margin, 32),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: kPageMaxContentWidth),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  _CompactPageHeader(
                    title: title,
                    breadcrumb: breadcrumb,
                    subtitle: subtitle,
                    hero: hero,
                    actions: allActions,
                  ),
                  ...children,
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

/// Compact single-row page header: 22 px title left, inline actions right.
class _CompactPageHeader extends StatelessWidget {
  const _CompactPageHeader({
    required this.title,
    required this.breadcrumb,
    required this.subtitle,
    required this.hero,
    required this.actions,
  });

  final String? title;
  final List<TpBreadcrumbSegment>? breadcrumb;
  final Widget? subtitle;
  final Widget? hero;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) {
    final TaskPinTheme theme = TaskPinTheme.of(context);
    final List<TpBreadcrumbSegment>? crumbs = breadcrumb;

    final Widget heading = hero ??
        (crumbs != null && crumbs.isNotEmpty
            ? TpBreadcrumb(segments: crumbs, role: TpTypography.title)
            : Text(
                title ?? '',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TpTypography.title
                    .toTextStyle()
                    .copyWith(color: theme.text.primary),
              ));

    final Widget headingBlock = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        heading,
        if (subtitle != null) ...<Widget>[
          const SizedBox(height: TpSpacing.s4),
          subtitle!,
        ],
      ],
    );

    final Widget actionRow = Wrap(
      spacing: TpSpacing.s8,
      runSpacing: TpSpacing.s8,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: actions,
    );

    return Padding(
      padding: const EdgeInsets.only(bottom: TpSpacing.s12),
      child: LayoutBuilder(
        builder: (BuildContext context, BoxConstraints constraints) {
          if (actions.isNotEmpty && constraints.maxWidth < 640) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                headingBlock,
                const SizedBox(height: TpSpacing.s12),
                actionRow,
              ],
            );
          }
          return Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: <Widget>[
              Expanded(child: headingBlock),
              if (actions.isNotEmpty) ...<Widget>[
                const SizedBox(width: TpSpacing.s12),
                actionRow,
              ],
            ],
          );
        },
      ),
    );
  }
}
