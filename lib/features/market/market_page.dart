// The plugin market: compact developer cards, 1-click pin/configure/update,
// read-only Lua source preview, and non-destructive refresh.
//
// Catalog fetching and installing live in `core/market/`; this file only
// presents them.

import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show Clipboard, ClipboardData, LogicalKeyboardKey;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:taskpin_design/taskpin_design.dart';

import '../../app/l10n.dart';
import '../../app/shell/app_page.dart';
import '../../app/shell/routes.dart';
import '../../core/config/config_providers.dart';
import '../../core/config/config_schema.dart';
import '../../core/market/market_installer.dart';
import '../../core/market/market_models.dart';
import '../../core/scripts/script_files.dart';
import 'market_providers.dart';
import 'sources_dialog.dart';

/// Width of the search field on wide viewports.
const double kMarketSearchWidth = 280;

/// Fixed height of every market card so rows stay aligned whether or not a
/// script provides a description.
const double kMarketCardHeight = 156;

/// Grid breakpoints, in content width.
const double kMarketThreeColumns = 920;
const double kMarketTwoColumns = 600;

/// Which entries the grid shows.
enum _Filter { all, installed, notInstalled }

/// The plugin market page.
class MarketPage extends ConsumerStatefulWidget {
  const MarketPage({super.key});

  @override
  ConsumerState<MarketPage> createState() => _MarketPageState();
}

class _MarketPageState extends ConsumerState<MarketPage> {
  final TextEditingController _searchController = TextEditingController();
  final FocusNode _searchFocus = FocusNode();
  String _query = '';
  _Filter _filter = _Filter.all;

  @override
  void dispose() {
    _searchController.dispose();
    _searchFocus.dispose();
    super.dispose();
  }

  void _refresh() => ref.invalidate(marketCatalogProvider);

  void _clearSearch() {
    _searchController.clear();
    setState(() => _query = '');
  }

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = context.l10n;
    final TaskPinTheme theme = TaskPinTheme.of(context);
    final AsyncValue<MarketCatalog> async = ref.watch(marketCatalogProvider);
    // Non-destructive refresh: keep existing catalog cards visible while a
    // reload is in flight.
    final MarketCatalog? catalog = async.valueOrNull;
    final bool refreshing = async.isLoading;
    final bool viaProxy = catalog?.inChina ?? false;
    final TaskPinConfig config = ref.watch(configProvider);
    final String baseDir = _baseDir();
    final String scriptsDir = _scriptsDir();

    final List<MarketScript> all = <MarketScript>[
      for (final MarketSourceCatalog s
          in catalog?.sources ?? const <MarketSourceCatalog>[])
        ...s.scripts,
    ];
    final ScriptInstallState Function(MarketScript) stateOf =
        (MarketScript s) => scriptInstallState(
              config: config,
              baseDir: baseDir,
              scriptsDir: scriptsDir,
              file: s.file,
            );
    final bool Function(MarketScript) isInstalled =
        (MarketScript s) => stateOf(s).installed;
    final int installedCount = all.where(isInstalled).length;
    final int total = all.length;

    return CallbackShortcuts(
      bindings: <ShortcutActivator, VoidCallback>{
        const SingleActivator(LogicalKeyboardKey.keyK, control: true): () =>
            _searchFocus.requestFocus(),
        const SingleActivator(LogicalKeyboardKey.keyR, control: true): _refresh,
        const SingleActivator(LogicalKeyboardKey.f5): _refresh,
      },
      child: AppPage(
        title: l10n.marketTitle,
        subtitle: catalog == null
            ? null
            : Wrap(
                spacing: TpSpacing.s12,
                runSpacing: TpSpacing.s4,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: <Widget>[
                  Text(
                    l10n.marketSubtitle(
                      total,
                      installedCount,
                      catalog.sources
                          .map((MarketSourceCatalog s) => s.repo)
                          .join(l10n.marketSourceSeparator),
                    ),
                    style: TpTypography.caption
                        .toTextStyle(tabular: true)
                        .copyWith(color: theme.text.secondary),
                  ),
                  if (viaProxy)
                    Text(
                      l10n.marketViaProxy,
                      style: TpTypography.caption
                          .toTextStyle()
                          .copyWith(color: theme.accent.text),
                    ),
                ],
              ),
        actions: <Widget>[
          TpButton(
            label: l10n.marketManageSources,
            icon: TpIcons.externalLink,
            compact: true,
            onPressed: () => showMarketSourcesDialog(context),
          ),
          if (refreshing && catalog != null)
            SizedBox(
              width: TpControlSize.iconButtonCompact,
              height: TpControlSize.iconButtonCompact,
              child: Center(
                child: SizedBox(
                  width: 14,
                  height: 14,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: theme.accent.fill,
                  ),
                ),
              ),
            )
          else
            TpButton(
              label: l10n.marketRefresh,
              icon: TpIcons.refresh,
              variant: TpButtonVariant.icon,
              compact: true,
              enabled: !refreshing,
              onPressed: _refresh,
            ),
        ],
        children: <Widget>[
          _FilterRow(
            filter: _filter,
            total: total,
            installed: installedCount,
            query: _query,
            searchController: _searchController,
            searchFocus: _searchFocus,
            onFilter: (_Filter f) => setState(() => _filter = f),
            onQuery: (String v) => setState(() => _query = v),
            onClear: _clearSearch,
          ),
          const SizedBox(height: TpSpacing.s12),
          ..._body(context, l10n, async, catalog, all, stateOf, config),
        ],
      ),
    );
  }

  List<Widget> _body(
    BuildContext context,
    AppLocalizations l10n,
    AsyncValue<MarketCatalog> async,
    MarketCatalog? catalog,
    List<MarketScript> all,
    ScriptInstallState Function(MarketScript) stateOf,
    TaskPinConfig config,
  ) {
    if (catalog == null) {
      final Object? error = async.error;
      if (error != null) {
        return <Widget>[_errorBar(l10n, '$error')];
      }
      final TaskPinTheme theme = TaskPinTheme.of(context);
      return <Widget>[
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 64),
          child: Center(
            child: SizedBox(
              width: 28,
              height: 28,
              child: CircularProgressIndicator(
                strokeWidth: 2.5,
                color: theme.accent.fill,
              ),
            ),
          ),
        ),
      ];
    }

    final List<Widget> out = <Widget>[];
    for (final MarketSourceCatalog s in catalog.sources) {
      if (s.failed) {
        out.add(Padding(
          padding: const EdgeInsets.only(bottom: TpSpacing.s8),
          child: _errorBar(l10n, _errorText(l10n, s)),
        ));
      }
    }

    final Set<String> installing = ref.watch(marketInstallProvider);
    final List<MarketScript> visible = <MarketScript>[
      for (final MarketScript script in all)
        if (script.matches(_query))
          if (_filter == _Filter.all ||
              (_filter == _Filter.installed && stateOf(script).installed) ||
              (_filter == _Filter.notInstalled && !stateOf(script).installed))
            script,
    ];

    if (visible.isEmpty && !catalog.allFailed) {
      out.add(Padding(
        padding: const EdgeInsets.symmetric(vertical: 48),
        child: Center(
          child: Text(
            _query.trim().isEmpty ? l10n.marketEmpty : l10n.marketNoMatch,
            style: TpTypography.body
                .toTextStyle()
                .copyWith(color: TaskPinTheme.of(context).text.secondary),
          ),
        ),
      ));
      return out;
    }

    out.add(
      LayoutBuilder(
        builder: (BuildContext context, BoxConstraints constraints) {
          final int columns = constraints.maxWidth < kMarketTwoColumns
              ? 1
              : (constraints.maxWidth < kMarketThreeColumns ? 2 : 3);
          return _MarketGrid(
            columns: columns,
            children: <Widget>[
              for (final MarketScript script in visible)
                _MarketCard(
                  key: ValueKey<String>(marketScriptKey(script)),
                  script: script,
                  installing: installing.contains(marketScriptKey(script)),
                  state: stateOf(script),
                  config: config,
                ),
            ],
          );
        },
      ),
    );
    return out;
  }

  Widget _errorBar(AppLocalizations l10n, String message) => TpInfoBar(
        kind: TpStateKind.critical,
        title: l10n.marketLoadFailed,
        message: message,
        actions: <Widget>[
          TpButton(label: l10n.marketRetry, compact: true, onPressed: _refresh),
        ],
      );

  String _errorText(AppLocalizations l10n, MarketSourceCatalog s) {
    final String reason = switch (s.error) {
      'network' => l10n.marketErrorNetwork,
      'api' => l10n.marketErrorApi,
      final String other => other,
    };
    return '${s.repo}: $reason';
  }

  String _baseDir() {
    try {
      return ref.read(configRepositoryProvider).paths.baseDir;
    } on Object {
      return '';
    }
  }

  String _scriptsDir() {
    try {
      return ref.read(configRepositoryProvider).paths.scriptsDir;
    } on Object {
      return '';
    }
  }
}

/// Compact single-row filter + search bar.
class _FilterRow extends StatelessWidget {
  const _FilterRow({
    required this.filter,
    required this.total,
    required this.installed,
    required this.query,
    required this.searchController,
    required this.searchFocus,
    required this.onFilter,
    required this.onQuery,
    required this.onClear,
  });

  final _Filter filter;
  final int total;
  final int installed;
  final String query;
  final TextEditingController searchController;
  final FocusNode searchFocus;
  final ValueChanged<_Filter> onFilter;
  final ValueChanged<String> onQuery;
  final VoidCallback onClear;

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = context.l10n;
    final TaskPinTheme theme = TaskPinTheme.of(context);

    final Widget segments = TpSegmentedControl<_Filter>(
      value: filter,
      onChanged: onFilter,
      segments: <TpSelectItem<_Filter>>[
        TpSelectItem<_Filter>(
          value: _Filter.all,
          label: l10n.marketFilterAll(total),
        ),
        TpSelectItem<_Filter>(
          value: _Filter.installed,
          label: l10n.marketFilterInstalled(installed),
        ),
        TpSelectItem<_Filter>(
          value: _Filter.notInstalled,
          label: l10n.marketFilterNotInstalled(total - installed),
        ),
      ],
    );

    final Widget search = TpTextField(
      controller: searchController,
      focusNode: searchFocus,
      hint: l10n.marketSearchHint,
      leading: Icon(TpIcons.search, size: 15),
      trailing: query.isNotEmpty
          ? TpButton(
              label: l10n.marketClose,
              icon: TpIcons.close,
              variant: TpButtonVariant.icon,
              compact: true,
              onPressed: onClear,
            )
          : Text(
              l10n.projectsSearchShortcut,
              style: TpTypography.mono
                  .toTextStyle()
                  .copyWith(fontSize: 11, color: theme.text.tertiary),
            ),
      onChanged: onQuery,
    );

    return LayoutBuilder(
      builder: (BuildContext context, BoxConstraints constraints) {
        if (constraints.maxWidth < 680) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Align(alignment: Alignment.centerLeft, child: segments),
              const SizedBox(height: TpSpacing.s8),
              search,
            ],
          );
        }
        return Row(
          children: <Widget>[
            segments,
            const Spacer(),
            SizedBox(width: kMarketSearchWidth, child: search),
          ],
        );
      },
    );
  }
}

/// Fixed-column card grid, 12 px apart.
class _MarketGrid extends StatelessWidget {
  const _MarketGrid({required this.columns, required this.children});

  final int columns;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final List<Widget> rows = <Widget>[];
    for (int i = 0; i < children.length; i += columns) {
      final List<Widget> row = <Widget>[];
      for (int c = 0; c < columns; c++) {
        final int k = i + c;
        if (c > 0) row.add(const SizedBox(width: TpSpacing.s12));
        row.add(Expanded(
          child: k < children.length ? children[k] : const SizedBox.shrink(),
        ));
      }
      if (i > 0) rows.add(const SizedBox(height: TpSpacing.s12));
      rows.add(IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: row,
        ),
      ));
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: rows,
    );
  }
}

/// Sleek hairline developer card for one market script.
class _MarketCard extends ConsumerWidget {
  const _MarketCard({
    super.key,
    required this.script,
    required this.installing,
    required this.state,
    required this.config,
  });

  final MarketScript script;
  final bool installing;
  final ScriptInstallState state;
  final TaskPinConfig config;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AppLocalizations l10n = context.l10n;
    final TaskPinTheme theme = TaskPinTheme.of(context);
    final bool installed = state.installed;
    final int itemIndex = state.itemIndex;
    final bool hasItem = itemIndex >= 0 && itemIndex < config.items.length;
    final bool isPinned = hasItem && config.items[itemIndex].pinned;
    final FolderOpener? openFolder = ref.watch(scriptFolderOpenerProvider);
    final String name = script.name.isEmpty ? script.file : script.name;
    final bool hasDesc = script.description.isNotEmpty;
    final String description =
        hasDesc ? script.description : l10n.marketNoDescription;

    final String metaBadge = <String>[
      if (script.author.isNotEmpty) script.author,
      if (script.version.isNotEmpty)
        script.version.startsWith('v') ? script.version : 'v${script.version}',
    ].join(' ');

    final VoidCallback? configureAction = hasItem
        ? () => context.go(AppRoutes.signal(itemIndex))
        : (openFolder == null ? null : () => _openFolder(ref, openFolder));

    return SizedBox(
      height: kMarketCardHeight,
      child: TpSurface(
        level: TpSurfaceLevel.card,
        radius: TpRadius.card,
        padding: const EdgeInsets.all(TpSpacing.s12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            // Header: Name + author/version badge + Installed check.
            Row(
              children: <Widget>[
                Expanded(
                  child: Text(
                    name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TpTypography.bodyStrong
                        .toTextStyle()
                        .copyWith(color: theme.text.primary),
                  ),
                ),
                if (metaBadge.isNotEmpty) ...<Widget>[
                  const SizedBox(width: TpSpacing.s6),
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 110),
                    child: Text(
                      metaBadge,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TpTypography.mono.toTextStyle().copyWith(
                            fontSize: 11,
                            color: theme.text.tertiary,
                          ),
                    ),
                  ),
                ],
                if (installed) ...<Widget>[
                  const SizedBox(width: TpSpacing.s6),
                  Icon(TpIcons.check, size: 13, color: theme.status.success),
                  const SizedBox(width: TpSpacing.s2),
                  Text(
                    l10n.marketInstalled,
                    style: TpTypography.caption.toTextStyle().copyWith(
                          color: theme.status.success,
                        ),
                  ),
                ],
              ],
            ),
            const SizedBox(height: TpSpacing.s6),
            // Body: 2-line description + mono filename & source repo.
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Expanded(
                    child: Text(
                      description,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TpTypography.caption.toTextStyle().copyWith(
                            color: hasDesc
                                ? theme.text.secondary
                                : theme.text.tertiary,
                          ),
                    ),
                  ),
                  const SizedBox(height: TpSpacing.s4),
                  Row(
                    children: <Widget>[
                      Flexible(
                        child: Text(
                          script.file,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TpTypography.mono.toTextStyle().copyWith(
                                fontSize: 12,
                                color: theme.text.secondary,
                              ),
                        ),
                      ),
                      if (script.sourceRepo.isNotEmpty) ...<Widget>[
                        Text(
                          ' · ',
                          style: TpTypography.caption
                              .toTextStyle()
                              .copyWith(color: theme.text.tertiary),
                        ),
                        Flexible(
                          child: Text(
                            script.sourceRepo,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TpTypography.caption
                                .toTextStyle()
                                .copyWith(color: theme.text.tertiary),
                          ),
                        ),
                      ],
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: TpSpacing.s8),
            // Action footer.
            SizedBox(
              height: TpControlSize.controlCompact,
              child: installing
                  ? Align(
                      alignment: Alignment.centerRight,
                      child: SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: theme.accent.fill,
                        ),
                      ),
                    )
                  : installed
                      ? Row(
                          children: <Widget>[
                            if (hasItem)
                              TpTooltip(
                                message: l10n.projectPinToTaskbar,
                                child: TpSwitch(
                                  value: isPinned,
                                  onChanged: (_) =>
                                      _togglePin(context, ref, itemIndex),
                                ),
                              ),
                            const Spacer(),
                            TpButton(
                              label: l10n.marketViewCode,
                              icon: TpIcons.code,
                              variant: TpButtonVariant.icon,
                              compact: true,
                              onPressed: () => _showCodePreview(
                                context,
                                ref,
                                installed: true,
                              ),
                            ),
                            TpButton(
                              label: l10n.marketUpdate,
                              icon: TpIcons.refresh,
                              variant: TpButtonVariant.icon,
                              compact: true,
                              onPressed: () =>
                                  _install(context, ref, isUpdate: true),
                            ),
                            if (configureAction != null) ...<Widget>[
                              const SizedBox(width: TpSpacing.s4),
                              TpButton(
                                label: l10n.marketConfigure,
                                compact: true,
                                onPressed: configureAction,
                              ),
                            ],
                          ],
                        )
                      : Row(
                          children: <Widget>[
                            TpButton(
                              label: l10n.marketViewCode,
                              icon: TpIcons.code,
                              variant: TpButtonVariant.icon,
                              compact: true,
                              onPressed: () => _showCodePreview(
                                context,
                                ref,
                                installed: false,
                              ),
                            ),
                            const Spacer(),
                            TpButton(
                              label: l10n.marketInstall,
                              variant: TpButtonVariant.primary,
                              compact: true,
                              onPressed: () =>
                                  _install(context, ref, isUpdate: false),
                            ),
                          ],
                        ),
            ),
          ],
        ),
      ),
    );
  }

  void _openFolder(WidgetRef ref, FolderOpener opener) {
    final String dir = ref.read(configRepositoryProvider).paths.scriptsDir;
    opener(dir).catchError((Object _) {});
  }

  void _togglePin(BuildContext context, WidgetRef ref, int index) {
    final TaskPinConfig live = ref.read(configProvider);
    if (index < 0 || index >= live.items.length) return;
    final bool currentlyPinned = live.items[index].pinned;
    if (!currentlyPinned) {
      final int pinnedCount =
          live.items.where((PinItem i) => i.pinned).length;
      if (pinnedCount >= ConfigLimits.maxBars) {
        TpToastHost.show(
          context,
          TpToast(
            message: context.l10n.taskbarCapReached(ConfigLimits.maxBars),
            kind: TpStateKind.caution,
          ),
        );
        return;
      }
    }
    ref.read(configProvider.notifier).togglePinned(index);
  }

  Future<void> _showCodePreview(
    BuildContext context,
    WidgetRef ref, {
    required bool installed,
  }) async {
    final bool? shouldInstall = await showDialog<bool>(
      context: context,
      barrierColor: TaskPinTheme.of(context).smoke,
      builder: (BuildContext ctx) => _ScriptCodeDialog(
        script: script,
        installed: installed,
      ),
    );
    if (shouldInstall == true && context.mounted) {
      await _install(context, ref, isUpdate: installed);
    }
  }

  Future<void> _install(
    BuildContext context,
    WidgetRef ref, {
    required bool isUpdate,
  }) async {
    final AppLocalizations l10n = context.l10n;
    final String displayName = script.name.isEmpty ? script.file : script.name;
    final InstallResult result =
        await ref.read(marketInstallProvider.notifier).install(script);
    if (!context.mounted) return;
    final TpToast toast = switch (result.outcome) {
      InstallOutcome.installed => TpToast(
          message: l10n.marketInstalledToast(displayName),
          kind: TpStateKind.success,
          actionLabel: result.itemIndex >= 0 ? l10n.marketPinNow : null,
          onAction: result.itemIndex >= 0
              ? () {
                  if (!context.mounted) return;
                  final TaskPinConfig live = ref.read(configProvider);
                  if (result.itemIndex < 0 ||
                      result.itemIndex >= live.items.length) {
                    return;
                  }
                  if (!live.items[result.itemIndex].pinned) {
                    _togglePin(context, ref, result.itemIndex);
                  }
                }
              : null,
        ),
      InstallOutcome.updated => TpToast(
          message: isUpdate
              ? l10n.marketUpdated
              : l10n.marketInstalledToast(displayName),
          kind: TpStateKind.success,
        ),
      InstallOutcome.itemLimitReached => TpToast(
          message: l10n.marketItemLimit,
          kind: TpStateKind.caution,
        ),
      InstallOutcome.downloadFailed => TpToast(
          message: l10n.marketDownloadFailed,
          kind: TpStateKind.critical,
        ),
      InstallOutcome.saveFailed => TpToast(
          message: l10n.marketSaveFailed,
          kind: TpStateKind.critical,
        ),
    };
    TpToastHost.show(context, toast);
  }
}

/// Read-only monospace Lua script viewer modal.
class _ScriptCodeDialog extends ConsumerWidget {
  const _ScriptCodeDialog({
    required this.script,
    required this.installed,
  });

  final MarketScript script;
  final bool installed;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AppLocalizations l10n = context.l10n;
    final TaskPinTheme theme = TaskPinTheme.of(context);
    final AsyncValue<String> sourceAsync =
        ref.watch(marketScriptSourceProvider(script));

    return Dialog(
      backgroundColor: Colors.transparent,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      insetPadding: const EdgeInsets.all(TpSpacing.s24),
      shape: const RoundedRectangleBorder(borderRadius: TpRadius.overlay),
      clipBehavior: Clip.antiAlias,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 680, maxHeight: 520),
        child: Container(
          decoration: BoxDecoration(
            color: theme.bg.flyout,
            borderRadius: TpRadius.overlay,
            border: Border.all(color: theme.stroke.card),
            boxShadow: theme.shadowDialog,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  TpSpacing.s20,
                  TpSpacing.s12,
                  TpSpacing.s12,
                  TpSpacing.s12,
                ),
                child: Row(
                  children: <Widget>[
                    TpText(
                      l10n.marketCodePreviewTitle,
                      style: TpTypography.subtitle,
                    ),
                    const SizedBox(width: TpSpacing.s12),
                    Expanded(
                      child: Text(
                        script.file,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TpTypography.mono
                            .toTextStyle()
                            .copyWith(color: theme.text.secondary),
                      ),
                    ),
                    TpButton(
                      label: l10n.marketClose,
                      icon: TpIcons.close,
                      variant: TpButtonVariant.icon,
                      compact: true,
                      onPressed: () => Navigator.of(context).pop(false),
                    ),
                  ],
                ),
              ),
              const TpDivider(),
              Flexible(
                child: Padding(
                  padding: const EdgeInsets.all(TpSpacing.s16),
                  child: sourceAsync.when(
                    loading: () => Center(
                      child: SizedBox(
                        width: 24,
                        height: 24,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: theme.accent.fill,
                        ),
                      ),
                    ),
                    error: (Object err, StackTrace _) => TpInfoBar(
                      kind: TpStateKind.critical,
                      title: l10n.marketDownloadScriptFailed,
                      message: '$err',
                      actions: <Widget>[
                        TpButton(
                          label: l10n.marketRetry,
                          compact: true,
                          onPressed: () =>
                              ref.invalidate(marketScriptSourceProvider(script)),
                        ),
                      ],
                    ),
                    data: (String code) => TpSurface(
                      level: TpSurfaceLevel.inset,
                      radius: TpRadius.control,
                      padding: const EdgeInsets.all(TpSpacing.s12),
                      child: SingleChildScrollView(
                        child: SelectableText(
                          code,
                          style: TpTypography.mono
                              .toTextStyle()
                              .copyWith(color: theme.text.primary),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              Container(
                color: theme.bg.cardSecondary,
                padding: const EdgeInsets.symmetric(
                  horizontal: TpSpacing.s16,
                  vertical: TpSpacing.s12,
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: <Widget>[
                    if (sourceAsync.hasValue) ...<Widget>[
                      TpButton(
                        label: l10n.projectCopy,
                        icon: TpIcons.copy,
                        compact: true,
                        onPressed: () {
                          Clipboard.setData(
                            ClipboardData(text: sourceAsync.value!),
                          );
                        },
                      ),
                      const SizedBox(width: TpSpacing.s8),
                    ],
                    if (!installed) ...<Widget>[
                      TpButton(
                        label: l10n.marketInstall,
                        variant: TpButtonVariant.primary,
                        compact: true,
                        onPressed: () => Navigator.of(context).pop(true),
                      ),
                      const SizedBox(width: TpSpacing.s8),
                    ],
                    TpButton(
                      label: l10n.marketClose,
                      compact: true,
                      onPressed: () => Navigator.of(context).pop(false),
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
}
