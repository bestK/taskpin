// Derived status for one signal.
//
// Models both config-level readiness (missing/unset script, unset URL) and
// live 5-state runtime status (running, loading, stale, error, unpinned).
//
// Pure Dart (`dart:io` only) so the classification rules are unit-testable
// without a Flutter SDK.

import 'dart:io';

import '../../../../core/config/config_schema.dart';

/// Why a project is in the state it is in. The UI maps it to text so the dot is
/// never the only carrier of meaning.
enum SignalStatusReason {
  /// A Lua item whose script file does not exist on disk.
  scriptMissing,

  /// A Lua item whose `lua_path` is empty.
  scriptUnset,

  /// A URL item with no URL.
  urlUnset,

  /// Configured and pinned: it should be on the taskbar.
  pinned,

  /// Configured but not pinned.
  notPinned,
}

/// The derived status of one item.
class SignalStatus {
  const SignalStatus({
    required this.kind,
    required this.reason,
    this.detail,
  });

  /// The design system's state vocabulary. `neutral` means "nothing is wrong,
  /// and nothing is claimed".
  final TpStateKindLike kind;

  final SignalStatusReason reason;

  /// Extra detail, e.g. the missing path. Null when the reason says it all.
  final String? detail;

  /// Whether the item can plausibly run.
  bool get isRunnable =>
      reason != SignalStatusReason.scriptMissing &&
      reason != SignalStatusReason.scriptUnset &&
      reason != SignalStatusReason.urlUnset;

  /// Whether the issue is a missing or unset local Lua script file (the ONLY
  /// case where "Relocate script" makes sense).
  bool get needsScriptFile =>
      reason == SignalStatusReason.scriptMissing ||
      reason == SignalStatusReason.scriptUnset;

  /// Classify [item].
  ///
  /// [pathExists] is injectable so tests need no filesystem.
  static SignalStatus of(
    PinItem item, {
    bool Function(String path)? pathExists,
  }) {
    final bool Function(String) exists = pathExists ?? _fileExists;

    if (item.type == PinItemType.lua) {
      final String path = item.luaPath.trim();
      if (path.isEmpty) {
        return const SignalStatus(
          kind: TpStateKindLike.danger,
          reason: SignalStatusReason.scriptUnset,
        );
      }
      if (!exists(path)) {
        return SignalStatus(
          kind: TpStateKindLike.danger,
          reason: SignalStatusReason.scriptMissing,
          detail: path,
        );
      }
    } else if (item.url.trim().isEmpty) {
      return const SignalStatus(
        kind: TpStateKindLike.danger,
        reason: SignalStatusReason.urlUnset,
      );
    }

    return item.pinned
        ? const SignalStatus(
            kind: TpStateKindLike.success,
            reason: SignalStatusReason.pinned,
          )
        : const SignalStatus(
            kind: TpStateKindLike.neutral,
            reason: SignalStatusReason.notPinned,
          );
  }

  static bool _fileExists(String path) {
    try {
      return File(path).existsSync();
    } catch (_) {
      // A malformed path (illegal characters, a reserved device name) throws
      // rather than returning false. Treat it as missing.
      return false;
    }
  }
}

/// Live 5-state runtime classification for workbench rows, inspector header,
/// and taskbar preview segments.
enum SignalRuntimeState {
  /// Pinned, runnable, no error, and recently updated (or awaiting first tick).
  running,

  /// A refresh is currently in flight.
  loading,

  /// Pinned, no error, but `age > max(2 * interval, 10 s)`.
  stale,

  /// Missing/unset config source OR a runtime Lua/HTTP error.
  error,

  /// Runnable but not pinned to the taskbar.
  unpinned,
}

/// Minimum staleness window in milliseconds (10 s) so short-interval items do
/// not flicker stale during normal timer jitter.
const int kMinStaleWindowMs = 10000;

/// Returns true when a pinned item's last update is older than
/// `max(2 * intervalMs, 10s)`.
bool isSnapshotStale(
  PinItem item,
  DateTime? updatedAt, {
  DateTime? now,
}) {
  if (!item.pinned || updatedAt == null) return false;
  final int intervalMs = item.intervalMs > 0 ? item.intervalMs : 5000;
  final int thresholdMs =
      intervalMs * 2 > kMinStaleWindowMs ? intervalMs * 2 : kMinStaleWindowMs;
  final DateTime clock = now ?? DateTime.now();
  return clock.difference(updatedAt).inMilliseconds > thresholdMs;
}

/// Resolves the live 5-state classification for [item].
SignalRuntimeState resolveSignalRuntimeState({
  required PinItem item,
  required SignalStatus configStatus,
  required bool isRefreshing,
  required DateTime? updatedAt,
  required String? runtimeError,
  DateTime? now,
}) {
  if (!configStatus.isRunnable) return SignalRuntimeState.error;
  final bool hasRunError =
      item.pinned && runtimeError != null && runtimeError.trim().isNotEmpty;
  if (hasRunError) return SignalRuntimeState.error;
  if (!item.pinned) return SignalRuntimeState.unpinned;
  if (isRefreshing) return SignalRuntimeState.loading;
  if (isSnapshotStale(item, updatedAt, now: now)) {
    return SignalRuntimeState.stale;
  }
  return SignalRuntimeState.running;
}

/// A local mirror of `TpStateKind`, so this file does not import
/// `package:flutter` (and stays unit-testable without the Flutter SDK).
enum TpStateKindLike { success, warning, danger, info, neutral }
