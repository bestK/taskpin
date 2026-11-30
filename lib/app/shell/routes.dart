// The manager window's routing table.
//
// One `ShellRoute` wraps every page in `AppShell`. Primary destinations:
//   - `/signals` and `/signals/:id` (Master-Detail Signals Workbench)
//   - `/market` (Plugin Market)
//   - `/settings` (Settings)
//   - `/diagnostics` (redirects to `/signals` and opens the Live Diagnostics
//     Drawer — no dead PlaceholderPage)
//   - `/gallery` (debug-only design system showcase)

import 'package:flutter/foundation.dart' show kDebugMode;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:taskpin_design/taskpin_design.dart';

import '../../core/app/app_providers.dart';
import '../../features/market/market_page.dart';
import '../../features/settings/settings_page.dart';
import '../../features/signals/signals_list_page.dart';
import '../l10n.dart';
import 'app_shell.dart';

/// Route paths, in one place.
class AppRoutes {
  const AppRoutes._();

  static const String root = '/';
  static const String signals = '/signals';
  static const String market = '/market';
  static const String settings = '/settings';
  static const String diagnostics = '/diagnostics';
  static const String gallery = '/gallery';

  /// `/signals/3`.
  static String signal(int index) => '$signals/$index';

  /// Alias for [signal] (`/signals/3`).
  static String signalDetail(int index) => '$signals/$index';

  /// The first path segment of [location], for highlighting the rail.
  /// `/signals/3` and `/diagnostics` select the project destination.
  static String sectionOf(String location) {
    final String trimmed =
        location.startsWith('/') ? location.substring(1) : location;
    final int slash = trimmed.indexOf('/');
    final String head = slash < 0 ? trimmed : trimmed.substring(0, slash);
    final String section = '/$head';
    if (section == diagnostics) return signals;
    return section;
  }
}

/// The router. Built once by `TaskPinApp`.
GoRouter buildRouter() {
  return GoRouter(
    // The updater raises its confirm dialog through this key. `MaterialApp.router`
    // delegates its navigator to the router, so the key must be set here (not on
    // MaterialApp, which ignores `navigatorKey` when `routerConfig` is used).
    navigatorKey: appNavigatorKey,
    initialLocation: AppRoutes.signals,
    // `/` is not a page; send it to the default destination so a cold start
    // never shows an error screen.
    redirect: (BuildContext context, GoRouterState state) =>
        state.uri.path == AppRoutes.root ? AppRoutes.signals : null,
    routes: <RouteBase>[
      ShellRoute(
        builder: (BuildContext context, GoRouterState state, Widget child) =>
            AppShell(location: state.uri.path, child: child),
        routes: <RouteBase>[
          GoRoute(
            path: AppRoutes.signals,
            builder: (BuildContext context, GoRouterState state) =>
                const SignalsListPage(),
            routes: <RouteBase>[
              GoRoute(
                // Relative to the parent: `/signals/:id`.
                path: ':id',
                builder: (BuildContext context, GoRouterState state) {
                  final int? index =
                      int.tryParse(state.pathParameters['id'] ?? '');
                  return SignalsListPage(selectedIndex: index);
                },
              ),
            ],
          ),
          GoRoute(
            path: AppRoutes.market,
            builder: (BuildContext context, GoRouterState state) =>
                const MarketPage(),
          ),
          GoRoute(
            path: AppRoutes.settings,
            builder: (BuildContext context, GoRouterState state) =>
                const SettingsPage(),
          ),
          GoRoute(
            path: AppRoutes.diagnostics,
            builder: (BuildContext context, GoRouterState state) =>
                const _DiagnosticsRouteBridge(),
          ),
          // Debug-only: the design system gallery.
          if (kDebugMode)
            GoRoute(
              path: AppRoutes.gallery,
              builder: (BuildContext context, GoRouterState state) =>
                  const _GalleryPage(),
            ),
        ],
      ),
    ],
    errorBuilder: (BuildContext context, GoRouterState state) => Scaffold(
      body: TpErrorState(
        title: context.l10n.pageNotFound,
        message: state.uri.path,
        detail: state.error?.toString(),
        onRetry: () => context.go(AppRoutes.signals),
        retryLabel: context.l10n.pageGoProjects,
      ),
    ),
  );
}

/// Opens the Live Diagnostics Drawer and lands on the Signals Workbench
/// whenever `/diagnostics` is navigated to directly.
class _DiagnosticsRouteBridge extends ConsumerStatefulWidget {
  const _DiagnosticsRouteBridge();

  @override
  ConsumerState<_DiagnosticsRouteBridge> createState() =>
      _DiagnosticsRouteBridgeState();
}

class _DiagnosticsRouteBridgeState
    extends ConsumerState<_DiagnosticsRouteBridge> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      ref.read(diagnosticsDrawerOpenProvider.notifier).state = true;
      context.go(AppRoutes.signals);
    });
  }

  @override
  Widget build(BuildContext context) => const SignalsListPage();
}

/// Wraps the gallery in the theme's window background.
class _GalleryPage extends StatelessWidget {
  const _GalleryPage();

  @override
  Widget build(BuildContext context) {
    final TaskPinTheme theme = TaskPinTheme.of(context);
    return ColoredBox(color: theme.bg.window, child: const TaskPinGallery());
  }
}
