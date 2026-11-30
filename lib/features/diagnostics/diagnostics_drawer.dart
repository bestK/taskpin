// Live Diagnostics Drawer — slide-over inspector for engine status, runtime
// errors, missing scripts, stale strips, log level, and config folder access.
//
// Replaces the dead `/diagnostics` PlaceholderPage. Toggled from the navigation
// rail footer, error badges, `Ctrl+J`, or Settings.

import 'dart:async' show unawaited;
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show Clipboard, ClipboardData;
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
import '../../core/script/script_file_picker.dart';
import '../signals/widgets/item_labels.dart';
import '../signals/widgets/item_status.dart';

/// Threshold above which a pinned bar with no recent update is classified stale.
Duration staleThresholdFor(PinItem item) {
  final int ms = math.max(item.intervalMs * 2, 10000);
  return Duration(milliseconds: ms);
}

/// One diagnostic issue discovered for a configured item.
class _DiagnosticEntry {
  const _DiagnosticEntry({
    required this.index,
    required this.item,
    required this.status,
    required this.snapshot,
    required this.kind,
    required this.message,
    required this.canRelocate,
    required this.canRetry,
  });

  final int index;
  final PinItem item;
  final SignalStatus status;
  final BarSnapshot? snapshot;
  final TpStateKind kind;
  final String message;
  final bool canRelocate;
  final bool canRetry;
}

/// Slide-over right diagnostics panel rendered over the shell workspace.
class DiagnosticsDrawer extends ConsumerWidget {
  const DiagnosticsDrawer({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final TaskPinTheme theme = TaskPinTheme.of(context);
    final AppLocalizations l10n = context.l10n;
    final TaskPinConfig config = ref.watch(configProvider);
    final BarState barState = ref.watch(barControllerProvider);
    final String baseDir = _baseDir(ref);

    final List<_DiagnosticEntry> entries = _collectEntries(
      config: config,
      bars: barState.bars,
      baseDir: baseDir,
      l10n: l10n,
    );

    void close() {
      ref.read(diagnosticsDrawerOpenProvider.notifier).state = false;
    }

    return LayoutBuilder(
      builder: (BuildContext context, BoxConstraints constraints) {
        final double drawerWidth =
            math.min(400.0, math.max(300.0, constraints.maxWidth - 32.0));

        return Stack(
          fit: StackFit.expand,
          children: <Widget>[
            GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: close,
              child: ColoredBox(color: theme.smoke),
            ),
            Align(
              alignment: Alignment.centerRight,
              child: Container(
                width: drawerWidth,
                decoration: BoxDecoration(
                  color: theme.bg.flyout,
                  border: Border(left: BorderSide(color: theme.stroke.card)),
                  boxShadow: theme.shadowDialog,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: <Widget>[
                    _DrawerHeader(
                      engineReady: barState.engineReady,
                      onClose: close,
                    ),
                    const TpDivider(),
                    if (barState.lastError != null &&
                        barState.lastError!.trim().isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.fromLTRB(
                          TpSpacing.s16,
                          TpSpacing.s12,
                          TpSpacing.s16,
                          0,
                        ),
                        child: TpInfoBar(
                          kind: TpStateKind.critical,
                          message: barState.lastError!,
                        ),
                      ),
                    Expanded(
                      child: entries.isEmpty
                          ? Center(
                              child: Padding(
                                padding: const EdgeInsets.all(TpSpacing.s24),
                                child: TpEmptyState(
                                  title: l10n.diagnosticsEmpty,
                                  icon: TpIcons.success,
                                ),
                              ),
                            )
                          : ListView.separated(
                              padding: const EdgeInsets.all(TpSpacing.s16),
                              itemCount: entries.length,
                              separatorBuilder:
                                  (BuildContext context, int index) =>
                                      const SizedBox(height: TpSpacing.s12),
                              itemBuilder: (BuildContext context, int i) =>
                                  _DiagnosticCard(
                                entry: entries[i],
                                baseDir: baseDir,
                                onOpenItem: () {
                                  close();
                                  context.go(
                                    AppRoutes.signalDetail(entries[i].index),
                                  );
                                },
                              ),
                            ),
                    ),
                    const TpDivider(),
                    _DrawerFooter(
                      logLevel: config.logLevel,
                      baseDir: baseDir,
                    ),
                  ],
                ),
              ),
            ),
          ],
        );
      },
    );
  }

  static List<_DiagnosticEntry> _collectEntries({
    required TaskPinConfig config,
    required Map<int, BarSnapshot> bars,
    required String baseDir,
    required AppLocalizations l10n,
  }) {
    final DateTime now = DateTime.now();
    final List<_DiagnosticEntry> out = <_DiagnosticEntry>[];

    for (int i = 0; i < config.items.length; i++) {
      final PinItem item = config.items[i];
      final SignalStatus status = SignalStatus.of(
        item,
        pathExists: (String p) {
          try {
            return File(resolveScriptPath(p, baseDir)).existsSync();
          } on Object {
            return false;
          }
        },
      );
      final BarSnapshot? snapshot = bars[i];
      final String? configProblem = itemConfigProblem(status, l10n);
      final String? runtimeError =
          snapshot?.error != null && snapshot!.error!.trim().isNotEmpty
              ? snapshot.error!.trim()
              : null;

      if (configProblem != null) {
        final bool missingOrUnsetScript =
            status.reason == SignalStatusReason.scriptMissing ||
            status.reason == SignalStatusReason.scriptUnset;
        final String detail = status.detail != null && status.detail!.isNotEmpty
            ? '$configProblem\n${status.detail}'
            : configProblem;
        out.add(
          _DiagnosticEntry(
            index: i,
            item: item,
            status: status,
            snapshot: snapshot,
            kind: TpStateKind.critical,
            message: detail,
            canRelocate: missingOrUnsetScript,
            canRetry: false,
          ),
        );
        continue;
      }

      if (runtimeError != null) {
        out.add(
          _DiagnosticEntry(
            index: i,
            item: item,
            status: status,
            snapshot: snapshot,
            kind: TpStateKind.critical,
            message: runtimeError,
            canRelocate: false,
            canRetry: item.pinned,
          ),
        );
        continue;
      }

      final DateTime? updatedAt = snapshot?.updatedAt;
      if (item.pinned &&
          updatedAt != null &&
          now.difference(updatedAt) > staleThresholdFor(item)) {
        out.add(
          _DiagnosticEntry(
            index: i,
            item: item,
            status: status,
            snapshot: snapshot,
            kind: TpStateKind.caution,
            message: l10n.statusStale,
            canRelocate: false,
            canRetry: true,
          ),
        );
      }
    }

    return out;
  }

  static String _baseDir(WidgetRef ref) {
    try {
      return ref.read(configRepositoryProvider).paths.baseDir;
    } on Object {
      return '';
    }
  }
}

class _DrawerHeader extends StatelessWidget {
  const _DrawerHeader({
    required this.engineReady,
    required this.onClose,
  });

  final bool engineReady;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    final TaskPinTheme theme = TaskPinTheme.of(context);
    final AppLocalizations l10n = context.l10n;

    return Container(
      height: 48,
      padding: const EdgeInsets.symmetric(horizontal: TpSpacing.s16),
      child: Row(
        children: <Widget>[
          Icon(TpIcons.diagnostics, size: 16, color: theme.accent.text),
          const SizedBox(width: TpSpacing.s8),
          TpText(l10n.diagnosticsTitle, style: TpTypography.subtitle),
          const SizedBox(width: TpSpacing.s12),
          TpStatusPill(
            label: engineReady
                ? l10n.diagnosticsEngineReady
                : l10n.diagnosticsEngineStarting,
            kind: engineReady ? TpStateKind.success : TpStateKind.caution,
          ),
          const Spacer(),
          TpButton(
            label: l10n.editCancel,
            icon: TpIcons.close,
            variant: TpButtonVariant.icon,
            compact: true,
            onPressed: onClose,
          ),
        ],
      ),
    );
  }
}

class _DiagnosticCard extends ConsumerWidget {
  const _DiagnosticCard({
    required this.entry,
    required this.baseDir,
    required this.onOpenItem,
  });

  final _DiagnosticEntry entry;
  final String baseDir;
  final VoidCallback onOpenItem;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final TaskPinTheme theme = TaskPinTheme.of(context);
    final AppLocalizations l10n = context.l10n;
    final String name = itemDisplayName(entry.item, entry.index, l10n);
    final DateTime? updatedAt = entry.snapshot?.updatedAt;

    return TpSurface(
      level: TpSurfaceLevel.card,
      radius: TpRadius.card,
      padding: const EdgeInsets.all(TpSpacing.s12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Row(
            children: <Widget>[
              TpStatusDot(kind: entry.kind),
              const SizedBox(width: TpSpacing.s8),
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
              if (updatedAt != null) ...<Widget>[
                const SizedBox(width: TpSpacing.s8),
                TpRelativeTime(timestamp: updatedAt),
              ],
              const SizedBox(width: TpSpacing.s4),
              TpButton(
                label: l10n.actionOpen,
                icon: TpIcons.externalLink,
                variant: TpButtonVariant.icon,
                compact: true,
                onPressed: onOpenItem,
              ),
            ],
          ),
          const SizedBox(height: TpSpacing.s8),
          Container(
            padding: const EdgeInsets.all(TpSpacing.s8),
            decoration: BoxDecoration(
              color: theme.bg.cardSecondary,
              borderRadius: TpRadius.control,
              border: Border.all(color: theme.stroke.divider),
            ),
            child: SelectableText(
              entry.message,
              style: TpTypography.mono.toTextStyle().copyWith(
                    color: theme.stateColor(entry.kind),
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
                onPressed: () {
                  unawaited(Clipboard.setData(ClipboardData(text: entry.message)));
                  TpToastHost.show(
                    context,
                    TpToast(
                      message: l10n.diagnosticsCopied,
                      kind: TpStateKind.info,
                    ),
                  );
                },
              ),
              if (entry.canRetry)
                TpButton(
                  label: l10n.diagnosticsRetry,
                  icon: TpIcons.refresh,
                  compact: true,
                  onPressed: () => unawaited(
                    ref
                        .read(barControllerProvider.notifier)
                        .refreshItem(entry.index),
                  ),
                ),
              if (entry.canRelocate)
                TpButton(
                  label: l10n.actionRelocate,
                  icon: TpIcons.folder,
                  compact: true,
                  onPressed: () => _relocate(context, ref),
                ),
            ],
          ),
        ],
      ),
    );
  }

  Future<void> _relocate(BuildContext context, WidgetRef ref) async {
    final String? picked = await pickLuaScriptFile(
      currentPath: entry.item.luaPath,
      baseDir: baseDir,
    );
    if (picked == null) return;
    ref.read(configProvider.notifier).editItem(entry.index, (PinItem i) {
      i.luaPath = picked;
    });
  }
}

class _DrawerFooter extends ConsumerWidget {
  const _DrawerFooter({
    required this.logLevel,
    required this.baseDir,
  });

  final int logLevel;
  final String baseDir;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final TaskPinTheme theme = TaskPinTheme.of(context);
    final AppLocalizations l10n = context.l10n;

    return Container(
      color: theme.bg.card,
      padding: const EdgeInsets.all(TpSpacing.s12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Row(
            children: <Widget>[
              TpText(
                l10n.settingsLogLevelTitle,
                style: TpTypography.caption,
                role: TpTextRole.secondary,
              ),
              const Spacer(),
              TpSegmentedControl<int>(
                value: logLevel.clamp(0, 3),
                segments: <TpSelectItem<int>>[
                  TpSelectItem<int>(value: 0, label: l10n.settingsLogOff),
                  TpSelectItem<int>(value: 1, label: l10n.settingsLogError),
                  TpSelectItem<int>(value: 2, label: l10n.settingsLogInfo),
                  TpSelectItem<int>(value: 3, label: l10n.settingsLogDebug),
                ],
                onChanged: (int v) => ref
                    .read(configProvider.notifier)
                    .editGlobal((TaskPinConfig c) => c.logLevel = v),
              ),
            ],
          ),
          const SizedBox(height: TpSpacing.s8),
          Row(
            children: <Widget>[
              TpButton(
                label: l10n.diagnosticsRetryAll,
                icon: TpIcons.refresh,
                compact: true,
                onPressed: () => unawaited(
                  ref.read(barControllerProvider.notifier).refreshAll(),
                ),
              ),
              const Spacer(),
              if (baseDir.isNotEmpty)
                TpButton(
                  label: l10n.diagnosticsOpenFolder,
                  icon: TpIcons.folder,
                  compact: true,
                  onPressed: () => _openFolder(baseDir),
                ),
            ],
          ),
        ],
      ),
    );
  }

  static Future<void> _openFolder(String dir) async {
    try {
      if (Platform.isWindows) {
        await Process.start('explorer', <String>[dir]);
      } else if (Platform.isMacOS) {
        await Process.start('open', <String>[dir]);
      } else {
        await Process.start('xdg-open', <String>[dir]);
      }
    } on Object {
      // Ignore launcher failures in headless/test environments.
    }
  }
}
