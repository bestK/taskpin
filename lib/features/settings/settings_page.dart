// Compact zero-clutter Settings page.
//
// Four hairline sections: App & Running, Taskbar Defaults (with a live 1:1
// TpBarPreviewStrip), Sources & Data, and Updates & About. Redundant secondary
// descriptions are omitted so labels, controls, units, and the live preview do
// the explaining.

import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show Clipboard, ClipboardData;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:taskpin_design/taskpin_design.dart';

import '../../app/l10n.dart';
import '../../app/shell/app_page.dart';
import '../../core/app/app_providers.dart';
import '../../core/bar/bar_controller.dart';
import '../../core/config/config_providers.dart';
import '../../core/config/config_schema.dart';
import '../../core/update/update_models.dart';
import '../../core/update/update_service.dart';
import '../market/market_providers.dart' show FolderOpener, scriptFolderOpenerProvider;
import '../market/sources_dialog.dart';
import '../signals/widgets/config_color_field.dart';

/// Project page.
const String kGithubUrl = 'https://github.com/bestK/taskpin';

/// Issue tracker.
const String kFeedbackUrl = 'https://github.com/bestK/taskpin/issues';

/// Width of compact number controls.
const double kSettingsControlWidth = 128;

/// Width of colour controls.
const double kSettingsColorWidth = 228;

/// The settings page.
class SettingsPage extends ConsumerStatefulWidget {
  const SettingsPage({super.key});

  @override
  ConsumerState<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends ConsumerState<SettingsPage> {
  bool _checking = false;

  void _edit(void Function(TaskPinConfig c) mutate) =>
      ref.read(configProvider.notifier).editGlobal(mutate);

  Future<void> _checkForUpdates() async {
    final AppLocalizations l10n = context.l10n;
    setState(() => _checking = true);
    final UpdateService service = ref.read(updateServiceProvider);
    final UpdateCheckResult result = await service.checkOnce();
    if (!mounted) return;
    setState(() => _checking = false);

    switch (result.status) {
      case UpdateStatus.checkFailed:
        TpToastHost.show(
          context,
          TpToast(message: l10n.barUpdateFailed, kind: TpStateKind.critical),
        );
      case UpdateStatus.upToDate:
        TpToastHost.show(
          context,
          TpToast(message: l10n.barUpToDate, kind: TpStateKind.success),
        );
      case UpdateStatus.available:
        final bool? yes = await TpConfirmDialog.show(
          context,
          title: l10n.updateAvailableTitle,
          message:
              l10n.barUpdateAvailable.replaceFirst('%s', result.remoteVersion),
          confirmLabel: l10n.updateConfirm,
          cancelLabel: l10n.updateLater,
        );
        if (yes == true) {
          await service.apply(result);
        }
    }
  }

  Future<void> _open(String url) => const PlatformUrlOpener().open(url);

  String _configFilePath() {
    try {
      return ref.read(configRepositoryProvider).paths.configFile;
    } on Object {
      return '';
    }
  }

  String _configDirPath() {
    try {
      return ref.read(configRepositoryProvider).paths.baseDir;
    } on Object {
      return '';
    }
  }

  static bool _isFollowTaskbar(String wire) {
    final String t = wire.trim().toUpperCase();
    return ConfigColor.isUseGlobal(t) || t == '00000000' || t == '0X00000000';
  }

  static Color? _parseColorref(String wire) {
    final int? raw = ConfigColor.tryParse(wire);
    if (raw == null) return null;
    return Color(ConfigColor.colorrefToArgb(raw));
  }

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = context.l10n;
    final TaskPinTheme theme = TaskPinTheme.of(context);
    final TaskPinConfig config = ref.watch(configProvider);
    final ThemeMode mode = ref.watch(persistedThemeModeProvider);
    final bool barsEnabled = ref.watch(barsEnabledProvider);
    final ExitRequester? exitRequest = ref.watch(exitRequestProvider);
    final Brightness taskbarBrightness =
        ref.watch(taskbarBackdropBrightnessProvider);
    final FolderOpener? openFolder = ref.watch(scriptFolderOpenerProvider);
    final String version = ref.watch(appVersionProvider);
    final String configFile = _configFilePath();
    final String configDir = _configDirPath();

    final bool customPos = config.posX >= 0 || config.posY >= 0;
    final bool followTaskbar = _isFollowTaskbar(config.bgColor);
    final Color? customBg =
        followTaskbar ? null : _parseColorref(config.bgColor);
    final Color? defaultFontColor = _parseColorref(config.fontColor);
    final TpTaskbarSurfaceColors backdrop =
        theme.taskbarSurface(taskbarBrightness);

    return AppPage(
      title: l10n.settingsTitle,
      children: <Widget>[
        // ── 1. App & Running ────────────────────────────────────────────────
        TpSettingsSection(
          title: l10n.settingsRunning,
          children: <Widget>[
            TpSettingsCard(
              title: l10n.settingsTheme,
              icon: TpIcons.palette,
              trailing: TpSegmentedControl<ThemeMode>(
                value: mode,
                segments: <TpSelectItem<ThemeMode>>[
                  TpSelectItem<ThemeMode>(
                    value: ThemeMode.system,
                    label: l10n.themeSystem,
                  ),
                  TpSelectItem<ThemeMode>(
                    value: ThemeMode.light,
                    label: l10n.themeLight,
                  ),
                  TpSelectItem<ThemeMode>(
                    value: ThemeMode.dark,
                    label: l10n.themeDark,
                  ),
                ],
                onChanged: (ThemeMode m) =>
                    ref.read(persistedThemeModeProvider.notifier).setMode(m),
              ),
            ),
            TpSettingsCard(
              title: l10n.barsActive,
              icon: TpIcons.signals,
              trailing: TpSwitch(
                value: barsEnabled,
                onChanged: (bool v) =>
                    ref.read(barsEnabledProvider.notifier).state = v,
              ),
            ),
            TpSettingsCard(
              title: l10n.settingsQuitApp,
              description: l10n.settingsHideHint,
              icon: TpIcons.close,
              trailing: TpButton(
                label: l10n.settingsQuitApp,
                compact: true,
                enabled: exitRequest != null,
                onPressed: exitRequest,
              ),
            ),
          ],
        ),

        // ── 2. Taskbar Defaults ─────────────────────────────────────────────
        TpSettingsSection(
          title: l10n.settingsSectionDefaults,
          children: <Widget>[
            _DefaultsPreviewCard(
              backdrop: backdrop,
              taskbarBrightness: taskbarBrightness,
              onBrightnessChanged: (Brightness next) => ref
                  .read(taskbarBackdropBrightnessProvider.notifier)
                  .state = next,
              width: config.width,
              fontSize: config.fontSize,
              fontColor: defaultFontColor,
              backgroundOverride: customBg,
            ),
            TpSettingsCard(
              title: l10n.settingsDefaultWidth,
              trailing: SizedBox(
                width: kSettingsControlWidth,
                child: TpNumberField(
                  value: config.width,
                  min: 50,
                  max: 800,
                  suffix: 'px',
                  onChanged: (num? v) =>
                      _edit((TaskPinConfig c) => c.width = v?.round() ?? 320),
                ),
              ),
            ),
            TpSettingsCard(
              title: l10n.mainColXy,
              trailing: Wrap(
                spacing: TpSpacing.s8,
                runSpacing: TpSpacing.s8,
                crossAxisAlignment: WrapCrossAlignment.center,
                alignment: WrapAlignment.end,
                children: <Widget>[
                  TpSegmentedControl<bool>(
                    value: customPos,
                    segments: <TpSelectItem<bool>>[
                      TpSelectItem<bool>(
                        value: false,
                        label: l10n.positionAutoTile,
                      ),
                      TpSelectItem<bool>(
                        value: true,
                        label: l10n.positionCustom,
                      ),
                    ],
                    onChanged: (bool custom) => _edit((TaskPinConfig c) {
                      if (!custom) {
                        c.posX = -1;
                        c.posY = -1;
                      } else {
                        c.posX = c.posX < 0 ? 0 : c.posX;
                        c.posY = c.posY < 0 ? 0 : c.posY;
                      }
                    }),
                  ),
                  if (customPos) ...<Widget>[
                    SizedBox(
                      width: 108,
                      child: TpNumberField(
                        value: config.posX < 0 ? 0 : config.posX,
                        min: 0,
                        suffix: 'X',
                        onChanged: (num? v) =>
                            _edit((TaskPinConfig c) => c.posX = v?.round() ?? 0),
                      ),
                    ),
                    SizedBox(
                      width: 108,
                      child: TpNumberField(
                        value: config.posY < 0 ? 0 : config.posY,
                        min: 0,
                        suffix: 'Y',
                        onChanged: (num? v) =>
                            _edit((TaskPinConfig c) => c.posY = v?.round() ?? 0),
                      ),
                    ),
                  ],
                ],
              ),
            ),
            TpSettingsCard(
              title: l10n.settingsFontSizeTitle,
              trailing: SizedBox(
                width: kSettingsControlWidth,
                child: TpNumberField(
                  value: config.fontSize,
                  min: 6,
                  max: 32,
                  suffix: 'pt',
                  onChanged: (num? v) =>
                      _edit((TaskPinConfig c) => c.fontSize = v?.round() ?? 9),
                ),
              ),
            ),
            TpSettingsCard(
              title: l10n.settingsFontColorTitle,
              trailing: SizedBox(
                width: kSettingsColorWidth,
                child: ConfigColorField(
                  wireValue: config.fontColor,
                  allowInherit: false,
                  onChanged: (String v) =>
                      _edit((TaskPinConfig c) => c.fontColor = v),
                ),
              ),
            ),
            TpSettingsCard(
              title: l10n.settingsBgColorTitle,
              trailing: Wrap(
                spacing: TpSpacing.s8,
                runSpacing: TpSpacing.s8,
                crossAxisAlignment: WrapCrossAlignment.center,
                alignment: WrapAlignment.end,
                children: <Widget>[
                  TpSegmentedControl<bool>(
                    value: !followTaskbar,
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
                    onChanged: (bool custom) => _edit((TaskPinConfig c) {
                      if (!custom) {
                        c.bgColor = kColorUseGlobal;
                      } else if (_isFollowTaskbar(c.bgColor)) {
                        c.bgColor = ConfigColorField.wireFromColor(
                          backdrop.segment,
                        );
                      }
                    }),
                  ),
                  if (!followTaskbar)
                    SizedBox(
                      width: kSettingsColorWidth,
                      child: ConfigColorField(
                        wireValue: config.bgColor,
                        allowInherit: false,
                        onChanged: (String v) =>
                            _edit((TaskPinConfig c) => c.bgColor = v),
                      ),
                    ),
                ],
              ),
            ),
            TpSettingsCard(
              title: l10n.settingsScrollTitle,
              trailing: TpSwitch(
                value: config.scrollEnabled,
                onChanged: (bool v) =>
                    _edit((TaskPinConfig c) => c.scrollEnabled = v),
              ),
            ),
          ],
        ),

        // ── 3. Sources & Data ───────────────────────────────────────────────
        TpSettingsSection(
          title: l10n.settingsSectionSources,
          children: <Widget>[
            TpSettingsCard(
              title: l10n.settingsSourcesTitle(config.sources.length),
              icon: TpIcons.market,
              trailing: TpButton(
                label: l10n.settingsManageSources,
                compact: true,
                onPressed: () => showMarketSourcesDialog(context),
              ),
            ),
            TpSettingsCard(
              title: l10n.settingsLogLevelTitle,
              icon: TpIcons.diagnostics,
              trailing: Wrap(
                spacing: TpSpacing.s8,
                runSpacing: TpSpacing.s8,
                crossAxisAlignment: WrapCrossAlignment.center,
                alignment: WrapAlignment.end,
                children: <Widget>[
                  TpSegmentedControl<int>(
                    value: config.logLevel.clamp(0, 3),
                    segments: <TpSelectItem<int>>[
                      TpSelectItem<int>(value: 0, label: l10n.settingsLogOff),
                      TpSelectItem<int>(value: 1, label: l10n.settingsLogError),
                      TpSelectItem<int>(value: 2, label: l10n.settingsLogInfo),
                      TpSelectItem<int>(value: 3, label: l10n.settingsLogDebug),
                    ],
                    onChanged: (int v) =>
                        _edit((TaskPinConfig c) => c.logLevel = v),
                  ),
                  TpButton(
                    label: l10n.settingsOpenDiagnostics,
                    compact: true,
                    onPressed: () => ref
                        .read(diagnosticsDrawerOpenProvider.notifier)
                        .state = true,
                  ),
                ],
              ),
            ),
            TpSettingsCard(
              title: l10n.settingsConfigFile,
              icon: TpIcons.folder,
              trailing: Wrap(
                spacing: TpSpacing.s8,
                runSpacing: TpSpacing.s6,
                crossAxisAlignment: WrapCrossAlignment.center,
                alignment: WrapAlignment.end,
                children: <Widget>[
                  if (configFile.isNotEmpty)
                    ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 320),
                      child: SelectableText(
                        configFile,
                        maxLines: 1,
                        style: theme.metricStyle.copyWith(
                          fontSize: 12,
                          color: theme.text.secondary,
                        ),
                      ),
                    ),
                  if (openFolder != null && configDir.isNotEmpty)
                    TpButton(
                      label: l10n.diagnosticsOpenFolder,
                      icon: TpIcons.folder,
                      variant: TpButtonVariant.icon,
                      compact: true,
                      onPressed: () {
                        final String dir = configDir.isNotEmpty
                            ? configDir
                            : File(configFile).parent.path;
                        openFolder(dir).catchError((Object _) {});
                      },
                    ),
                  if (configFile.isNotEmpty)
                    TpButton(
                      label: l10n.settingsCopyPath,
                      icon: TpIcons.copy,
                      variant: TpButtonVariant.icon,
                      compact: true,
                      onPressed: () {
                        Clipboard.setData(ClipboardData(text: configFile));
                        TpToastHost.show(
                          context,
                          TpToast(
                            message: l10n.settingsPathCopied,
                            kind: TpStateKind.success,
                          ),
                        );
                      },
                    ),
                ],
              ),
            ),
          ],
        ),

        // ── 4. Updates & About ──────────────────────────────────────────────
        TpSettingsSection(
          title: l10n.settingsSectionAbout,
          children: <Widget>[
            TpSettingsCard(
              title: l10n.settingsAboutTitle(version),
              icon: TpIcons.info,
              trailing: Wrap(
                spacing: TpSpacing.s8,
                runSpacing: TpSpacing.s8,
                crossAxisAlignment: WrapCrossAlignment.center,
                alignment: WrapAlignment.end,
                children: <Widget>[
                  TpButton(
                    label:
                        _checking ? l10n.settingsChecking : l10n.barCheckUpdate,
                    icon: TpIcons.refresh,
                    compact: true,
                    enabled: !_checking,
                    onPressed: _checkForUpdates,
                  ),
                  TpButton(
                    label: l10n.settingsAboutGithub,
                    icon: TpIcons.externalLink,
                    variant: TpButtonVariant.text,
                    compact: true,
                    onPressed: () => _open(kGithubUrl),
                  ),
                  TpButton(
                    label: l10n.settingsAboutFeedback,
                    icon: TpIcons.externalLink,
                    variant: TpButtonVariant.text,
                    compact: true,
                    onPressed: () => _open(kFeedbackUrl),
                  ),
                ],
              ),
            ),
          ],
        ),
      ],
    );
  }
}

/// Live 1:1 taskbar preview card reflecting global width, font size, font
/// colour, and background colour defaults, with a Dark/Light taskbar backdrop
/// toggle and automatic low-contrast guard.
class _DefaultsPreviewCard extends StatelessWidget {
  const _DefaultsPreviewCard({
    required this.backdrop,
    required this.taskbarBrightness,
    required this.onBrightnessChanged,
    required this.width,
    required this.fontSize,
    required this.fontColor,
    required this.backgroundOverride,
  });

  final TpTaskbarSurfaceColors backdrop;
  final Brightness taskbarBrightness;
  final ValueChanged<Brightness> onBrightnessChanged;
  final int width;
  final int fontSize;
  final Color? fontColor;
  final Color? backgroundOverride;

  @override
  Widget build(BuildContext context) {
    final TaskPinTheme theme = TaskPinTheme.of(context);
    final AppLocalizations l10n = context.l10n;
    final TpBarContent sample = TpBarContent(
      spans: <TpBarSpan>[
        TpBarSpan(text: 'CPU 24%', color: fontColor, fontSize: fontSize),
        TpBarSpan(text: 'MEM 6.4G', color: fontColor, fontSize: fontSize),
      ],
    );
    final double? lowestContrast = tpLowestContentContrast(
      sample,
      backdrop.surface,
      stripBackground: backgroundOverride,
      defaultTextColor: backdrop.defaultText,
    );
    final bool lowContrast = lowestContrast != null &&
        lowestContrast < kTpMinReadableContrast;

    Widget backdropPill(Brightness value, IconData icon, String label) {
      final bool active = taskbarBrightness == value;
      return TpFocusRing(
        radius: TpRadius.segment,
        onTap: () => onBrightnessChanged(value),
        child: Container(
          height: 22,
          padding: const EdgeInsets.symmetric(horizontal: TpSpacing.s8),
          decoration: BoxDecoration(
            color: active ? theme.bg.card : Colors.transparent,
            borderRadius: TpRadius.segment,
            border: Border.all(
              color: active ? theme.stroke.card : Colors.transparent,
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Icon(
                icon,
                size: 12,
                color: active ? theme.text.primary : theme.text.tertiary,
              ),
              const SizedBox(width: TpSpacing.s4),
              Text(
                label,
                style: TpTypography.caption.toTextStyle().copyWith(
                      fontSize: 11,
                      color: active ? theme.text.primary : theme.text.secondary,
                    ),
              ),
            ],
          ),
        ),
      );
    }

    return TpSurface(
      level: TpSurfaceLevel.card,
      radius: TpRadius.card,
      padding: const EdgeInsets.all(TpSpacing.s12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Wrap(
            spacing: TpSpacing.s8,
            runSpacing: TpSpacing.s6,
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: <Widget>[
              Wrap(
                spacing: TpSpacing.s8,
                runSpacing: TpSpacing.s4,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: <Widget>[
                  Text(
                    '${width}px · ${fontSize}pt',
                    style: TpTypography.mono.toTextStyle(tabular: true).copyWith(
                          fontSize: 11,
                          color: theme.text.secondary,
                        ),
                  ),
                  if (lowContrast)
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: TpSpacing.s6,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: theme.stateSubtle(TpStateKind.caution),
                        borderRadius: TpRadius.segment,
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
                                .copyWith(
                                  fontSize: 11,
                                  color: theme.status.caution,
                                ),
                          ),
                        ],
                      ),
                    ),
                ],
              ),
              Container(
                padding: const EdgeInsets.all(2),
                decoration: BoxDecoration(
                  color: theme.bg.cardSecondary,
                  borderRadius: TpRadius.control,
                  border: Border.all(color: theme.stroke.divider),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    backdropPill(
                      Brightness.dark,
                      TpIcons.darkMode,
                      l10n.taskbarDark,
                    ),
                    backdropPill(
                      Brightness.light,
                      TpIcons.lightMode,
                      l10n.taskbarLight,
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: TpSpacing.s8),
          Container(
            height: 48,
            padding: const EdgeInsets.symmetric(horizontal: TpSpacing.s12),
            decoration: BoxDecoration(
              color: backdrop.surface,
              borderRadius: TpRadius.control,
              border: Border.all(color: theme.stroke.divider),
            ),
            child: Align(
              alignment: Alignment.centerLeft,
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: TpBarPreviewStrip(
                  content: sample,
                  surfacePalette: backdrop,
                  backgroundOverride: backgroundOverride,
                  width: width.toDouble().clamp(80, 480),
                  height: 40,
                  showStateStrip: false,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
