// Signals Workbench: Anchored 1:1 Hero Taskbar Stage + Master-Detail Roster &
// Sticky Inspector.
//
// Responsive:
//   * >= 760 px (covers 800x560 min and 1200x760 default): Hero Taskbar Stage
//     anchored above a resizable horizontal split (Roster left, embedded
//     SignalsEditorPage right).
//   * < 760 px: When `selectedIndex != null`, renders SignalsEditorPage full
//     width with a back button; otherwise renders Hero Taskbar Stage + Roster.

import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show LogicalKeyboardKey;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:taskpin_design/taskpin_design.dart';

import '../../app/l10n.dart';
import '../../app/shell/routes.dart';
import '../../core/app/app_providers.dart';
import '../../core/bar/bar_controller.dart';
import '../../core/bar/bar_source.dart' show resolveScriptPath;
import '../../core/config/config_providers.dart';
import '../../core/config/config_schema.dart';
import '../../core/script/script_editor.dart';
import '../../core/script/script_file_picker.dart';
import 'data/lua_header.dart' show LuaHeader, parseLuaHeaderBytes;
import 'data/param_merge.dart' show initialParamsFor;
import 'signals_editor_page.dart'
    show
        SignalsEditorPage,
        effectiveStripBackground,
        isEditableTextFocused,
        toggleItemPinnedWithCap;
import 'widgets/item_labels.dart';
import 'widgets/item_status.dart';
import 'widgets/script_open_card.dart';
import 'widgets/taskbar_preview.dart';

/// Height of one dense roster row.
const double kProjectRowHeight = 52;

/// Breakpoint (in content-pane width, after the 52 px compact rail) switching
/// between stacked narrow mode and Master-Detail split. Keeps 800x560 min
/// window (~748 px pane) in Master-Detail while 560x800 (~508 px) stacks.
const double kWorkbenchSplitBreakpoint = 700;

enum _RosterFilter { all, pinned, issues }

/// The Signals Workbench page.
class SignalsListPage extends ConsumerStatefulWidget {
  const SignalsListPage({super.key, this.selectedIndex});

  /// Optional item index from `/signals/:id`.
  final int? selectedIndex;

  @override
  ConsumerState<SignalsListPage> createState() => _SignalsListPageState();
}

class _SignalsListPageState extends ConsumerState<SignalsListPage> {
  final TextEditingController _searchController = TextEditingController();
  final FocusNode _searchFocus = FocusNode();

  String _query = '';
  _RosterFilter _filter = _RosterFilter.all;
  int? _selectedIndex;

  @override
  void initState() {
    super.initState();
    _selectedIndex = widget.selectedIndex;
  }

  @override
  void didUpdateWidget(SignalsListPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.selectedIndex != oldWidget.selectedIndex &&
        widget.selectedIndex != null) {
      _selectedIndex = widget.selectedIndex;
    }
  }

  @override
  void dispose() {
    _searchController.dispose();
    _searchFocus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = context.l10n;
    final TaskPinTheme theme = TaskPinTheme.of(context);
    final TaskPinConfig config = ref.watch(configProvider);
    final BarState barState = ref.watch(barControllerProvider);
    final Map<int, BarSnapshot> bars = barState.bars;
    final String baseDir = _baseDir();
    final List<PinItem> items = config.items;

    // Classify every item once.
    final List<SignalStatus> configStatuses = <SignalStatus>[
      for (final PinItem it in items) _statusOf(it, baseDir),
    ];
    final List<SignalRuntimeState> runtimeStates = <SignalRuntimeState>[
      for (int i = 0; i < items.length; i++)
        resolveSignalRuntimeState(
          item: items[i],
          configStatus: configStatuses[i],
          isRefreshing: barState.isRefreshing(i),
          updatedAt: bars[i]?.updatedAt,
          runtimeError: bars[i]?.error,
        ),
    ];

    // Separate missing/unset Lua scripts from runtime errors for honest actions.
    final List<int> missingScriptIndices = <int>[];
    final List<int> runtimeErrorIndices = <int>[];
    final List<int> allIssueIndices = <int>[];
    final List<int> pinnedIndices = <int>[];

    for (int i = 0; i < items.length; i++) {
      if (items[i].pinned) pinnedIndices.add(i);
      if (configStatuses[i].needsScriptFile) {
        missingScriptIndices.add(i);
      } else if (configStatuses[i].isRunnable &&
          runtimeStates[i] == SignalRuntimeState.error) {
        runtimeErrorIndices.add(i);
      }
      if (runtimeStates[i] == SignalRuntimeState.error ||
          runtimeStates[i] == SignalRuntimeState.stale) {
        allIssueIndices.add(i);
      }
    }

    // Reset issues filter if all issues have been resolved.
    final _RosterFilter effectiveFilter =
        _filter == _RosterFilter.issues && allIssueIndices.isEmpty
            ? _RosterFilter.all
            : _filter;

    // Search + filter + urgency ordering (issues -> active -> unpinned).
    final String query = _query.trim().toLowerCase();
    final List<int> issuesBucket = <int>[];
    final List<int> activeBucket = <int>[];
    final List<int> unpinnedBucket = <int>[];

    for (int i = 0; i < items.length; i++) {
      if (query.isNotEmpty) {
        final String name = itemDisplayName(items[i], i, l10n).toLowerCase();
        final String src = itemSourceLabel(items[i]).toLowerCase();
        if (!name.contains(query) && !src.contains(query)) continue;
      }
      if (effectiveFilter == _RosterFilter.pinned && !items[i].pinned) continue;
      if (effectiveFilter == _RosterFilter.issues &&
          !allIssueIndices.contains(i)) {
        continue;
      }
      switch (runtimeStates[i]) {
        case SignalRuntimeState.error:
        case SignalRuntimeState.stale:
          issuesBucket.add(i);
        case SignalRuntimeState.running:
        case SignalRuntimeState.loading:
          activeBucket.add(i);
        case SignalRuntimeState.unpinned:
          unpinnedBucket.add(i);
      }
    }
    final List<int> order = <int>[
      ...issuesBucket,
      ...activeBucket,
      ...unpinnedBucket,
    ];

    // Resolve active selection safely.
    int? activeIndex = _selectedIndex;
    if (activeIndex != null && (activeIndex < 0 || activeIndex >= items.length)) {
      activeIndex = items.isEmpty ? null : 0;
    }
    if (activeIndex == null && items.isNotEmpty) {
      activeIndex = order.isNotEmpty ? order.first : 0;
    }

    return LayoutBuilder(
      builder: (BuildContext context, BoxConstraints constraints) {
        final bool wide = constraints.maxWidth >= kWorkbenchSplitBreakpoint;

        // Narrow detail mode: `/signals/:id` renders full-width inspector.
        if (!wide && widget.selectedIndex != null) {
          final int idx = widget.selectedIndex!;
          if (idx < 0 || idx >= items.length) {
            WidgetsBinding.instance.addPostFrameCallback((_) {
              if (mounted) context.go(AppRoutes.signals);
            });
            return const SizedBox.shrink();
          }
          return SignalsEditorPage(
            key: ValueKey<int>(idx),
            index: idx,
            embedded: false,
          );
        }

        // Build Hero Taskbar Stage segments.
        final List<TaskbarPreviewSegment> segments = <TaskbarPreviewSegment>[
          for (final int i in pinnedIndices)
            TaskbarPreviewSegment(
              key: i,
              index: i,
              label: itemDisplayName(items[i], i, l10n),
              content: bars[i]?.content ?? const TpBarContent(),
              state: _barStateOf(runtimeStates[i]),
              backgroundOverride: effectiveStripBackground(items[i], config),
              width: items[i].barWidth > 0 ? items[i].barWidth.toDouble() : null,
              selected: wide && activeIndex == i,
              onTap: () => _openOrSelect(i, wide: wide),
            ),
        ];

        final Widget heroStage = HeroTaskbarStage(
          segments: segments,
          emptyHint: l10n.projectsStripEmpty,
          onReorder: (int fromPos, int toPos) {
            if (fromPos < 0 ||
                fromPos >= pinnedIndices.length ||
                toPos < 0 ||
                toPos >= pinnedIndices.length) {
              return;
            }
            final int fromIdx = pinnedIndices[fromPos];
            final int toIdx = pinnedIndices[toPos];
            ref.read(configProvider.notifier).moveItem(fromIdx, toIdx);
            if (_selectedIndex == fromIdx) {
              setState(() => _selectedIndex = toIdx);
            }
          },
        );

        final Widget rosterPane = _buildRosterPane(
          context,
          items: items,
          order: order,
          bars: bars,
          configStatuses: configStatuses,
          runtimeStates: runtimeStates,
          missingScriptIndices: missingScriptIndices,
          runtimeErrorIndices: runtimeErrorIndices,
          totalIssues: allIssueIndices.length,
          effectiveFilter: effectiveFilter,
          activeIndex: wide ? activeIndex : null,
          wide: wide,
        );

        final Widget workbenchBody;
        if (items.isEmpty) {
          workbenchBody = Center(
            child: TpEmptyState(
              title: l10n.projectsEmptyTitle,
              action: TpButton(
                label: l10n.projectsEmptyAction,
                icon: TpIcons.add,
                variant: TpButtonVariant.primary,
                onPressed: () => _openNewSignalDialog(context, wide: wide),
              ),
            ),
          );
        } else if (!wide) {
          workbenchBody = rosterPane;
        } else {
          final double maxMaster =
              (constraints.maxWidth - 420).clamp(248.0, 440.0);
          final double initialMaster =
              (constraints.maxWidth >= 1040 ? 316.0 : 264.0)
                  .clamp(240.0, maxMaster);
          workbenchBody = TpSplitPane(
            initialMasterWidth: initialMaster,
            minMasterWidth: 240,
            maxMasterWidth: maxMaster,
            master: rosterPane,
            detail: activeIndex != null
                ? SignalsEditorPage(
                    key: ValueKey<int>(activeIndex),
                    index: activeIndex,
                    embedded: true,
                    onDeleted: () {
                      final int remaining =
                          ref.read(configProvider).items.length;
                      setState(() {
                        if (remaining == 0) {
                          _selectedIndex = null;
                        } else if ((_selectedIndex ?? 0) >= remaining) {
                          _selectedIndex = remaining - 1;
                        }
                      });
                    },
                  )
                : Center(
                    child: TpText(
                      l10n.selectSignalHint,
                      role: TpTextRole.secondary,
                    ),
                  ),
          );
        }

        return CallbackShortcuts(
          bindings: _shortcuts(
            context,
            items: items,
            order: order,
            activeIndex: activeIndex,
            wide: wide,
          ),
          child: ColoredBox(
            color: theme.bg.window,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                heroStage,
                const TpDivider(),
                Expanded(child: workbenchBody),
              ],
            ),
          ),
        );
      },
    );
  }

  Map<ShortcutActivator, VoidCallback> _shortcuts(
    BuildContext context, {
    required List<PinItem> items,
    required List<int> order,
    required int? activeIndex,
    required bool wide,
  }) {
    void moveSelection(int delta) {
      if (isEditableTextFocused() || order.isEmpty) return;
      final int pos = activeIndex == null ? -1 : order.indexOf(activeIndex);
      final int nextPos = pos < 0
          ? 0
          : (pos + delta).clamp(0, order.length - 1);
      setState(() => _selectedIndex = order[nextPos]);
    }

    void reorderSelected(int delta) {
      if (isEditableTextFocused() || activeIndex == null) return;
      final int target = activeIndex + delta;
      if (target < 0 || target >= items.length) return;
      ref.read(configProvider.notifier).moveItem(activeIndex, target);
      setState(() => _selectedIndex = target);
    }

    return <ShortcutActivator, VoidCallback>{
      const SingleActivator(LogicalKeyboardKey.keyK, control: true): () =>
          _searchFocus.requestFocus(),
      const SingleActivator(LogicalKeyboardKey.keyN, control: true): () =>
          _openNewSignalDialog(context, wide: wide),
      const SingleActivator(LogicalKeyboardKey.keyR, control: true): () {
        if (activeIndex != null) {
          unawaited(
            ref.read(barControllerProvider.notifier).refreshItem(activeIndex),
          );
        }
      },
      const SingleActivator(LogicalKeyboardKey.f5): () {
        if (activeIndex != null) {
          unawaited(
            ref.read(barControllerProvider.notifier).refreshItem(activeIndex),
          );
        }
      },
      const SingleActivator(LogicalKeyboardKey.keyP, control: true): () {
        if (activeIndex != null) {
          toggleItemPinnedWithCap(context, ref, activeIndex);
        }
      },
      const SingleActivator(LogicalKeyboardKey.keyO, control: true): () {
        if (activeIndex != null && activeIndex < items.length) {
          final PinItem item = items[activeIndex];
          if (item.type == PinItemType.lua && item.luaPath.trim().isNotEmpty) {
            unawaited(openScriptWithDefaultApp(context, item.luaPath.trim()));
          }
        }
      },
      const SingleActivator(LogicalKeyboardKey.arrowDown): () =>
          moveSelection(1),
      const SingleActivator(LogicalKeyboardKey.arrowUp): () =>
          moveSelection(-1),
      const SingleActivator(LogicalKeyboardKey.arrowUp, alt: true): () =>
          reorderSelected(-1),
      const SingleActivator(LogicalKeyboardKey.arrowDown, alt: true): () =>
          reorderSelected(1),
      const SingleActivator(LogicalKeyboardKey.delete): () {
        if (isEditableTextFocused() ||
            activeIndex == null ||
            activeIndex >= items.length) {
          return;
        }
        unawaited(confirmProjectDelete(context, ref, activeIndex, items[activeIndex]));
      },
      const SingleActivator(LogicalKeyboardKey.escape): () {
        if (_query.isNotEmpty || _searchFocus.hasFocus) {
          _searchController.clear();
          _searchFocus.unfocus();
          setState(() => _query = '');
        }
      },
    };
  }

  Widget _buildRosterPane(
    BuildContext context, {
    required List<PinItem> items,
    required List<int> order,
    required Map<int, BarSnapshot> bars,
    required List<SignalStatus> configStatuses,
    required List<SignalRuntimeState> runtimeStates,
    required List<int> missingScriptIndices,
    required List<int> runtimeErrorIndices,
    required int totalIssues,
    required _RosterFilter effectiveFilter,
    required int? activeIndex,
    required bool wide,
  }) {
    final AppLocalizations l10n = context.l10n;
    final TaskPinTheme theme = TaskPinTheme.of(context);

    return ColoredBox(
      color: theme.bg.window,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          // Compact Roster Toolbar.
          Padding(
            padding: const EdgeInsets.fromLTRB(
              TpSpacing.s12,
              TpSpacing.s12,
              TpSpacing.s12,
              TpSpacing.s8,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                Row(
                  children: <Widget>[
                    Expanded(
                      child: TpTextField(
                        controller: _searchController,
                        focusNode: _searchFocus,
                        hint: l10n.projectsSearchHint,
                        leading: Icon(TpIcons.search, size: 15),
                        trailing: _query.isNotEmpty
                            ? TpFocusRing(
                                radius: TpRadius.control,
                                onTap: () {
                                  _searchController.clear();
                                  setState(() => _query = '');
                                },
                                child: Icon(
                                  TpIcons.close,
                                  size: 14,
                                  color: theme.text.tertiary,
                                ),
                              )
                            : null,
                        onChanged: (String v) => setState(() => _query = v),
                      ),
                    ),
                    const SizedBox(width: TpSpacing.s8),
                    TpButton(
                      label: l10n.projectsEmptyAction,
                      icon: TpIcons.add,
                      variant: TpButtonVariant.primary,
                      compact: true,
                      onPressed: () => _openNewSignalDialog(context, wide: wide),
                    ),
                  ],
                ),
                const SizedBox(height: TpSpacing.s8),
                Row(
                  children: <Widget>[
                    Expanded(
                      child: SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: <Widget>[
                            _FilterChip(
                              label: l10n.filterAll,
                              selected: effectiveFilter == _RosterFilter.all,
                              onTap: () =>
                                  setState(() => _filter = _RosterFilter.all),
                            ),
                            const SizedBox(width: TpSpacing.s4),
                            _FilterChip(
                              label: l10n.filterPinned,
                              selected: effectiveFilter == _RosterFilter.pinned,
                              onTap: () => setState(
                                () => _filter = _RosterFilter.pinned,
                              ),
                            ),
                            if (totalIssues > 0) ...<Widget>[
                              const SizedBox(width: TpSpacing.s4),
                              _FilterChip(
                                label: '${l10n.filterIssues} ($totalIssues)',
                                selected:
                                    effectiveFilter == _RosterFilter.issues,
                                critical: true,
                                onTap: () => setState(
                                  () => _filter = _RosterFilter.issues,
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(width: TpSpacing.s4),
                    TpButton(
                      label: l10n.refreshAll,
                      icon: TpIcons.refresh,
                      variant: TpButtonVariant.icon,
                      compact: true,
                      onPressed: () => unawaited(
                        ref.read(barControllerProvider.notifier).refreshAll(),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),

          // Contextual Attention Strips (missing scripts vs runtime errors).
          if (missingScriptIndices.isNotEmpty)
            _AttentionStrip(
              icon: TpIcons.warning,
              color: theme.status.caution,
              message: l10n.issuesMissingScripts(missingScriptIndices.length),
              actionLabel: l10n.actionRelocate,
              onAction: () => _relocateAll(missingScriptIndices),
            ),
          if (runtimeErrorIndices.isNotEmpty)
            _AttentionStrip(
              icon: TpIcons.danger,
              color: theme.status.critical,
              message: l10n.issuesRuntimeErrors(runtimeErrorIndices.length),
              actionLabel: l10n.inspectErrors,
              onAction: () {
                ref.read(diagnosticsDrawerOpenProvider.notifier).state = true;
              },
            ),

          const TpDivider(),

          // Dense Roster List.
          Expanded(
            child: order.isEmpty
                ? Center(
                    child: TpText(
                      l10n.projectsNoMatch,
                      role: TpTextRole.secondary,
                    ),
                  )
                : ListView.builder(
                    itemCount: order.length,
                    itemExtent: kProjectRowHeight,
                    itemBuilder: (BuildContext context, int pos) {
                      final int idx = order[pos];
                      return _RosterRow(
                        key: ValueKey<int>(idx),
                        index: idx,
                        totalItems: items.length,
                        item: items[idx],
                        snapshot: bars[idx],
                        configStatus: configStatuses[idx],
                        runtimeState: runtimeStates[idx],
                        selected: activeIndex == idx,
                        onSelect: () => _openOrSelect(idx, wide: wide),
                        onInspectError: () {
                          if (wide) {
                            setState(() => _selectedIndex = idx);
                          }
                          ref.read(diagnosticsDrawerOpenProvider.notifier).state =
                              true;
                        },
                        onMove: (int delta) {
                          final int target = idx + delta;
                          if (target < 0 || target >= items.length) return;
                          ref
                              .read(configProvider.notifier)
                              .moveItem(idx, target);
                          if (_selectedIndex == idx) {
                            setState(() => _selectedIndex = target);
                          }
                        },
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }

  void _openOrSelect(int index, {required bool wide}) {
    if (wide) {
      setState(() => _selectedIndex = index);
    } else {
      context.go(AppRoutes.signal(index));
    }
  }

  static TpBarState _barStateOf(SignalRuntimeState state) => switch (state) {
        SignalRuntimeState.error => TpBarState.error,
        SignalRuntimeState.stale => TpBarState.stale,
        SignalRuntimeState.loading => TpBarState.loading,
        SignalRuntimeState.running || SignalRuntimeState.unpinned =>
          TpBarState.running,
      };

  String _baseDir() {
    try {
      return ref.watch(configRepositoryProvider).paths.baseDir;
    } on Object {
      return '';
    }
  }

  SignalStatus _statusOf(PinItem item, String baseDir) => SignalStatus.of(
        item,
        pathExists: (String p) {
          try {
            return File(resolveScriptPath(p, baseDir)).existsSync();
          } on Object {
            return false;
          }
        },
      );

  /// Zero-orphan `+ New` signal creation dialog.
  Future<void> _openNewSignalDialog(
    BuildContext context, {
    required bool wide,
  }) async {
    final _NewSignalChoice? choice = await showDialog<_NewSignalChoice>(
      context: context,
      barrierColor: TaskPinTheme.of(context).smoke,
      builder: (BuildContext ctx) => const _NewSignalDialog(),
    );
    if (choice == null || !context.mounted) return;

    switch (choice) {
      case _ChooseLuaChoice():
        final String? picked = await pickLuaScriptFile(baseDir: _baseDir());
        if (picked == null || !context.mounted) return;
        final LuaHeader header = await _readHeaderSafe(picked);
        if (!context.mounted) return;
        final String name = _nameFromScriptPath(picked, context.l10n);
        final int intervalMs =
            header.refreshMs >= 1000 ? header.refreshMs : 5000;
        final int index = ref.read(configProvider.notifier).addItem(
              PinItem(
                type: PinItemType.lua,
                name: name,
                luaPath: picked,
                intervalMs: intervalMs,
                params: initialParamsFor(header.params),
              ),
            );
        _openOrSelect(index, wide: wide);

      case _OpenMarketChoice():
        context.go(AppRoutes.market);

      case _CreateUrlChoice(:final String name, :final String url):
        final int index = ref.read(configProvider.notifier).addItem(
              PinItem(
                type: PinItemType.url,
                name: name.trim(),
                url: url.trim(),
                intervalMs: 5000,
              ),
            );
        _openOrSelect(index, wide: wide);
    }
  }

  Future<LuaHeader> _readHeaderSafe(String path) async {
    try {
      final Uint8List bytes = await File(path).readAsBytes();
      return parseLuaHeaderBytes(bytes);
    } on Object {
      return LuaHeader.empty;
    }
  }

  String _nameFromScriptPath(String path, AppLocalizations l10n) {
    final List<String> parts =
        path.split(RegExp(r'[\\/]')).where((String s) => s.isNotEmpty).toList();
    if (parts.isEmpty) return l10n.projectNewName;
    String base = parts.last;
    if (base.toLowerCase().endsWith('.lua')) {
      base = base.substring(0, base.length - 4);
    }
    return base.isEmpty ? l10n.projectNewName : base;
  }

  Future<void> _relocateAll(List<int> indices) async {
    for (final int i in indices) {
      if (!mounted) return;
      final List<PinItem> items = ref.read(configProvider).items;
      if (i < 0 || i >= items.length) continue;
      final String? path = await showRelocateDialog(
        context,
        name: itemDisplayName(items[i], i, context.l10n),
        current: items[i].luaPath,
        baseDir: _baseDir(),
      );
      if (path == null) continue;
      ref.read(configProvider.notifier).editItem(i, (PinItem item) {
        item.luaPath = path;
      });
    }
  }
}

// -- Filter Chip & Attention Strip -------------------------------------------

class _FilterChip extends StatelessWidget {
  const _FilterChip({
    required this.label,
    required this.selected,
    required this.onTap,
    this.critical = false,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;
  final bool critical;

  @override
  Widget build(BuildContext context) {
    final TaskPinTheme theme = TaskPinTheme.of(context);
    final Color fg = selected
        ? (critical ? theme.status.critical : theme.text.primary)
        : (critical ? theme.status.critical : theme.text.secondary);
    final Color bg = selected
        ? (critical ? theme.stateSubtle(TpStateKind.critical) : theme.navActive)
        : Colors.transparent;
    final Color border = selected
        ? (critical ? theme.status.critical : theme.stroke.card)
        : theme.stroke.divider;

    return TpFocusRing(
      radius: TpRadius.control,
      onTap: onTap,
      child: Container(
        height: 24,
        padding: const EdgeInsets.symmetric(horizontal: TpSpacing.s8),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: bg,
          borderRadius: TpRadius.control,
          border: Border.all(color: border),
        ),
        child: Text(
          label,
          style: TpTypography.caption.toTextStyle(tabular: true).copyWith(
                color: fg,
                fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
              ),
        ),
      ),
    );
  }
}

class _AttentionStrip extends StatelessWidget {
  const _AttentionStrip({
    required this.icon,
    required this.color,
    required this.message,
    required this.actionLabel,
    required this.onAction,
  });

  final IconData icon;
  final Color color;
  final String message;
  final String actionLabel;
  final VoidCallback onAction;

  @override
  Widget build(BuildContext context) {
    final TaskPinTheme theme = TaskPinTheme.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: TpSpacing.s12,
        vertical: TpSpacing.s6,
      ),
      decoration: BoxDecoration(
        color: theme.bg.card,
        border: Border(top: BorderSide(color: theme.stroke.divider)),
      ),
      child: Row(
        children: <Widget>[
          Icon(icon, size: 14, color: color),
          const SizedBox(width: TpSpacing.s8),
          Expanded(
            child: Text(
              message,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TpTypography.caption
                  .toTextStyle()
                  .copyWith(color: theme.text.primary),
            ),
          ),
          const SizedBox(width: TpSpacing.s8),
          TpButton(
            label: actionLabel,
            variant: TpButtonVariant.text,
            compact: true,
            onPressed: onAction,
          ),
        ],
      ),
    );
  }
}

// -- Dense Roster Row --------------------------------------------------------

class _RosterRow extends ConsumerStatefulWidget {
  const _RosterRow({
    super.key,
    required this.index,
    required this.totalItems,
    required this.item,
    required this.snapshot,
    required this.configStatus,
    required this.runtimeState,
    required this.selected,
    required this.onSelect,
    required this.onInspectError,
    required this.onMove,
  });

  final int index;
  final int totalItems;
  final PinItem item;
  final BarSnapshot? snapshot;
  final SignalStatus configStatus;
  final SignalRuntimeState runtimeState;
  final bool selected;
  final VoidCallback onSelect;
  final VoidCallback onInspectError;
  final ValueChanged<int> onMove;

  @override
  ConsumerState<_RosterRow> createState() => _RosterRowState();
}

class _RosterRowState extends ConsumerState<_RosterRow> {
  Timer? _tick;

  @override
  void initState() {
    super.initState();
    _syncTick();
  }

  @override
  void didUpdateWidget(_RosterRow oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.runtimeState != widget.runtimeState ||
        oldWidget.snapshot?.updatedAt != widget.snapshot?.updatedAt) {
      _syncTick();
    }
  }

  void _syncTick() {
    _tick?.cancel();
    final bool needsClock =
        (widget.runtimeState == SignalRuntimeState.running ||
            widget.runtimeState == SignalRuntimeState.stale) &&
            widget.snapshot?.updatedAt != null;
    if (!needsClock) return;
    _tick = Timer.periodic(const Duration(seconds: 5), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _tick?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final PinItem item = widget.item;
    final AppLocalizations l10n = context.l10n;
    final TaskPinTheme theme = TaskPinTheme.of(context);

    final String name = itemDisplayName(item, widget.index, l10n);
    final String subline = _subline(l10n);
    final Color sublineColor = switch (widget.runtimeState) {
      SignalRuntimeState.error => theme.status.critical,
      SignalRuntimeState.stale => theme.status.caution,
      SignalRuntimeState.loading => theme.accent.text,
      SignalRuntimeState.running || SignalRuntimeState.unpinned =>
        theme.text.tertiary,
    };

    final bool isLuaWithPath =
        item.type == PinItemType.lua && item.luaPath.trim().isNotEmpty;

    return SizedBox(
      height: kProjectRowHeight,
      child: MediaQuery.withClampedTextScaling(
        maxScaleFactor: 1.25,
        child: TpHoverBuilder(
          builder: (BuildContext context, bool hovered) {
            final Color bg = widget.selected
                ? theme.navActive
                : (hovered ? theme.subtle.hover : Colors.transparent);
            final bool showQuickActions = hovered || widget.selected;

            return DecoratedBox(
              decoration: BoxDecoration(
                color: bg,
                border: Border(
                  bottom: BorderSide(color: theme.stroke.divider),
                ),
              ),
              child: Stack(
                children: <Widget>[
                  if (widget.selected)
                    Positioned(
                      left: 0,
                      top: 6,
                      bottom: 6,
                      child: Container(
                        width: 2,
                        decoration: BoxDecoration(
                          color: theme.accent.fill,
                          borderRadius: TpRadius.chip,
                        ),
                      ),
                    ),
                  TpFocusRing(
                    radius: BorderRadius.zero,
                    onTap: widget.onSelect,
                    hitTestBehavior: HitTestBehavior.translucent,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: TpSpacing.s12,
                      ),
                      child: Row(
                        children: <Widget>[
                          _StateIndicator(state: widget.runtimeState),
                          const SizedBox(width: TpSpacing.s8),
                          Expanded(
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              crossAxisAlignment: CrossAxisAlignment.start,
                              mainAxisSize: MainAxisSize.min,
                              children: <Widget>[
                                Text(
                                  name,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TpTypography.bodyStrong
                                      .toTextStyle()
                                      .copyWith(color: theme.text.primary),
                                ),
                                if (subline.isNotEmpty)
                                  GestureDetector(
                                    onTap: widget.runtimeState ==
                                            SignalRuntimeState.error
                                        ? widget.onInspectError
                                        : null,
                                    child: Text(
                                      subline,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TpTypography.caption
                                          .toTextStyle(tabular: true)
                                          .copyWith(color: sublineColor),
                                    ),
                                  ),
                              ],
                            ),
                          ),
                          const SizedBox(width: TpSpacing.s6),
                          if (showQuickActions && item.pinned)
                            TpButton(
                              label: l10n.detailRun,
                              icon: TpIcons.refresh,
                              variant: TpButtonVariant.icon,
                              compact: true,
                              onPressed: () => unawaited(
                                ref
                                    .read(barControllerProvider.notifier)
                                    .refreshItem(widget.index),
                              ),
                            ),
                          if (showQuickActions && isLuaWithPath)
                            TpButton(
                              label: l10n.actionOpenScript,
                              icon: TpIcons.code,
                              variant: TpButtonVariant.icon,
                              compact: true,
                              onPressed: () => openScriptWithDefaultApp(
                                context,
                                item.luaPath.trim(),
                              ),
                            ),
                          const SizedBox(width: TpSpacing.s4),
                          TpSwitch(
                            value: item.pinned,
                            onChanged: (bool _) => toggleItemPinnedWithCap(
                              context,
                              ref,
                              widget.index,
                            ),
                          ),
                          const SizedBox(width: TpSpacing.s2),
                          ProjectMoreButton(
                            index: widget.index,
                            item: item,
                            canMoveUp: widget.index > 0,
                            canMoveDown: widget.index < widget.totalItems - 1,
                            onMoveUp: () => widget.onMove(-1),
                            onMoveDown: () => widget.onMove(1),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            );
          },
        ),
      ),
    );
  }

  String _subline(AppLocalizations l10n) {
    switch (widget.runtimeState) {
      case SignalRuntimeState.error:
        final String? problem = itemConfigProblem(widget.configStatus, l10n);
        if (problem != null) return problem;
        final String? err = widget.snapshot?.error;
        return err == null || err.trim().isEmpty
            ? l10n.statusError
            : _oneLine(err);
      case SignalRuntimeState.loading:
        return l10n.statusLoading;
      case SignalRuntimeState.stale:
        final String age =
            formatRelativeUpdated(widget.snapshot?.updatedAt, l10n);
        return age.isEmpty ? l10n.statusStale : '${l10n.statusStale} · $age';
      case SignalRuntimeState.running:
        final String preview = widget.snapshot?.text.trim() ?? '';
        if (preview.isNotEmpty) return _oneLine(preview);
        final String age =
            formatRelativeUpdated(widget.snapshot?.updatedAt, l10n);
        return age.isEmpty ? l10n.statusRunning : age;
      case SignalRuntimeState.unpinned:
        final String src = itemSourceLabel(widget.item);
        return src.isNotEmpty ? src : l10n.statusNotPinned;
    }
  }
}

class _StateIndicator extends StatelessWidget {
  const _StateIndicator({required this.state});

  final SignalRuntimeState state;

  @override
  Widget build(BuildContext context) {
    final TaskPinTheme theme = TaskPinTheme.of(context);
    if (state == SignalRuntimeState.loading) {
      return SizedBox(
        width: 10,
        height: 10,
        child: CircularProgressIndicator(
          strokeWidth: 1.5,
          color: theme.accent.fill,
        ),
      );
    }

    final (Color color, bool filled) = switch (state) {
      SignalRuntimeState.running => (theme.status.success, true),
      SignalRuntimeState.stale => (theme.status.caution, true),
      SignalRuntimeState.error => (theme.status.critical, true),
      SignalRuntimeState.unpinned => (theme.text.tertiary, false),
      SignalRuntimeState.loading => (theme.accent.fill, true),
    };

    return Container(
      width: 6,
      height: 6,
      decoration: BoxDecoration(
        color: filled ? color : Colors.transparent,
        shape: BoxShape.circle,
        border: filled ? null : Border.all(color: color),
      ),
    );
  }
}

String _oneLine(String text) => text.replaceAll(RegExp(r'\s+'), ' ').trim();

// -- Zero-Orphan "+ New" Creation Dialog -------------------------------------

sealed class _NewSignalChoice {
  const _NewSignalChoice();
}

class _ChooseLuaChoice extends _NewSignalChoice {
  const _ChooseLuaChoice();
}

class _OpenMarketChoice extends _NewSignalChoice {
  const _OpenMarketChoice();
}

class _CreateUrlChoice extends _NewSignalChoice {
  const _CreateUrlChoice({required this.name, required this.url});
  final String name;
  final String url;
}

class _NewSignalDialog extends StatefulWidget {
  const _NewSignalDialog();

  @override
  State<_NewSignalDialog> createState() => _NewSignalDialogState();
}

class _NewSignalDialogState extends State<_NewSignalDialog> {
  bool _showUrlForm = false;
  final TextEditingController _nameController = TextEditingController();
  final TextEditingController _urlController = TextEditingController();

  @override
  void dispose() {
    _nameController.dispose();
    _urlController.dispose();
    super.dispose();
  }

  void _submitUrl() {
    final String url = _urlController.text.trim();
    if (url.isEmpty) return;
    Navigator.of(context).pop(
      _CreateUrlChoice(name: _nameController.text.trim(), url: url),
    );
  }

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = context.l10n;
    final TaskPinTheme theme = TaskPinTheme.of(context);

    return Dialog(
      backgroundColor: Colors.transparent,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      insetPadding: const EdgeInsets.all(TpSpacing.s24),
      shape: const RoundedRectangleBorder(borderRadius: TpRadius.overlay),
      clipBehavior: Clip.antiAlias,
      child: Container(
        width: 420,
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
              padding: const EdgeInsets.all(TpSpacing.s20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  TpText(l10n.newSignalTitle, style: TpTypography.subtitle),
                  const SizedBox(height: TpSpacing.s16),
                  if (!_showUrlForm) ...<Widget>[
                    TpSettingsCard(
                      title: l10n.newSignalChooseLua,
                      icon: TpIcons.code,
                      onTap: () =>
                          Navigator.of(context).pop(const _ChooseLuaChoice()),
                    ),
                    const SizedBox(height: TpSpacing.s8),
                    TpSettingsCard(
                      title: l10n.newSignalFromMarket,
                      icon: TpIcons.market,
                      onTap: () =>
                          Navigator.of(context).pop(const _OpenMarketChoice()),
                    ),
                    const SizedBox(height: TpSpacing.s8),
                    TpSettingsCard(
                      title: l10n.newSignalUrl,
                      icon: TpIcons.externalLink,
                      onTap: () => setState(() => _showUrlForm = true),
                    ),
                  ] else ...<Widget>[
                    TpTextField(
                      controller: _urlController,
                      label: l10n.detailAddress,
                      hint: 'https://api.example.com/status',
                      autofocus: true,
                      onChanged: (_) => setState(() {}),
                      onSubmitted: (_) => _submitUrl(),
                    ),
                    const SizedBox(height: TpSpacing.s12),
                    TpTextField(
                      controller: _nameController,
                      label: l10n.detailName,
                      hint: l10n.projectNewName,
                      onSubmitted: (_) => _submitUrl(),
                    ),
                  ],
                ],
              ),
            ),
            Container(
              color: theme.bg.cardSecondary,
              padding: const EdgeInsets.symmetric(
                horizontal: TpSpacing.s20,
                vertical: TpSpacing.s12,
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: <Widget>[
                  if (_showUrlForm) ...<Widget>[
                    TpButton(
                      label: l10n.editCancel,
                      compact: true,
                      onPressed: () => setState(() => _showUrlForm = false),
                    ),
                    const SizedBox(width: TpSpacing.s8),
                    TpButton(
                      label: l10n.mainAdd,
                      variant: TpButtonVariant.primary,
                      compact: true,
                      enabled: _urlController.text.trim().isNotEmpty,
                      onPressed: _submitUrl,
                    ),
                  ] else
                    TpButton(
                      label: l10n.editCancel,
                      compact: true,
                      onPressed: () => Navigator.of(context).pop(),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// -- Exported Row Actions & Dialogs ------------------------------------------

enum _RowAction { openScript, openWith, copy, moveUp, moveDown, delete }

/// The "more" icon button: open script / open with / duplicate / move / delete.
class ProjectMoreButton extends ConsumerWidget {
  const ProjectMoreButton({
    super.key,
    required this.index,
    required this.item,
    this.canMoveUp = false,
    this.canMoveDown = false,
    this.onMoveUp,
    this.onMoveDown,
  });

  final int index;
  final PinItem item;
  final bool canMoveUp;
  final bool canMoveDown;
  final VoidCallback? onMoveUp;
  final VoidCallback? onMoveDown;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Builder(
      builder: (BuildContext ctx) => TpButton(
        label: context.l10n.projectMore,
        icon: TpIcons.more,
        variant: TpButtonVariant.icon,
        compact: true,
        onPressed: () {
          final RenderBox box = ctx.findRenderObject()! as RenderBox;
          _openMenu(
            context,
            ref,
            box.localToGlobal(Offset(0, box.size.height)),
          );
        },
      ),
    );
  }

  Future<void> _openMenu(
    BuildContext context,
    WidgetRef ref,
    Offset position,
  ) async {
    final AppLocalizations l10n = context.l10n;
    final TaskPinTheme theme = TaskPinTheme.of(context);
    final Size screen = MediaQuery.sizeOf(context);
    final bool isLuaWithPath =
        item.type == PinItemType.lua && item.luaPath.trim().isNotEmpty;

    PopupMenuItem<_RowAction> entry(
      _RowAction action,
      IconData icon,
      String label, {
      bool destructive = false,
    }) =>
        PopupMenuItem<_RowAction>(
          value: action,
          height: 32,
          child: Row(
            children: <Widget>[
              Icon(
                icon,
                size: 16,
                color: destructive ? theme.status.critical : theme.text.primary,
              ),
              const SizedBox(width: TpSpacing.s12),
              Text(
                label,
                style: TpTypography.body.toTextStyle().copyWith(
                      color: destructive
                          ? theme.status.critical
                          : theme.text.primary,
                    ),
              ),
            ],
          ),
        );

    final _RowAction? picked = await showMenu<_RowAction>(
      context: context,
      position: RelativeRect.fromLTRB(
        position.dx,
        position.dy,
        screen.width - position.dx,
        screen.height - position.dy,
      ),
      color: theme.bg.flyout,
      surfaceTintColor: Colors.transparent,
      shadowColor: theme.shadowFlyout.first.color,
      elevation: 8,
      shape: RoundedRectangleBorder(
        borderRadius: TpRadius.overlay,
        side: BorderSide(color: theme.stroke.card),
      ),
      items: <PopupMenuEntry<_RowAction>>[
        if (isLuaWithPath) ...<PopupMenuEntry<_RowAction>>[
          entry(_RowAction.openScript, TpIcons.code, l10n.detailScriptOpen),
          entry(_RowAction.openWith, TpIcons.externalLink, l10n.detailOpenWith),
        ],
        entry(_RowAction.copy, TpIcons.copy, l10n.actionDuplicate),
        if (canMoveUp && onMoveUp != null)
          entry(_RowAction.moveUp, TpIcons.arrowUp, l10n.actionMoveUp),
        if (canMoveDown && onMoveDown != null)
          entry(_RowAction.moveDown, TpIcons.arrowDown, l10n.actionMoveDown),
        entry(
          _RowAction.delete,
          TpIcons.delete,
          l10n.mainDelete,
          destructive: true,
        ),
      ],
    );
    if (picked == null || !context.mounted) return;

    switch (picked) {
      case _RowAction.openScript:
        await openScriptWithDefaultApp(context, item.luaPath.trim());
      case _RowAction.openWith:
        final List<ScriptEditor> editors =
            ref.read(scriptEditorsProvider).valueOrNull ??
                const <ScriptEditor>[];
        await pickScriptEditor(context, item.luaPath.trim(), position, editors);
      case _RowAction.copy:
        final PinItem copy = item.copy();
        copy.pinned = false;
        copy.name =
            '${itemDisplayName(item, index, l10n)}${l10n.projectCopySuffix}';
        ref.read(configProvider.notifier).addItem(copy);
      case _RowAction.moveUp:
        onMoveUp?.call();
      case _RowAction.moveDown:
        onMoveDown?.call();
      case _RowAction.delete:
        await confirmProjectDelete(context, ref, index, item);
    }
  }
}

/// A delete icon button that asks for confirmation.
class ProjectDeleteButton extends ConsumerWidget {
  const ProjectDeleteButton({
    super.key,
    required this.index,
    required this.item,
  });

  final int index;
  final PinItem item;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return TpButton(
      label: context.l10n.mainDelete,
      icon: TpIcons.delete,
      variant: TpButtonVariant.icon,
      compact: true,
      onPressed: () => confirmProjectDelete(context, ref, index, item),
    );
  }
}

/// Confirms and deletes the item at [index].
Future<void> confirmProjectDelete(
  BuildContext context,
  WidgetRef ref,
  int index,
  PinItem item,
) async {
  final AppLocalizations l10n = context.l10n;
  final bool? confirmed = await TpConfirmDialog.show(
    context,
    title: l10n.projectDeleteTitle,
    message: l10n.confirmDeleteDesc,
    detail: itemDisplayName(item, index, l10n),
    confirmLabel: l10n.mainDelete,
    cancelLabel: l10n.editCancel,
    destructive: true,
  );
  if (confirmed != true) return;
  ref.read(configProvider.notifier).removeItemAt(index);
}

/// Asks for a new script path. Returns null when cancelled.
Future<String?> showRelocateDialog(
  BuildContext context, {
  required String name,
  required String current,
  String? baseDir,
}) {
  return showDialog<String>(
    context: context,
    barrierColor: TaskPinTheme.of(context).smoke,
    builder: (BuildContext ctx) =>
        _RelocateDialog(name: name, current: current, baseDir: baseDir),
  );
}

class _RelocateDialog extends StatefulWidget {
  const _RelocateDialog({
    required this.name,
    required this.current,
    this.baseDir,
  });

  final String name;
  final String current;
  final String? baseDir;

  @override
  State<_RelocateDialog> createState() => _RelocateDialogState();
}

class _RelocateDialogState extends State<_RelocateDialog> {
  late final TextEditingController _controller =
      TextEditingController(text: widget.current);

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _choose() async {
    final String? picked = await pickLuaScriptFile(
      currentPath: _controller.text,
      baseDir: widget.baseDir,
    );
    if (picked == null || !mounted) return;
    setState(() {
      _controller.text = picked;
    });
  }

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = context.l10n;
    final TaskPinTheme theme = TaskPinTheme.of(context);
    return Dialog(
      backgroundColor: Colors.transparent,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      insetPadding: const EdgeInsets.all(TpSpacing.s24),
      shape: const RoundedRectangleBorder(borderRadius: TpRadius.overlay),
      clipBehavior: Clip.antiAlias,
      child: Container(
        width: 448,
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
              padding: const EdgeInsets.all(TpSpacing.s20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  TpText(
                    l10n.projectRelocateTitle,
                    style: TpTypography.subtitle,
                  ),
                  const SizedBox(height: TpSpacing.s12),
                  TpText(
                    l10n.projectRelocateMessage(widget.name),
                    style: TpTypography.body,
                  ),
                  const SizedBox(height: TpSpacing.s12),
                  Row(
                    children: <Widget>[
                      Expanded(child: TpTextField(controller: _controller)),
                      const SizedBox(width: TpSpacing.s8),
                      TpButton(
                        label: l10n.actionChooseFile,
                        icon: TpIcons.folder,
                        compact: true,
                        onPressed: _choose,
                      ),
                    ],
                  ),
                ],
              ),
            ),
            Container(
              color: theme.bg.cardSecondary,
              padding: const EdgeInsets.symmetric(
                horizontal: TpSpacing.s20,
                vertical: TpSpacing.s12,
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: <Widget>[
                  TpButton(
                    label: l10n.editOk,
                    variant: TpButtonVariant.primary,
                    compact: true,
                    onPressed: () => Navigator.of(context)
                        .pop(_controller.text.trim()),
                  ),
                  const SizedBox(width: TpSpacing.buttonGap),
                  TpButton(
                    label: l10n.editCancel,
                    compact: true,
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// `2 秒前更新` / `updated 2 s ago`.
String formatRelativeUpdated(DateTime? time, AppLocalizations l10n) {
  if (time == null) return '';
  final Duration age = DateTime.now().difference(time);
  if (age.inSeconds < 1) return l10n.projectUpdatedJustNow;
  if (age.inMinutes < 1) return l10n.projectUpdatedSec(age.inSeconds);
  if (age.inHours < 1) return l10n.projectUpdatedMin(age.inMinutes);
  if (age.inDays < 1) return l10n.projectUpdatedHour(age.inHours);
  return l10n.projectUpdatedDay(age.inDays);
}
