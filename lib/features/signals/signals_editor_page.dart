// Redesigned Signal Inspector / Editor.
//
// Works both embedded as the right-hand pane of the Master-Detail Signals
// Workbench (`embedded: true`) and full-width on narrow viewports
// (`embedded: false`).
//
// Layout:
//   1. Sticky Header: inline editable Name, status badge, Run (Ctrl+R), Pin
//      switch (Ctrl+P), Open script split button, and overflow actions.
//   2. Sticky Calibration Bay: 1:1 48 px TpBarPreviewStrip over the active
//      Dark/Light taskbar backdrop, latency/width meta, low-contrast guard
//      (< 3.0:1), Preview Popup action, and inline selectable error traceback.
//   3. Two-Tab Body (`Setup` | `Display & Click`) eliminating multi-screen
//      vertical scrolling and hiding magic `0`/`-1` sentinels.

import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart'
    show Clipboard, ClipboardData, LogicalKeyboardKey;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:taskpin_design/taskpin_design.dart';
import 'package:taskpin_engine/taskpin_engine.dart'
    show ClickAction, EngineApi, ParamDecl, ScriptResult;

import '../../app/l10n.dart';
import '../../app/shell/routes.dart';
import '../../app/windows/dialog_window.dart';
import '../../core/app/app_providers.dart';
import '../../core/bar/bar_controller.dart';
import '../../core/bar/bar_source.dart'
    show ResolvedBarContent, resolveContent, resolveScriptPath;
import '../../core/config/config_providers.dart';
import '../../core/config/config_schema.dart';
import '../../core/engine/engine_provider.dart';
import '../../core/engine/engine_run.dart';
import '../../core/net/http_providers.dart';
import '../../core/script/script_file_picker.dart';
import '../dialogs/dialog_spec.dart' as dlg;
import 'data/lua_header.dart' show LuaHeader, LuaHeaderParam;
import 'data/param_merge.dart';
import 'data/req_headers_codec.dart';
import 'widgets/config_color_field.dart';
import 'widgets/item_labels.dart';
import 'widgets/item_status.dart';
import 'widgets/script_open_card.dart';

/// What a click on a URL taskbar item does.
enum ClickMode { none, link, popup }

enum _InspectorTab { setup, displayClick }

enum _InspectorMoreAction { duplicate, delete }

/// Resolves the effective strip background override (per-item or global), or
/// null when the strip should follow the Windows taskbar surface.
Color? effectiveStripBackground(PinItem item, TaskPinConfig config) {
  bool isUnset(String wire) {
    final String t = wire.trim().toUpperCase();
    return t.isEmpty || t == '00000000' || t == '0X00000000';
  }

  if (!ConfigColor.isUseGlobal(item.barBgColor) && !isUnset(item.barBgColor)) {
    final int? raw = ConfigColor.tryParse(item.barBgColor);
    if (raw != null) return Color(ConfigColor.colorrefToArgb(raw));
  }
  if (!ConfigColor.isUseGlobal(config.bgColor) && !isUnset(config.bgColor)) {
    final int? raw = ConfigColor.tryParse(config.bgColor);
    if (raw != null) return Color(ConfigColor.colorrefToArgb(raw));
  }
  return null;
}

/// Checks whether the current primary focus is inside an editable text field.
bool isEditableTextFocused() {
  final BuildContext? ctx = FocusManager.instance.primaryFocus?.context;
  if (ctx == null) return false;
  if (ctx.widget is EditableText) return true;
  return ctx.findAncestorWidgetOfExactType<EditableText>() != null;
}

/// Toggles [index]'s pinned state, enforcing [ConfigLimits.maxBars].
bool toggleItemPinnedWithCap(
  BuildContext context,
  WidgetRef ref,
  int index,
) {
  final TaskPinConfig config = ref.read(configProvider);
  if (index < 0 || index >= config.items.length) return false;
  final PinItem item = config.items[index];
  if (!item.pinned) {
    final int pinnedCount =
        config.items.where((PinItem it) => it.pinned).length;
    if (pinnedCount >= ConfigLimits.maxBars) {
      TpToastHost.show(
        context,
        TpToast(
          message: context.l10n.taskbarCapReached(ConfigLimits.maxBars),
          kind: TpStateKind.caution,
        ),
      );
      return false;
    }
  }
  ref.read(configProvider.notifier).togglePinned(index);
  return true;
}

/// The detail / inspector view for one signal item.
class SignalsEditorPage extends ConsumerStatefulWidget {
  const SignalsEditorPage({
    super.key,
    required this.index,
    this.embedded = false,
    this.onDeleted,
  });

  /// Index into `TaskPinConfig.items`.
  final int index;

  /// True when mounted as the right-hand pane of the Master-Detail workbench.
  final bool embedded;

  /// Optional callback fired after this item is deleted in embedded mode.
  final VoidCallback? onDeleted;

  @override
  ConsumerState<SignalsEditorPage> createState() => _SignalsEditorPageState();
}

class _SignalsEditorPageState extends ConsumerState<SignalsEditorPage> {
  _InspectorTab _tab = _InspectorTab.setup;

  LuaHeader? _header;
  String? _headerFor;
  String? _headerError;

  TpBarContent? _content;
  ScriptResult? _result;
  String? _runError;
  Duration? _runDuration;
  DateTime? _runAt;
  bool _running = false;

  late ClickMode _clickMode;
  final DialogWindowHost _dialogHost = DialogWindowHost();

  final TextEditingController _nameController = TextEditingController();
  final FocusNode _nameFocus = FocusNode();
  final TextEditingController _pathController = TextEditingController();
  Timer? _paramRunDebounce;

  bool get _valid =>
      widget.index >= 0 &&
      widget.index < ref.read(configProvider).items.length;

  PinItem get _item => ref.read(configProvider).items[widget.index];

  @override
  void initState() {
    super.initState();
    if (_valid) {
      _syncControllersFromItem(_item);
      _clickMode = _modeOf(_item);
      _loadHeader();
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _valid) _run();
      });
    } else {
      _clickMode = ClickMode.none;
    }
  }

  @override
  void didUpdateWidget(SignalsEditorPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.index != widget.index && _valid) {
      _paramRunDebounce?.cancel();
      _content = null;
      _result = null;
      _runError = null;
      _runDuration = null;
      _runAt = null;
      _running = false;
      _syncControllersFromItem(_item);
      _clickMode = _modeOf(_item);
      _loadHeader();
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _valid) _run();
      });
    }
  }

  void _syncControllersFromItem(PinItem item) {
    if (!_nameFocus.hasFocus && _nameController.text != item.name) {
      _nameController.text = item.name;
    }
    if (_pathController.text != item.luaPath) {
      _pathController.text = item.luaPath;
    }
  }

  @override
  void dispose() {
    _paramRunDebounce?.cancel();
    _nameController.dispose();
    _nameFocus.dispose();
    _pathController.dispose();
    super.dispose();
  }

  static ClickMode _modeOf(PinItem item) {
    if (!item.clickEnabled) return ClickMode.none;
    return item.clickUrl.trim().isNotEmpty ? ClickMode.link : ClickMode.popup;
  }

  void _edit(void Function(PinItem item) mutate) =>
      ref.read(configProvider.notifier).editItem(widget.index, mutate);

  Future<void> _chooseScriptFile() async {
    final String? baseDir = _baseDir();
    final String? picked = await pickLuaScriptFile(
      currentPath: _item.luaPath,
      baseDir: baseDir,
    );
    if (picked == null || !mounted) return;
    _pathController.text = picked;
    _edit((PinItem i) => i.luaPath = picked);
    await _loadHeader();
    if (mounted) {
      unawaited(_runAndRefreshBar());
    }
  }

  Future<void> _loadHeader() async {
    if (!_valid) return;
    final PinItem item = _item;
    final String path = item.luaPath.trim();
    if (item.type != PinItemType.lua || path.isEmpty) {
      setState(() {
        _header = LuaHeader.empty;
        _headerFor = null;
        _headerError = null;
      });
      return;
    }
    setState(() {
      _headerFor = path;
      _headerError = null;
    });
    try {
      final String resolvedPath = resolveScriptPath(path, _baseDir() ?? '');
      final EngineApi engine = await ref.read(engineProvider.future);
      final List<ParamDecl> decls = await engine.parseParams(resolvedPath);
      final int refresh = await engine.parseRefresh(resolvedPath);
      if (!mounted || _headerFor != path) return;
      setState(() {
        _header = LuaHeader(
          params: <LuaHeaderParam>[
            for (final ParamDecl d in decls)
              LuaHeaderParam(key: d.key, type: d.type, label: d.label),
          ],
          refreshMs: refresh,
        );
      });
    } catch (e) {
      if (!mounted || _headerFor != path) return;
      setState(() {
        _header = LuaHeader.empty;
        _headerError = '$e';
      });
    }
  }

  /// Runs the script locally for preview AND refreshes the live taskbar bar
  /// when this item is pinned.
  Future<void> _runAndRefreshBar() async {
    if (!_valid) return;
    final bool pinned = _item.pinned;
    final Future<void> preview = _run();
    if (pinned) {
      unawaited(ref.read(barControllerProvider.notifier).refreshItem(widget.index));
    }
    await preview;
  }

  Future<void> _run() async {
    if (!_valid || _running) return;
    final PinItem item = _item;
    final bool hasSource = item.type == PinItemType.lua
        ? item.luaPath.trim().isNotEmpty
        : item.url.trim().isNotEmpty;
    if (!hasSource) {
      setState(() {
        _content = null;
        _result = null;
        _runError = null;
      });
      return;
    }

    setState(() => _running = true);
    final Stopwatch sw = Stopwatch()..start();
    try {
      final EngineApi engine = await ref.read(engineProvider.future);
      final ResolvedBarContent resolved = await resolveContent(
        engine: engine,
        item: item,
        fetcher: ref.read(httpFetcherProvider),
        baseDirectory: _baseDir(),
      );
      sw.stop();
      if (!mounted) return;
      setState(() {
        _running = false;
        _content = resolved.content;
        _result = resolved.result;
        _runError = resolved.failed ? (resolved.error ?? '') : null;
        _runDuration = sw.elapsed;
        _runAt = DateTime.now();
      });
    } catch (e) {
      sw.stop();
      if (!mounted) return;
      setState(() {
        _running = false;
        _content = null;
        _result = null;
        _runError = '$e';
        _runDuration = sw.elapsed;
        _runAt = DateTime.now();
      });
    }
  }

  void _scheduleParamRun() {
    _paramRunDebounce?.cancel();
    _paramRunDebounce = Timer(const Duration(milliseconds: 600), () {
      if (mounted && _valid) {
        unawaited(_runAndRefreshBar());
      }
    });
  }

  String? _baseDir() {
    try {
      return ref.read(configRepositoryProvider).paths.baseDir;
    } on Object {
      return null;
    }
  }

  SignalStatus _configStatusOf(PinItem item) {
    final String baseDir = _baseDir() ?? '';
    return SignalStatus.of(
      item,
      pathExists: (String p) {
        try {
          return File(resolveScriptPath(p, baseDir)).existsSync();
        } on Object {
          return false;
        }
      },
    );
  }

  Future<void> _previewPopup(PinItem item, ScriptResult result) async {
    final dlg.DialogSpec? spec = dlg.DialogSpec.fromScriptResult(
      scriptResultToDialogMap(result),
    );
    if (spec == null) return;
    final bool opened = await _dialogHost.open(
      spec,
      luaPath: item.luaPath.trim(),
      argsJson: argsJsonFromParams(item.params),
    );
    if (!opened && mounted) {
      TpToastHost.show(
        context,
        TpToast(
          message: context.l10n.detailNoMultiWindow,
          kind: TpStateKind.caution,
        ),
      );
    }
  }

  void _duplicateItem(PinItem item) {
    final AppLocalizations l10n = context.l10n;
    final PinItem copy = item.copy();
    copy.pinned = false;
    copy.name = '${itemDisplayName(item, widget.index, l10n)}${l10n.projectCopySuffix}';
    ref.read(configProvider.notifier).addItem(copy);
  }

  Future<void> _confirmDelete(PinItem item) async {
    final AppLocalizations l10n = context.l10n;
    final bool? confirmed = await TpConfirmDialog.show(
      context,
      title: l10n.projectDeleteTitle,
      message: l10n.confirmDeleteDesc,
      detail: itemDisplayName(item, widget.index, l10n),
      confirmLabel: l10n.mainDelete,
      cancelLabel: l10n.editCancel,
      destructive: true,
    );
    if (confirmed != true || !mounted) return;
    ref.read(configProvider.notifier).removeItemAt(widget.index);
    if (widget.onDeleted != null) {
      widget.onDeleted!();
    } else if (!widget.embedded) {
      context.go(AppRoutes.signals);
    }
  }

  Future<void> _copyError(String text) async {
    await Clipboard.setData(ClipboardData(text: text));
    if (!mounted) return;
    TpToastHost.show(
      context,
      TpToast(
        message: context.l10n.diagnosticsCopied,
        kind: TpStateKind.success,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final TaskPinConfig config = ref.watch(configProvider);
    if (widget.index < 0 || widget.index >= config.items.length) {
      if (!widget.embedded) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) context.go(AppRoutes.signals);
        });
      }
      return const SizedBox.shrink();
    }

    final PinItem item = config.items[widget.index];
    final BarState barState = ref.watch(barControllerProvider);
    final BarSnapshot? liveSnapshot = barState.bars[widget.index];
    final Brightness backdrop = ref.watch(taskbarBackdropBrightnessProvider);
    final TaskPinTheme theme = TaskPinTheme.of(context);
    final AppLocalizations l10n = context.l10n;

    final SignalStatus configStatus = _configStatusOf(item);
    final bool refreshing = _running || barState.isRefreshing(widget.index);
    final String? effectiveError = _runError ??
        (item.pinned ? liveSnapshot?.error : null);
    final SignalRuntimeState runtimeState = resolveSignalRuntimeState(
      item: item,
      configStatus: configStatus,
      isRefreshing: refreshing,
      updatedAt: _runAt ?? liveSnapshot?.updatedAt,
      runtimeError: effectiveError,
    );

    final Widget body = ColoredBox(
      color: theme.bg.window,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          _stickyHeader(context, item, runtimeState),
          const TpDivider(),
          _calibrationBay(
            context,
            config: config,
            item: item,
            liveSnapshot: liveSnapshot,
            backdrop: backdrop,
            configStatus: configStatus,
            runtimeState: runtimeState,
            effectiveError: effectiveError,
          ),
          const TpDivider(),
          Padding(
            padding: const EdgeInsets.fromLTRB(
              TpSpacing.s16,
              TpSpacing.s12,
              TpSpacing.s16,
              TpSpacing.s8,
            ),
            child: Align(
              alignment: Alignment.centerLeft,
              child: TpSegmentedControl<_InspectorTab>(
                value: _tab,
                onChanged: (_InspectorTab next) => setState(() => _tab = next),
                segments: <TpSelectItem<_InspectorTab>>[
                  TpSelectItem<_InspectorTab>(
                    value: _InspectorTab.setup,
                    label: l10n.tabSetup,
                  ),
                  TpSelectItem<_InspectorTab>(
                    value: _InspectorTab.displayClick,
                    label: l10n.tabDisplayClick,
                  ),
                ],
              ),
            ),
          ),
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(
                TpSpacing.s16,
                TpSpacing.s8,
                TpSpacing.s16,
                TpSpacing.s32,
              ),
              child: _tab == _InspectorTab.setup
                  ? _setupTab(context, item)
                  : _displayClickTab(context, config, item),
            ),
          ),
        ],
      ),
    );

    // When standalone (narrow mode), bind inspector keyboard shortcuts directly.
    if (!widget.embedded) {
      return CallbackShortcuts(
        bindings: <ShortcutActivator, VoidCallback>{
          const SingleActivator(LogicalKeyboardKey.keyR, control: true): () =>
              unawaited(_runAndRefreshBar()),
          const SingleActivator(LogicalKeyboardKey.f5): () =>
              unawaited(_runAndRefreshBar()),
          const SingleActivator(LogicalKeyboardKey.keyP, control: true): () =>
              toggleItemPinnedWithCap(context, ref, widget.index),
          const SingleActivator(LogicalKeyboardKey.keyO, control: true): () {
            if (item.type == PinItemType.lua &&
                item.luaPath.trim().isNotEmpty) {
              unawaited(openScriptWithDefaultApp(context, item.luaPath.trim()));
            }
          },
          const SingleActivator(LogicalKeyboardKey.escape): () {
            if (!isEditableTextFocused()) {
              context.go(AppRoutes.signals);
            }
          },
        },
        child: Focus(autofocus: true, child: body),
      );
    }

    return body;
  }

  // -- Sticky Header --------------------------------------------------------

  Widget _stickyHeader(
    BuildContext context,
    PinItem item,
    SignalRuntimeState runtimeState,
  ) {
    final AppLocalizations l10n = context.l10n;
    final TaskPinTheme theme = TaskPinTheme.of(context);
    final bool isLuaWithPath =
        item.type == PinItemType.lua && item.luaPath.trim().isNotEmpty;

    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: TpSpacing.s16,
        vertical: TpSpacing.s8,
      ),
      color: theme.bg.card,
      child: Row(
        children: <Widget>[
          if (!widget.embedded) ...<Widget>[
            TpButton(
              label: l10n.navProjects,
              icon: TpIcons.back,
              variant: TpButtonVariant.icon,
              compact: true,
              onPressed: () => context.go(AppRoutes.signals),
            ),
            const SizedBox(width: TpSpacing.s8),
          ],
          Expanded(
            child: TextField(
              controller: _nameController,
              focusNode: _nameFocus,
              onChanged: (String v) => _edit((PinItem i) => i.name = v),
              style: TpTypography.subtitle
                  .toTextStyle()
                  .copyWith(color: theme.text.primary),
              decoration: InputDecoration(
                isDense: true,
                border: InputBorder.none,
                contentPadding: const EdgeInsets.symmetric(vertical: 4),
                hintText: itemDisplayName(item, widget.index, l10n),
                hintStyle: TpTypography.subtitle
                    .toTextStyle()
                    .copyWith(color: theme.text.tertiary),
              ),
            ),
          ),
          const SizedBox(width: TpSpacing.s8),
          _StatusPill(state: runtimeState),
          const SizedBox(width: TpSpacing.s12),
          TpButton(
            label: l10n.detailRun,
            icon: TpIcons.play,
            compact: true,
            enabled: !_running,
            onPressed: _runAndRefreshBar,
          ),
          const SizedBox(width: TpSpacing.s8),
          TpTooltip(
            message: l10n.projectPinToTaskbar,
            child: TpSwitch(
              value: item.pinned,
              onChanged: (bool _) =>
                  toggleItemPinnedWithCap(context, ref, widget.index),
            ),
          ),
          if (isLuaWithPath) ...<Widget>[
            const SizedBox(width: TpSpacing.s8),
            ScriptOpenSplitButton(
              path: item.luaPath.trim(),
              compact: true,
              showLabel: false,
            ),
          ],
          const SizedBox(width: TpSpacing.s4),
          Builder(
            builder: (BuildContext ctx) => TpButton(
              label: l10n.projectMore,
              icon: TpIcons.more,
              variant: TpButtonVariant.icon,
              compact: true,
              onPressed: () {
                final RenderBox box = ctx.findRenderObject()! as RenderBox;
                _openMoreMenu(
                  context,
                  item,
                  box.localToGlobal(Offset(0, box.size.height)),
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _openMoreMenu(
    BuildContext context,
    PinItem item,
    Offset position,
  ) async {
    final AppLocalizations l10n = context.l10n;
    final TaskPinTheme theme = TaskPinTheme.of(context);
    final Size screen = MediaQuery.sizeOf(context);

    PopupMenuItem<_InspectorMoreAction> entry(
      _InspectorMoreAction action,
      IconData icon,
      String label, {
      bool destructive = false,
    }) =>
        PopupMenuItem<_InspectorMoreAction>(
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

    final _InspectorMoreAction? picked = await showMenu<_InspectorMoreAction>(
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
      items: <PopupMenuEntry<_InspectorMoreAction>>[
        entry(_InspectorMoreAction.duplicate, TpIcons.copy, l10n.actionDuplicate),
        entry(
          _InspectorMoreAction.delete,
          TpIcons.delete,
          l10n.mainDelete,
          destructive: true,
        ),
      ],
    );
    if (picked == null || !context.mounted) return;
    switch (picked) {
      case _InspectorMoreAction.duplicate:
        _duplicateItem(item);
      case _InspectorMoreAction.delete:
        await _confirmDelete(item);
    }
  }

  // -- Sticky Calibration Bay -----------------------------------------------

  Widget _calibrationBay(
    BuildContext context, {
    required TaskPinConfig config,
    required PinItem item,
    required BarSnapshot? liveSnapshot,
    required Brightness backdrop,
    required SignalStatus configStatus,
    required SignalRuntimeState runtimeState,
    required String? effectiveError,
  }) {
    final AppLocalizations l10n = context.l10n;
    final TaskPinTheme theme = TaskPinTheme.of(context);
    final TpTaskbarSurfaceColors palette = theme.taskbarSurface(backdrop);
    final Color? customBg = effectiveStripBackground(item, config);

    final TpBarContent? content =
        (_content != null && !_content!.isEmpty) ? _content : liveSnapshot?.content;
    final bool hasContent = content != null && !content.isEmpty;

    final TpBarState barState = switch (runtimeState) {
      SignalRuntimeState.error => TpBarState.error,
      SignalRuntimeState.stale => TpBarState.stale,
      SignalRuntimeState.loading => TpBarState.loading,
      SignalRuntimeState.running || SignalRuntimeState.unpinned =>
        TpBarState.running,
    };

    // Low-contrast check against the active simulated taskbar backdrop.
    final double? lowestContrast = hasContent
        ? tpLowestContentContrast(
            content,
            palette.surface,
            stripBackground: customBg,
            defaultTextColor: palette.defaultText,
          )
        : null;
    final bool lowContrast =
        lowestContrast != null && lowestContrast < kTpMinReadableContrast;

    final Duration? duration = _runDuration;
    final DateTime? at = _runAt ?? liveSnapshot?.updatedAt;
    final String meta = _running
        ? l10n.detailRunning
        : (duration != null && at != null
            ? l10n.detailPreviewMeta(duration.inMilliseconds, _clock(at))
            : (at != null ? _clock(at) : l10n.detailPreviewIdle));
    final String widthText =
        item.barWidth > 0 ? '${item.barWidth} px' : l10n.widthAuto;

    final ScriptResult? result = _result;
    final bool canPreviewPopup = result != null &&
        result.clickable &&
        result.clickAction == ClickAction.dialog;

    final String? configProblem = itemConfigProblem(configStatus, l10n);
    final String? errorDisplay =
        configProblem ?? (effectiveError != null && effectiveError.trim().isNotEmpty ? effectiveError.trim() : null);

    return Container(
      color: theme.bg.cardSecondary,
      padding: const EdgeInsets.all(TpSpacing.s16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Container(
            height: 48,
            clipBehavior: Clip.hardEdge,
            alignment: Alignment.centerLeft,
            decoration: BoxDecoration(
              color: palette.surface,
              borderRadius: TpRadius.control,
              border: Border.all(color: palette.segmentBorder),
            ),
            child: hasContent
                ? SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: TpBarPreviewStrip(
                      content: content,
                      height: 48,
                      width:
                          item.barWidth > 0 ? item.barWidth.toDouble() : null,
                      backgroundOverride: customBg,
                      surfacePalette: palette,
                      state: barState,
                      showStateStrip: false,
                      showBottomStatusBar: true,
                    ),
                  )
                : Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: TpSpacing.s12,
                    ),
                    child: Text(
                      _running
                          ? l10n.detailRunning
                          : (_runAt == null
                              ? l10n.detailPreviewIdle
                              : itemDisplayName(item, widget.index, l10n)),
                      style: TpTypography.caption
                          .toTextStyle()
                          .copyWith(color: palette.defaultLabel),
                    ),
                  ),
          ),
          const SizedBox(height: TpSpacing.s8),
          Wrap(
            spacing: TpSpacing.s12,
            runSpacing: TpSpacing.s6,
            crossAxisAlignment: WrapCrossAlignment.center,
            alignment: WrapAlignment.spaceBetween,
            children: <Widget>[
              Wrap(
                spacing: TpSpacing.s12,
                runSpacing: TpSpacing.s4,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: <Widget>[
                  Text(
                    meta,
                    style: TpTypography.caption
                        .toTextStyle(tabular: true)
                        .copyWith(color: theme.text.secondary),
                  ),
                  Text(
                    widthText,
                    style: TpTypography.caption
                        .toTextStyle(tabular: true)
                        .copyWith(color: theme.text.tertiary),
                  ),
                  if (lowContrast)
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: TpSpacing.s6,
                        vertical: TpSpacing.s2,
                      ),
                      decoration: BoxDecoration(
                        color: theme.stateSubtle(TpStateKind.caution),
                        borderRadius: TpRadius.segment,
                        border: Border.all(color: theme.status.caution),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: <Widget>[
                          Icon(
                            TpIcons.warning,
                            size: 12,
                            color: theme.status.caution,
                          ),
                          const SizedBox(width: TpSpacing.s4),
                          Text(
                            l10n.contrastLowWarning(
                              lowestContrast.toStringAsFixed(1),
                            ),
                            style: TpTypography.caption
                                .toTextStyle(tabular: true)
                                .copyWith(color: theme.status.caution),
                          ),
                        ],
                      ),
                    ),
                ],
              ),
              if (canPreviewPopup)
                TpButton(
                  label: l10n.detailPreviewDialog,
                  icon: TpIcons.externalLink,
                  variant: TpButtonVariant.text,
                  compact: true,
                  onPressed: () => _previewPopup(item, result),
                ),
            ],
          ),
          if (errorDisplay != null) ...<Widget>[
            const SizedBox(height: TpSpacing.s12),
            TpSurface(
              level: TpSurfaceLevel.inset,
              radius: TpRadius.control,
              padding: const EdgeInsets.all(TpSpacing.s12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxHeight: 112),
                    child: SingleChildScrollView(
                      child: SelectableText(
                        errorDisplay,
                        style: TpTypography.mono
                            .toTextStyle()
                            .copyWith(color: theme.status.critical),
                      ),
                    ),
                  ),
                  const SizedBox(height: TpSpacing.s8),
                  Wrap(
                    spacing: TpSpacing.s8,
                    runSpacing: TpSpacing.s6,
                    children: <Widget>[
                      TpButton(
                        label: l10n.diagnosticsCopyError,
                        icon: TpIcons.copy,
                        compact: true,
                        onPressed: () => _copyError(errorDisplay),
                      ),
                      TpButton(
                        label: l10n.diagnosticsRetry,
                        icon: TpIcons.refresh,
                        compact: true,
                        enabled: !_running,
                        onPressed: _runAndRefreshBar,
                      ),
                      if (configStatus.needsScriptFile)
                        TpButton(
                          label: l10n.actionRelocate,
                          icon: TpIcons.folder,
                          compact: true,
                          onPressed: _chooseScriptFile,
                        )
                      else if (item.type == PinItemType.lua &&
                          item.luaPath.trim().isNotEmpty)
                        TpButton(
                          label: l10n.actionOpenScript,
                          icon: TpIcons.externalLink,
                          compact: true,
                          onPressed: () => openScriptWithDefaultApp(
                            context,
                            item.luaPath.trim(),
                          ),
                        ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  static String _clock(DateTime t) {
    String two(int v) => v.toString().padLeft(2, '0');
    return '${two(t.hour)}:${two(t.minute)}:${two(t.second)}';
  }

  // -- Tab 1: Setup ---------------------------------------------------------

  Widget _setupTab(BuildContext context, PinItem item) {
    final AppLocalizations l10n = context.l10n;
    final LuaHeader? header = _header;
    final int scriptRefreshMs =
        item.type == PinItemType.lua ? (header?.refreshMs ?? 0) : 0;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        // Compact Type switcher.
        TpSettingsCard(
          title: l10n.detailType,
          trailing: TpSegmentedControl<int>(
            value: item.type,
            segments: <TpSelectItem<int>>[
              TpSelectItem<int>(
                value: PinItemType.lua,
                label: l10n.editTypeLua,
              ),
              TpSelectItem<int>(
                value: PinItemType.url,
                label: l10n.editTypeUrl,
              ),
            ],
            onChanged: (int next) {
              if (next == item.type) return;
              _edit((PinItem i) => i.type = next);
              _loadHeader();
            },
          ),
        ),
        const SizedBox(height: TpSpacing.s12),

        // Unified Data Source section.
        if (item.type == PinItemType.lua) ...<Widget>[
          _FieldPanel(
            child: TpFieldShell(
              label: l10n.detailScriptFile,
              child: Row(
                children: <Widget>[
                  Expanded(
                    child: TpTextField(
                      controller: _pathController,
                      hint: 'scripts/example.lua',
                      onChanged: (String v) {
                        _edit((PinItem i) => i.luaPath = v);
                        if (v.trim().endsWith('.lua')) _loadHeader();
                      },
                      onSubmitted: (String v) {
                        _edit((PinItem i) => i.luaPath = v);
                        _loadHeader();
                      },
                    ),
                  ),
                  const SizedBox(width: TpSpacing.s8),
                  TpButton(
                    label: l10n.actionChooseFile,
                    icon: TpIcons.folder,
                    compact: true,
                    onPressed: _chooseScriptFile,
                  ),
                  const SizedBox(width: TpSpacing.s4),
                  ScriptOpenSplitButton(
                    path: item.luaPath.trim(),
                    compact: true,
                    showLabel: false,
                  ),
                ],
              ),
            ),
          ),
          ..._paramsBlock(context, item),
        ] else ...<Widget>[
          _FieldPanel(
            child: TpTextField(
              key: ValueKey<String>('url-${widget.index}'),
              label: l10n.detailAddress,
              initialValue: item.url,
              hint: 'https://api.example.com/status',
              onChanged: (String v) => _edit((PinItem i) => i.url = v),
              onSubmitted: (_) => _runAndRefreshBar(),
            ),
          ),
          const SizedBox(height: TpSpacing.s8),
          TpSettingsExpander(
            title: l10n.detailHeaders,
            initiallyExpanded: item.reqHeaders.trim().isNotEmpty,
            children: <Widget>[
              TpHeaderListEditor(
                entries: decodeHeaders(item.reqHeaders)
                    .map((HeaderPair p) =>
                        TpHeaderEntry(name: p.name, value: p.value))
                    .toList(growable: true),
                onChanged: (List<TpHeaderEntry> next) => _edit(
                  (PinItem i) => i.reqHeaders = encodeHeaders(
                    next
                        .map((TpHeaderEntry e) =>
                            HeaderPair(name: e.name, value: e.value))
                        .toList(growable: false),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: TpSpacing.s8),
          TpSettingsExpander(
            title: l10n.detailExpression,
            initiallyExpanded: item.fieldExpr.trim().isNotEmpty,
            children: <Widget>[
              TpExpressionEditor(
                value: item.fieldExpr,
                availablePaths: _pathSuggestions(item.fieldExpr),
                onChanged: (String v) => _edit((PinItem i) => i.fieldExpr = v),
              ),
            ],
          ),
        ],

        // Refresh interval + optional script @refresh quick-apply chip.
        const SizedBox(height: TpSpacing.s12),
        _FieldPanel(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              TpIntervalField(
                label: l10n.detailInterval,
                value: Duration(
                  milliseconds: item.intervalMs > 0 ? item.intervalMs : 5000,
                ),
                onChanged: (Duration d) =>
                    _edit((PinItem i) => i.intervalMs = d.inMilliseconds),
              ),
              if (scriptRefreshMs > 0) ...<Widget>[
                const SizedBox(height: TpSpacing.s8),
                Align(
                  alignment: Alignment.centerLeft,
                  child: TpButton(
                    label: l10n.scriptDefaultRefresh(
                      _formatRefreshSeconds(scriptRefreshMs),
                    ),
                    icon: TpIcons.clock,
                    variant: TpButtonVariant.text,
                    compact: true,
                    onPressed: () =>
                        _edit((PinItem i) => i.intervalMs = scriptRefreshMs),
                  ),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }

  static String _formatRefreshSeconds(int ms) {
    final double seconds = ms / 1000.0;
    if (ms % 1000 == 0) return (ms ~/ 1000).toString();
    return seconds.toStringAsFixed(1);
  }

  static List<String> _pathSuggestions(String current) {
    final List<String> seen = <String>[];
    for (final RegExpMatch m
        in RegExp(r'\$\.[A-Za-z_][A-Za-z0-9_.]*').allMatches(current)) {
      final String s = m.group(0)!;
      if (!seen.contains(s)) seen.add(s);
    }
    return seen;
  }

  List<Widget> _paramsBlock(BuildContext context, PinItem item) {
    final LuaHeader? header = _header;
    if (header == null) return const <Widget>[];
    final AppLocalizations l10n = context.l10n;

    final String? headerError = _headerError;
    if (headerError != null) {
      return <Widget>[
        const SizedBox(height: TpSpacing.s12),
        TpInfoBar(
          kind: TpStateKind.caution,
          title: l10n.detailParamsError,
          message: headerError,
          actions: <Widget>[
            TpButton(
              label: l10n.detailRetry,
              icon: TpIcons.refresh,
              compact: true,
              onPressed: _loadHeader,
            ),
          ],
        ),
      ];
    }

    final ResolvedParams resolved = mergeParams(
      declarations: header.params,
      stored: item.params,
    );
    if (resolved.declared.isEmpty) return const <Widget>[];

    return <Widget>[
      TpSettingsSection(
        title: l10n.detailSectionParams,
        children: <Widget>[
          for (final ResolvedParam p in resolved.declared)
            _FieldPanel(
              child: TpParamField(
                param: TpParamValue(
                  decl: TpParamDecl(
                    key: p.key,
                    type: TpParamType.fromWire(p.type),
                    label: p.displayLabel,
                  ),
                  value: p.value,
                ),
                onChanged: (String v) {
                  _setParam(resolved, p.key, v);
                  _scheduleParamRun();
                },
              ),
            ),
        ],
      ),
    ];
  }

  void _setParam(ResolvedParams resolved, String key, String value) {
    final List<ResolvedParam> next = resolved.all
        .map((ResolvedParam p) => p.key == key ? p.withValue(value) : p)
        .toList(growable: false);
    _edit(
      (PinItem i) => i.params = next
          .map(
            (ResolvedParam p) => ParamEntry(
              key: p.key,
              value: p.value,
              label: p.label,
            ),
          )
          .toList(growable: true),
    );
  }

  // -- Tab 2: Display & Click -----------------------------------------------

  Widget _displayClickTab(
    BuildContext context,
    TaskPinConfig config,
    PinItem item,
  ) {
    final AppLocalizations l10n = context.l10n;
    final TaskPinTheme theme = TaskPinTheme.of(context);

    final bool customWidth = item.barWidth > 0;
    final bool customBg = !ConfigColor.isUseGlobal(item.barBgColor);
    final bool customPos = item.barX >= 0 || item.barY >= 0;
    final bool customPopup =
        item.dlgW > 0 || item.dlgH > 0 || item.dlgX >= 0 || item.dlgY >= 0;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        // Strip Width (Auto <-> 0).
        TpSettingsCard(
          title: l10n.detailWidth,
          trailing: TpSegmentedControl<bool>(
            value: customWidth,
            segments: <TpSelectItem<bool>>[
              TpSelectItem<bool>(value: false, label: l10n.widthAuto),
              TpSelectItem<bool>(value: true, label: l10n.positionCustom),
            ],
            onChanged: (bool custom) {
              _edit(
                (PinItem i) => i.barWidth =
                    custom ? (config.width > 0 ? config.width : 240) : 0,
              );
            },
          ),
        ),
        if (customWidth) ...<Widget>[
          const SizedBox(height: TpSpacing.s4),
          _FieldPanel(
            child: TpNumberField(
              key: ValueKey<String>('w-${widget.index}-$customWidth'),
              value: item.barWidth,
              min: 50,
              max: 800,
              suffix: 'px',
              onChanged: (num? v) =>
                  _edit((PinItem i) => i.barWidth = (v?.round() ?? 240).clamp(50, 800)),
            ),
          ),
        ],

        const SizedBox(height: TpSpacing.s12),

        // Strip Background (Follow taskbar <-> FFFFFFFF).
        TpSettingsCard(
          title: l10n.detailBackground,
          trailing: TpSegmentedControl<bool>(
            value: customBg,
            segments: <TpSelectItem<bool>>[
              TpSelectItem<bool>(
                value: false,
                label: l10n.backgroundFollowTaskbar,
              ),
              TpSelectItem<bool>(
                value: true,
                label: l10n.backgroundCustom,
              ),
            ],
            onChanged: (bool custom) {
              _edit(
                (PinItem i) => i.barBgColor = custom
                    ? ConfigColorField.wireFromColor(const Color(0xFF1F2329))
                    : kColorUseGlobal,
              );
            },
          ),
        ),
        if (customBg) ...<Widget>[
          const SizedBox(height: TpSpacing.s4),
          _FieldPanel(
            child: ConfigColorField(
              wireValue: item.barBgColor,
              allowInherit: false,
              onChanged: (String v) => _edit((PinItem i) => i.barBgColor = v),
            ),
          ),
        ],

        const SizedBox(height: TpSpacing.s12),

        // Strip Position (Auto-tile <-> barX = -1, barY = -1).
        TpSettingsCard(
          title: '${l10n.detailPosX} / ${l10n.detailPosY}',
          trailing: TpSegmentedControl<bool>(
            value: customPos,
            segments: <TpSelectItem<bool>>[
              TpSelectItem<bool>(value: false, label: l10n.positionAutoTile),
              TpSelectItem<bool>(value: true, label: l10n.positionCustom),
            ],
            onChanged: (bool custom) {
              _edit((PinItem i) {
                if (custom) {
                  i.barX = i.barX >= 0 ? i.barX : 0;
                  i.barY = i.barY >= 0 ? i.barY : 0;
                } else {
                  i.barX = -1;
                  i.barY = -1;
                }
              });
            },
          ),
        ),
        if (customPos) ...<Widget>[
          const SizedBox(height: TpSpacing.s4),
          _FieldPanel(
            child: Row(
              children: <Widget>[
                Expanded(
                  child: TpNumberField(
                    key: ValueKey<String>('x-${widget.index}-$customPos'),
                    value: item.barX < 0 ? 0 : item.barX,
                    label: l10n.detailPosX,
                    min: 0,
                    suffix: 'px',
                    onChanged: (num? v) =>
                        _edit((PinItem i) => i.barX = v?.round() ?? 0),
                  ),
                ),
                const SizedBox(width: TpSpacing.s12),
                Expanded(
                  child: TpNumberField(
                    key: ValueKey<String>('y-${widget.index}-$customPos'),
                    value: item.barY < 0 ? 0 : item.barY,
                    label: l10n.detailPosY,
                    min: 0,
                    suffix: 'px',
                    onChanged: (num? v) =>
                        _edit((PinItem i) => i.barY = v?.round() ?? 0),
                  ),
                ),
              ],
            ),
          ),
        ],

        const SizedBox(height: TpSpacing.s16),

        // Click behavior: honest per item type.
        if (item.type == PinItemType.lua) ...<Widget>[
          TpSurface(
            level: TpSurfaceLevel.inset,
            radius: TpRadius.control,
            padding: const EdgeInsets.symmetric(
              horizontal: TpSpacing.s12,
              vertical: TpSpacing.s12,
            ),
            child: Row(
              children: <Widget>[
                Icon(TpIcons.info, size: 15, color: theme.text.secondary),
                const SizedBox(width: TpSpacing.s8),
                Expanded(
                  child: Text(
                    l10n.luaClickManagedByScript,
                    style: TpTypography.caption
                        .toTextStyle()
                        .copyWith(color: theme.text.secondary),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: TpSpacing.s12),
          TpSettingsCard(
            title: l10n.popupSizePosition,
            trailing: TpSegmentedControl<bool>(
              value: customPopup,
              segments: <TpSelectItem<bool>>[
                TpSelectItem<bool>(value: false, label: l10n.widthAuto),
                TpSelectItem<bool>(value: true, label: l10n.positionCustom),
              ],
              onChanged: (bool custom) {
                _edit((PinItem i) {
                  if (custom) {
                    i.dlgW = i.dlgW > 0 ? i.dlgW : 360;
                    i.dlgH = i.dlgH > 0 ? i.dlgH : 260;
                  } else {
                    i.dlgX = -1;
                    i.dlgY = -1;
                    i.dlgW = 0;
                    i.dlgH = 0;
                  }
                });
              },
            ),
          ),
          if (customPopup) ...<Widget>[
            const SizedBox(height: TpSpacing.s4),
            _FieldPanel(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  Row(
                    children: <Widget>[
                      Expanded(
                        child: TpNumberField(
                          value: item.dlgW,
                          label: l10n.detailDialogW,
                          min: 0,
                          suffix: 'px',
                          onChanged: (num? v) =>
                              _edit((PinItem i) => i.dlgW = v?.round() ?? 0),
                        ),
                      ),
                      const SizedBox(width: TpSpacing.s12),
                      Expanded(
                        child: TpNumberField(
                          value: item.dlgH,
                          label: l10n.detailDialogH,
                          min: 0,
                          suffix: 'px',
                          onChanged: (num? v) =>
                              _edit((PinItem i) => i.dlgH = v?.round() ?? 0),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: TpSpacing.s12),
                  Row(
                    children: <Widget>[
                      Expanded(
                        child: TpNumberField(
                          value: item.dlgX < 0 ? null : item.dlgX,
                          label: l10n.detailDialogX,
                          min: 0,
                          suffix: 'px',
                          onChanged: (num? v) =>
                              _edit((PinItem i) => i.dlgX = v?.round() ?? -1),
                        ),
                      ),
                      const SizedBox(width: TpSpacing.s12),
                      Expanded(
                        child: TpNumberField(
                          value: item.dlgY < 0 ? null : item.dlgY,
                          label: l10n.detailDialogY,
                          min: 0,
                          suffix: 'px',
                          onChanged: (num? v) =>
                              _edit((PinItem i) => i.dlgY = v?.round() ?? -1),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ] else ...<Widget>[
          TpSettingsCard(
            title: l10n.detailClickTitle,
            trailing: TpSegmentedControl<ClickMode>(
              value: _clickMode == ClickMode.popup
                  ? ClickMode.none
                  : _clickMode,
              segments: <TpSelectItem<ClickMode>>[
                TpSelectItem<ClickMode>(
                  value: ClickMode.none,
                  label: l10n.detailClickNone,
                ),
                TpSelectItem<ClickMode>(
                  value: ClickMode.link,
                  label: l10n.detailClickLink,
                ),
              ],
              onChanged: (ClickMode m) {
                setState(() => _clickMode = m);
                _edit((PinItem i) => i.clickEnabled = m == ClickMode.link);
              },
            ),
          ),
          if (_clickMode == ClickMode.link) ...<Widget>[
            const SizedBox(height: TpSpacing.s4),
            _FieldPanel(
              child: TpTextField(
                key: ValueKey<String>('click-url-${widget.index}'),
                label: l10n.detailClickUrl,
                initialValue: item.clickUrl,
                hint: 'https://example.com',
                onChanged: (String v) => _edit((PinItem i) => i.clickUrl = v),
              ),
            ),
          ],
        ],

        const SizedBox(height: TpSpacing.s24),
        Align(
          alignment: Alignment.centerLeft,
          child: TpButton(
            label: l10n.detailDeleteTitle,
            icon: TpIcons.delete,
            compact: true,
            onPressed: () => _confirmDelete(item),
          ),
        ),
      ],
    );
  }
}

/// Status badge in the sticky inspector header.
class _StatusPill extends StatelessWidget {
  const _StatusPill({required this.state});

  final SignalRuntimeState state;

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = context.l10n;
    final TaskPinTheme theme = TaskPinTheme.of(context);

    final (Color color, String label, bool filled) = switch (state) {
      SignalRuntimeState.running => (theme.status.success, l10n.statusRunning, true),
      SignalRuntimeState.loading => (theme.accent.text, l10n.statusLoading, true),
      SignalRuntimeState.stale => (theme.status.caution, l10n.statusStale, true),
      SignalRuntimeState.error => (theme.status.critical, l10n.statusError, true),
      SignalRuntimeState.unpinned => (theme.text.tertiary, l10n.statusNotPinned, false),
    };

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        Container(
          width: 6,
          height: 6,
          decoration: BoxDecoration(
            color: filled ? color : Colors.transparent,
            shape: BoxShape.circle,
            border: filled ? null : Border.all(color: color),
          ),
        ),
        const SizedBox(width: TpSpacing.s6),
        Text(
          label,
          style: TpTypography.caption.toTextStyle().copyWith(color: color),
        ),
      ],
    );
  }
}

/// A hairline panel around one form control.
class _FieldPanel extends StatelessWidget {
  const _FieldPanel({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final TaskPinTheme theme = TaskPinTheme.of(context);
    return Container(
      padding: const EdgeInsets.all(TpSpacing.s12),
      decoration: BoxDecoration(
        color: theme.bg.card,
        borderRadius: TpRadius.card,
        border: Border.all(color: theme.stroke.card),
      ),
      child: child,
    );
  }
}
