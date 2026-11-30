// The manager window shell: 36 px Win32/macOS caption bar, collapsible left
// navigation rail, slim bars-paused banner, routed page, slide-over live
// diagnostics drawer, and global keyboard shortcuts.
//
// The taskbar bars are native windows, not widgets. Nothing here draws them.

import 'dart:async' show unawaited;
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show LogicalKeyboardKey;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:taskpin_design/taskpin_design.dart';

import '../../core/app/app_providers.dart';
import '../../core/bar/bar_controller.dart';
import '../../core/bar/bar_source.dart' show resolveScriptPath;
import '../../core/config/config_providers.dart';
import '../../core/config/config_schema.dart';
import '../../features/diagnostics/diagnostics_drawer.dart';
import '../../features/dialogs/inline_dialog_layer.dart';
import '../../features/signals/widgets/item_status.dart';
import '../../ui/widgets/title_bar.dart';
import '../l10n.dart';
import 'routes.dart';

/// Legacy theme mode provider retained for backward compatibility with tests.
/// Production code reads and writes [persistedThemeModeProvider].
final StateProvider<ThemeMode> appThemeModeProvider =
    StateProvider<ThemeMode>((Ref ref) => ThemeMode.system);

/// The shell frame.
class AppShell extends ConsumerWidget {
  const AppShell({super.key, required this.location, required this.child});

  /// The current location, from `GoRouterState.uri.path`.
  final String location;

  /// The routed page.
  final Widget child;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final TaskPinTheme theme = TaskPinTheme.of(context);
    final AppLocalizations l10n = context.l10n;
    final String section = AppRoutes.sectionOf(location);

    final TaskPinConfig config = ref.watch(configProvider);
    final Map<int, BarSnapshot> bars =
        ref.watch(barControllerProvider.select((BarState s) => s.bars));
    final bool barsEnabled = ref.watch(barsEnabledProvider);
    final bool drawerOpen = ref.watch(diagnosticsDrawerOpenProvider);
    final ThemeMode themeMode = ref.watch(persistedThemeModeProvider);
    final int errorCount =
        countItemsWithErrors(config.items, bars, _baseDir(ref));

    final bool compactRail =
        MediaQuery.sizeOf(context).width < TpControlSize.navCollapseBreakpoint;

    final Map<ShortcutActivator, VoidCallback> shortcuts =
        <ShortcutActivator, VoidCallback>{
      const SingleActivator(LogicalKeyboardKey.digit1, control: true): () =>
          context.go(AppRoutes.signals),
      const SingleActivator(LogicalKeyboardKey.digit2, control: true): () =>
          context.go(AppRoutes.market),
      const SingleActivator(LogicalKeyboardKey.digit3, control: true): () =>
          context.go(AppRoutes.settings),
      const SingleActivator(LogicalKeyboardKey.comma, control: true): () =>
          context.go(AppRoutes.settings),
      const SingleActivator(LogicalKeyboardKey.keyJ, control: true): () =>
          ref.read(diagnosticsDrawerOpenProvider.notifier).state = !drawerOpen,
      const SingleActivator(
        LogicalKeyboardKey.keyR,
        control: true,
        shift: true,
      ): () => unawaited(ref.read(barControllerProvider.notifier).refreshAll()),
      if (drawerOpen)
        const SingleActivator(LogicalKeyboardKey.escape): () =>
            ref.read(diagnosticsDrawerOpenProvider.notifier).state = false,
    };

    return _withInlineDialogs(
      CallbackShortcuts(
        bindings: shortcuts,
        child: Scaffold(
          backgroundColor: theme.bg.window,
          body: Column(
            children: <Widget>[
              // 36 px native caption bar (geometry locked with C++ WM_NCHITTEST).
              const TitleBar(),
              Expanded(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: <Widget>[
                    TpNavRail(
                      compact: compactRail,
                      selectedRoute: section,
                      onSelect: (String route) => context.go(route),
                      destinations: <TpNavDestination>[
                        TpNavDestination(
                          label: l10n.navProjects,
                          icon: TpIcons.signals,
                          route: AppRoutes.signals,
                          badgeCount: config.items.length,
                        ),
                        TpNavDestination(
                          label: l10n.marketTitle,
                          icon: TpIcons.market,
                          route: AppRoutes.market,
                        ),
                        TpNavDestination(
                          label: l10n.mainSettings,
                          icon: TpIcons.settings,
                          route: AppRoutes.settings,
                        ),
                      ],
                      footer: <Widget>[
                        _RailFooterButton(
                          compact: compactRail,
                          icon: TpIcons.diagnostics,
                          label: l10n.diagnosticsTitle,
                          active: drawerOpen,
                          badgeCount: errorCount,
                          badgeCritical: true,
                          onTap: () => ref
                              .read(diagnosticsDrawerOpenProvider.notifier)
                              .state = !drawerOpen,
                        ),
                        _RailFooterButton(
                          compact: compactRail,
                          icon: barsEnabled ? TpIcons.play : TpIcons.pause,
                          label: barsEnabled ? l10n.barsActive : l10n.barsPaused,
                          statusDot: barsEnabled
                              ? TpStateKind.success
                              : TpStateKind.caution,
                          onTap: () => ref
                              .read(barsEnabledProvider.notifier)
                              .state = !barsEnabled,
                        ),
                        _RailFooterButton(
                          compact: compactRail,
                          icon: _themeIcon(themeMode),
                          label: _themeLabel(themeMode, l10n),
                          onTap: () => ref
                              .read(persistedThemeModeProvider.notifier)
                              .setMode(_nextThemeMode(themeMode)),
                        ),
                      ],
                    ),
                    Expanded(
                      child: TpToastHost(
                        child: Stack(
                          fit: StackFit.expand,
                          children: <Widget>[
                            Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: <Widget>[
                                if (!barsEnabled)
                                  _BarsPausedBanner(
                                    onResume: () => ref
                                        .read(barsEnabledProvider.notifier)
                                        .state = true,
                                  ),
                                Expanded(child: child),
                              ],
                            ),
                            if (drawerOpen) const DiagnosticsDrawer(),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  static IconData _themeIcon(ThemeMode mode) => switch (mode) {
        ThemeMode.system => TpIcons.systemTheme,
        ThemeMode.light => TpIcons.lightMode,
        ThemeMode.dark => TpIcons.darkMode,
      };

  static String _themeLabel(ThemeMode mode, AppLocalizations l10n) =>
      switch (mode) {
        ThemeMode.system => l10n.themeSystem,
        ThemeMode.light => l10n.themeLight,
        ThemeMode.dark => l10n.themeDark,
      };

  static ThemeMode _nextThemeMode(ThemeMode mode) => switch (mode) {
        ThemeMode.system => ThemeMode.light,
        ThemeMode.light => ThemeMode.dark,
        ThemeMode.dark => ThemeMode.system,
      };

  /// The shell plus the inline-dialog layer.
  static Widget _withInlineDialogs(Widget shell) => Stack(
        fit: StackFit.expand,
        children: <Widget>[
          shell,
          const InlineDialogLayer(),
        ],
      );

  static String _baseDir(WidgetRef ref) {
    try {
      return ref.read(configRepositoryProvider).paths.baseDir;
    } on Object {
      return '';
    }
  }
}

/// Slim inline banner displayed when taskbar strips are globally paused.
class _BarsPausedBanner extends StatelessWidget {
  const _BarsPausedBanner({required this.onResume});

  final VoidCallback onResume;

  @override
  Widget build(BuildContext context) {
    final TaskPinTheme theme = TaskPinTheme.of(context);
    final AppLocalizations l10n = context.l10n;

    return Container(
      height: 36,
      padding: const EdgeInsets.symmetric(horizontal: TpSpacing.s16),
      decoration: BoxDecoration(
        color: theme.stateSubtle(TpStateKind.caution),
        border: Border(bottom: BorderSide(color: theme.stroke.divider)),
      ),
      child: Row(
        children: <Widget>[
          Icon(TpIcons.pause, size: 14, color: theme.status.caution),
          const SizedBox(width: TpSpacing.s8),
          Expanded(
            child: Text(
              l10n.barsPausedBanner,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TpTypography.caption
                  .toTextStyle()
                  .copyWith(color: theme.text.primary),
            ),
          ),
          const SizedBox(width: TpSpacing.s8),
          TpButton(
            label: l10n.barsResume,
            compact: true,
            onPressed: onResume,
          ),
        ],
      ),
    );
  }
}

/// One compact action item in the navigation rail footer.
class _RailFooterButton extends StatelessWidget {
  const _RailFooterButton({
    required this.compact,
    required this.icon,
    required this.label,
    required this.onTap,
    this.active = false,
    this.badgeCount,
    this.badgeCritical = false,
    this.statusDot,
  });

  final bool compact;
  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final bool active;
  final int? badgeCount;
  final bool badgeCritical;
  final TpStateKind? statusDot;

  @override
  Widget build(BuildContext context) {
    final TaskPinTheme theme = TaskPinTheme.of(context);
    final int? count = badgeCount;
    final bool hasBadge = count != null && count > 0;

    return TpHoverBuilder(
      builder: (BuildContext context, bool hovered) {
        final Color bg = active
            ? theme.navActive
            : (hovered ? theme.subtle.hover : Colors.transparent);
        final Color iconColor = active
            ? theme.accent.text
            : (hovered ? theme.text.primary : theme.text.secondary);
        final Color fg = active
            ? theme.navActiveText
            : (hovered ? theme.text.primary : theme.text.secondary);

        final Widget body = TpFocusRing(
          radius: TpRadius.control,
          onTap: onTap,
          child: AnimatedContainer(
            duration: TpMotion.resolve(context, TpMotion.fast),
            height: TpControlSize.navItem,
            decoration: BoxDecoration(
              color: bg,
              borderRadius: TpRadius.control,
            ),
            child: compact
                ? Center(
                    child: Stack(
                      clipBehavior: Clip.none,
                      children: <Widget>[
                        Icon(icon, size: 16, color: iconColor),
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
                                color: badgeCritical
                                    ? theme.status.critical
                                    : theme.bg.cardSecondary,
                                borderRadius: TpRadius.chip,
                              ),
                              child: Text(
                                count > 99 ? '99+' : '$count',
                                style: TpTypography.caption
                                    .toTextStyle(tabular: true)
                                    .copyWith(
                                      fontSize: 10,
                                      height: 1.1,
                                      fontWeight: FontWeight.w600,
                                      color: badgeCritical
                                          ? theme.accent.onFill
                                          : theme.text.secondary,
                                    ),
                              ),
                            ),
                          )
                        else if (statusDot != null)
                          Positioned(
                            right: -3,
                            top: -3,
                            child: TpStatusDot(kind: statusDot!, size: 6),
                          ),
                      ],
                    ),
                  )
                : Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: TpSpacing.s12,
                    ),
                    child: Row(
                      children: <Widget>[
                        Icon(icon, size: 16, color: iconColor),
                        const SizedBox(width: TpSpacing.s8),
                        Expanded(
                          child: Text(
                            label,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TpTypography.body
                                .toTextStyle()
                                .copyWith(color: fg),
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
                              color: badgeCritical
                                  ? theme.status.critical
                                  : theme.bg.cardSecondary,
                              borderRadius: TpRadius.chip,
                            ),
                            child: Text(
                              '$count',
                              style: TpTypography.caption
                                  .toTextStyle(tabular: true)
                                  .copyWith(
                                    fontWeight: FontWeight.w600,
                                    color: badgeCritical
                                        ? theme.accent.onFill
                                        : theme.text.secondary,
                                  ),
                            ),
                          ),
                        ] else if (statusDot != null) ...<Widget>[
                          const SizedBox(width: TpSpacing.s6),
                          TpStatusDot(kind: statusDot!, size: 6),
                        ],
                      ],
                    ),
                  ),
          ),
        );

        if (compact) {
          return Tooltip(
            message: hasBadge ? '$label ($count)' : label,
            child: body,
          );
        }
        return body;
      },
    );
  }
}

/// Number of items that cannot run or report a runtime error.
int countItemsWithErrors(
  List<PinItem> items,
  Map<int, BarSnapshot> bars,
  String baseDir,
) {
  int count = 0;
  for (int i = 0; i < items.length; i++) {
    final SignalStatus status = SignalStatus.of(
      items[i],
      pathExists: (String p) {
        try {
          return File(resolveScriptPath(p, baseDir)).existsSync();
        } on Object {
          return false;
        }
      },
    );
    final String? error = bars[i]?.error;
    if (!status.isRunnable || (error != null && error.isNotEmpty)) {
      count++;
    }
  }
  return count;
}
