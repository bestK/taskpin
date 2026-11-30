// Lightweight UI preference persistence stored next to `config.json`.
//
// Kept separate from `config.json` so the C-compatible config schema and its
// byte-exact round-trip tests are untouched. Completely fail-safe: missing
// files, malformed JSON, unwritable directories, and `flutter test` runs all
// degrade cleanly to `ThemeMode.system` without throwing or touching disk.

import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart' show ThemeMode;

/// Filename stored beside `config.json`.
const String kUiPrefsFileName = 'ui_prefs.json';

/// Reads and writes lightweight manager-UI preferences (currently [ThemeMode]).
class UiPrefs {
  const UiPrefs._();

  static bool get _isFlutterTest =>
      Platform.environment['FLUTTER_TEST'] == 'true';

  /// Path to `ui_prefs.json` inside [baseDir].
  static String pathIn(String baseDir) {
    if (baseDir.isEmpty) return '';
    final String sep =
        baseDir.endsWith('/') || baseDir.endsWith('\\') ? '' : Platform.pathSeparator;
    return '$baseDir$sep$kUiPrefsFileName';
  }

  /// Decodes a persisted theme mode name. Unknown values default to
  /// [ThemeMode.system].
  static ThemeMode parseThemeMode(String? raw) => switch (raw) {
        'light' => ThemeMode.light,
        'dark' => ThemeMode.dark,
        _ => ThemeMode.system,
      };

  /// Encodes [mode] as a stable lowercase string.
  static String encodeThemeMode(ThemeMode mode) => switch (mode) {
        ThemeMode.light => 'light',
        ThemeMode.dark => 'dark',
        ThemeMode.system => 'system',
      };

  /// Loads the saved [ThemeMode] from [baseDir], defaulting to
  /// [ThemeMode.system] on any missing file, parse error, or test run.
  static ThemeMode loadThemeMode(
    String baseDir, {
    bool allowInTests = false,
  }) {
    if (baseDir.isEmpty || (_isFlutterTest && !allowInTests)) {
      return ThemeMode.system;
    }
    try {
      final File file = File(pathIn(baseDir));
      if (!file.existsSync()) return ThemeMode.system;
      final Object? decoded = jsonDecode(file.readAsStringSync(encoding: utf8));
      if (decoded is Map<Object?, Object?>) {
        final Object? raw = decoded['themeMode'];
        if (raw is String) return parseThemeMode(raw);
      }
    } on Object {
      // Fail-safe: fall back to system theme.
    }
    return ThemeMode.system;
  }

  /// Persists [mode] to `ui_prefs.json` inside [baseDir].
  ///
  /// Best-effort: never throws, and is a no-op during `flutter test` unless
  /// [allowInTests] is true.
  static Future<void> saveThemeMode(
    String baseDir,
    ThemeMode mode, {
    bool allowInTests = false,
  }) async {
    if (baseDir.isEmpty || (_isFlutterTest && !allowInTests)) {
      return;
    }
    try {
      final String targetPath = pathIn(baseDir);
      final File target = File(targetPath);
      Map<String, dynamic> data = <String, dynamic>{};
      if (target.existsSync()) {
        try {
          final Object? existing =
              jsonDecode(await target.readAsString(encoding: utf8));
          if (existing is Map) {
            data = existing.cast<String, dynamic>();
          }
        } on Object {
          // Overwrite malformed prefs cleanly.
        }
      }
      data['themeMode'] = encodeThemeMode(mode);
      target.parent.createSync(recursive: true);
      final File tmp = File('$targetPath.tmp');
      await tmp.writeAsString(
        const JsonEncoder.withIndent('  ').convert(data),
        encoding: utf8,
        flush: true,
      );
      try {
        await tmp.rename(targetPath);
      } on FileSystemException {
        if (target.existsSync()) {
          await target.delete();
        }
        await tmp.rename(targetPath);
      }
    } on Object {
      // Fail-safe: theme still applies in memory.
    }
  }
}

/// Top-level helper to load the saved [ThemeMode] from [baseDir].
ThemeMode loadSavedThemeMode(String baseDir) => UiPrefs.loadThemeMode(baseDir);

/// Top-level helper to persist [mode] beside `config.json` in [baseDir].
Future<void> saveThemeMode(String baseDir, ThemeMode mode) =>
    UiPrefs.saveThemeMode(baseDir, mode);
