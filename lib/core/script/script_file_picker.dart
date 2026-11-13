// Choosing the Lua file with the OS dialog instead of typing its path.
//
// The picked path is stored absolute. Every consumer (header parse, run,
// "Open", dialog re-run) then agrees on the file without re-resolving a
// relative path, which hand-edited configs can still contain.

import 'dart:io';

import 'package:file_selector/file_selector.dart';

import '../bar/bar_source.dart' show resolveScriptPath;

const XTypeGroup _luaFiles = XTypeGroup(
  label: 'Lua scripts',
  extensions: <String>['lua'],
);

/// Opens the native file dialog filtered to `.lua`.
///
/// Returns the absolute path, or null when the user cancels. The dialog opens
/// at the current script's folder when it still exists, otherwise at [baseDir].
Future<String?> pickLuaScriptFile({
  String? currentPath,
  String? baseDir,
}) async {
  final XFile? picked = await openFile(
    acceptedTypeGroups: const <XTypeGroup>[_luaFiles],
    initialDirectory: _initialDirectory(currentPath, baseDir),
  );
  return picked?.path;
}

String? _initialDirectory(String? currentPath, String? baseDir) {
  final String current = (currentPath ?? '').trim();
  if (current.isNotEmpty && baseDir != null && baseDir.isNotEmpty) {
    try {
      final Directory parent = File(resolveScriptPath(current, baseDir)).parent;
      if (parent.existsSync()) return parent.path;
    } on Object {
      // A malformed stored path should not block the dialog.
    }
  }
  return baseDir != null && baseDir.isNotEmpty ? baseDir : null;
}
