// Comprehensive widget tests for the redesigned TaskPin manager window:
// collapsible TpNavRail, Live Diagnostics Drawer, Hero 1:1 Taskbar Stage,
// Master-Detail Signals Workbench, Inspector Calibration Bay & tabs,
// RGB<->BGR ConfigColorField, zero-clutter Settings, keyboard shortcuts,
// and narrow / 1.5x textScale no-overflow guarantees.

import 'package:file_selector_platform_interface/file_selector_platform_interface.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:plugin_platform_interface/plugin_platform_interface.dart';
import 'package:taskpin/app/shell/routes.dart';
import 'package:taskpin/core/app/app_providers.dart';
import 'package:taskpin/core/bar/bar_channel.dart';
import 'package:taskpin/core/bar/bar_controller.dart';
import 'package:taskpin/core/config/config_providers.dart';
import 'package:taskpin/core/config/config_repository.dart';
import 'package:taskpin/core/config/config_schema.dart';
import 'package:taskpin/core/engine/engine_provider.dart';
import 'package:taskpin/features/diagnostics/diagnostics_drawer.dart';
import 'package:taskpin/features/market/sources_dialog.dart';
import 'package:taskpin/features/signals/signals_editor_page.dart'
    show SignalsEditorPage;
import 'package:taskpin/features/signals/widgets/color_picker_popup.dart';
import 'package:taskpin/features/signals/widgets/config_color_field.dart';
import 'package:taskpin/features/signals/widgets/taskbar_preview.dart';
import 'package:taskpin/l10n/app_localizations.dart';
import 'package:taskpin_design/taskpin_design.dart';

/// A repository that never touches the disk.
class _MemoryRepository extends ConfigRepository {
  _MemoryRepository()
      : super(
          paths: const ConfigPaths(
            baseDir: 'C:\\taskpin-test',
            configFile: 'C:\\taskpin-test\\config.json',
            scriptsDir: 'C:\\taskpin-test\\scripts',
            portable: false,
          ),
        );

  @override
  void save(TaskPinConfig cfg) {}

  @override
  Future<void> flush() async {}
}

/// A fake bar controller that serves scripted snapshots and records refreshes.
class _FakeBars extends BarNotifier {
  _FakeBars({BarState? initial}) : _initial = initial ?? const BarState();

  final BarState _initial;
  final List<int> refreshedItems = <int>[];
  int refreshAllCalls = 0;

  @override
  BarState build() => _initial;

  @override
  Future<void> refreshItem(int index) async {
    refreshedItems.add(index);
  }

  @override
  Future<void> refreshAll() async {
    refreshAllCalls++;
  }
}

/// Answers the OS file dialog without opening it.
class _FakeFileSelector extends FileSelectorPlatform
    with MockPlatformInterfaceMixin {
  _FakeFileSelector(this.picked);

  final String? picked;
  List<String> extensions = <String>[];
  String? initialDirectory;

  @override
  Future<XFile?> openFile({
    List<XTypeGroup>? acceptedTypeGroups,
    String? initialDirectory,
    String? confirmButtonText,
  }) async {
    this.initialDirectory = initialDirectory;
    extensions = (acceptedTypeGroups ?? const <XTypeGroup>[])
        .expand((XTypeGroup group) => group.extensions ?? const <String>[])
        .toList();
    return picked == null ? null : XFile(picked!);
  }
}

PinItem _url(String name, {bool pinned = false, int intervalMs = 5000}) =>
    PinItem(
      type: PinItemType.url,
      name: name,
      url: 'https://api.example.com/v1/price',
      intervalMs: intervalMs,
      pinned: pinned,
    );

PinItem _lua(
  String name, {
  String path = r'C:\scripts\hud_clock.lua',
  bool pinned = false,
}) =>
    PinItem(
      type: PinItemType.lua,
      name: name,
      luaPath: path,
      intervalMs: 5000,
      pinned: pinned,
    );

TaskPinConfig _config(List<PinItem> items) =>
    TaskPinConfig(items: items, sources: <String>['bestK/taskpin-plugins']);

class _PumpHandle {
  const _PumpHandle({
    required this.router,
    required this.bars,
    required this.container,
  });

  final GoRouter router;
  final _FakeBars bars;
  final ProviderContainer container;
}

Future<_PumpHandle> _pump(
  WidgetTester tester,
  TaskPinConfig config, {
  Size size = const Size(1200, 760),
  String location = AppRoutes.signals,
  Brightness brightness = Brightness.dark,
  double textScale = 1,
  BarState? barState,
  VoidCallback? exitRequest,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);

  final _FakeBars fakeBars = _FakeBars(initial: barState);
  final GoRouter router = buildRouter();
  router.go(location);

  final ProviderContainer container = ProviderContainer(
    overrides: <Override>[
      configRepositoryProvider.overrideWithValue(_MemoryRepository()),
      initialConfigProvider.overrideWithValue(config),
      barControllerProvider.overrideWith(() => fakeBars),
      engineProvider.overrideWith((Ref ref) async {
        throw StateError('engine disabled in tests');
      }),
      if (exitRequest != null)
        exitRequestProvider.overrideWithValue(exitRequest),
    ],
  );
  addTearDown(container.dispose);

  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: container,
      child: MaterialApp.router(
        routerConfig: router,
        locale: const Locale('zh'),
        builder: textScale == 1
            ? null
            : (BuildContext context, Widget? child) => MediaQuery(
                  data: MediaQuery.of(context)
                      .copyWith(textScaler: TextScaler.linear(textScale)),
                  child: child ?? const SizedBox.shrink(),
                ),
        localizationsDelegates: const <LocalizationsDelegate<Object>>[
          AppLocalizations.delegate,
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        supportedLocales: AppLocalizations.supportedLocales,
        theme: brightness == Brightness.dark
            ? TaskPinTheme.dark().toThemeData()
            : TaskPinTheme.light().toThemeData(),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return _PumpHandle(router: router, bars: fakeBars, container: container);
}

void main() {
  group('shell & navigation', () {
    testWidgets('uses collapsible TpNavRail with 3 destinations and no dead logs tab',
        (WidgetTester tester) async {
      await _pump(tester, _config(<PinItem>[_url('Price')]));

      expect(find.byType(TpNavRail), findsOneWidget);
      expect(find.byType(TpTopNav), findsNothing);
      expect(find.text('项目'), findsWidgets);
      expect(find.text('插件市场'), findsOneWidget);
      expect(find.text('设置'), findsOneWidget);
      expect(find.text('日志'), findsNothing);
      expect(find.text('诊断'), findsOneWidget);

      // Expanded width at 1200x760.
      expect(
        tester.getSize(find.byType(TpNavRail)).width,
        TpControlSize.navWidth,
      );

      // Collapses to compact 52px rail below 1040px (800x560 min window).
      tester.view.physicalSize = const Size(800, 560);
      await tester.pumpAndSettle();
      expect(
        tester.getSize(find.byType(TpNavRail)).width,
        TpControlSize.navCompactWidth,
      );
      expect(tester.takeException(), isNull);
    });

    testWidgets('rail navigation switches between routes', (
      WidgetTester tester,
    ) async {
      final _PumpHandle h = await _pump(tester, _config(<PinItem>[]));
      await tester.tap(find.text('设置'));
      await tester.pumpAndSettle();
      expect(h.router.routeInformationProvider.value.uri.path, AppRoutes.settings);
    });

    testWidgets('Diagnostics Drawer opens via rail footer, Ctrl+J, or /diagnostics and shows selectable errors with Copy & Retry',
        (WidgetTester tester) async {
      final _PumpHandle h = await _pump(
        tester,
        _config(<PinItem>[
          _url('Price', pinned: true),
          _lua('Clock', path: r'C:\nowhere\missing.lua'),
        ]),
        barState: BarState(
          engineReady: true,
          bars: <int, BarSnapshot>{
            0: BarSnapshot(
              itemIndex: 0,
              width: 200,
              x: -1,
              state: BarItemState.error,
              spanCount: 0,
              text: '',
              error: 'HTTP 503 Service Unavailable',
              updatedAt: DateTime.now(),
            ),
          },
        ),
      );

      expect(find.byType(DiagnosticsDrawer), findsNothing);

      // Open via rail footer button.
      await tester.tap(find.text('诊断'));
      await tester.pumpAndSettle();
      expect(find.byType(DiagnosticsDrawer), findsOneWidget);
      expect(find.text('Lua 引擎就绪'), findsOneWidget);
      expect(
        find.descendant(
          of: find.byType(DiagnosticsDrawer),
          matching: find.textContaining('HTTP 503 Service Unavailable'),
        ),
        findsOneWidget,
      );
      expect(find.textContaining('找不到脚本文件'), findsWidgets);
      expect(find.byType(SelectableText), findsWidgets);

      // Retry calls BarNotifier.refreshItem(0).
      await tester.tap(find.descendant(
        of: find.byType(DiagnosticsDrawer),
        matching: find.widgetWithText(TpButton, '重试'),
      ));
      await tester.pump();
      expect(h.bars.refreshedItems, contains(0));

      // Copy error triggers toast.
      await tester.tap(find.descendant(
        of: find.byType(DiagnosticsDrawer),
        matching: find.widgetWithText(TpButton, '复制错误'),
      ).first);
      await tester.pump();
      expect(find.text('已复制错误'), findsOneWidget);

      // Esc closes the drawer.
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(find.byType(DiagnosticsDrawer), findsNothing);

      // Ctrl+J re-opens it.
      await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyJ);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
      await tester.pumpAndSettle();
      expect(find.byType(DiagnosticsDrawer), findsOneWidget);

      // Let toast dismiss timer complete cleanly.
      await tester.pump(const Duration(seconds: 5));
    });

    testWidgets('/diagnostics route opens DiagnosticsDrawer instead of PlaceholderPage',
        (WidgetTester tester) async {
      final _PumpHandle h = await _pump(
        tester,
        _config(<PinItem>[]),
        location: AppRoutes.diagnostics,
      );
      expect(h.router.routeInformationProvider.value.uri.path, AppRoutes.signals);
      expect(find.byType(DiagnosticsDrawer), findsOneWidget);
      expect(find.text('一切正常'), findsOneWidget);
      expect(find.text('暂无日志'), findsNothing);
    });

    testWidgets('bars kill-switch shows paused banner and Resume restores it', (
      WidgetTester tester,
    ) async {
      final _PumpHandle h =
          await _pump(tester, _config(<PinItem>[_url('Price', pinned: true)]));

      expect(h.container.read(barsEnabledProvider), isTrue);
      expect(find.text('任务栏条已暂停。'), findsNothing);

      await tester.tap(find.text('任务栏运行中'));
      await tester.pumpAndSettle();
      expect(h.container.read(barsEnabledProvider), isFalse);
      expect(find.text('任务栏条已暂停。'), findsOneWidget);

      await tester.tap(find.widgetWithText(TpButton, '恢复'));
      await tester.pumpAndSettle();
      expect(h.container.read(barsEnabledProvider), isTrue);
      expect(find.text('任务栏条已暂停。'), findsNothing);
    });
  });

  group('hero taskbar stage & workbench', () {
    testWidgets('HeroTaskbarStage shows pinned/16 counter and Dark/Light backdrop toggle',
        (WidgetTester tester) async {
      final _PumpHandle h = await _pump(
        tester,
        _config(<PinItem>[
          _url('Price', pinned: true),
          _url('Weather', pinned: false),
        ]),
      );

      expect(find.byType(HeroTaskbarStage), findsOneWidget);
      expect(find.text('已固定 1 / 16'), findsOneWidget);
      expect(h.container.read(taskbarBackdropBrightnessProvider), Brightness.dark);

      // Toggle simulated Windows taskbar backdrop to Light.
      await tester.tap(find.descendant(
        of: find.byType(HeroTaskbarStage),
        matching: find.text('浅色'),
      ));
      await tester.pumpAndSettle();
      expect(h.container.read(taskbarBackdropBrightnessProvider), Brightness.light);
    });

    testWidgets('Master-Detail renders split pane at 1200x760 and 800x560 without overflow',
        (WidgetTester tester) async {
      await _pump(
        tester,
        _config(<PinItem>[
          _url('Price', pinned: true),
          _lua('Clock', path: r'C:\nowhere\missing.lua'),
        ]),
        size: const Size(1200, 760),
      );

      expect(find.byType(TpSplitPane), findsOneWidget);
      expect(find.byType(SignalsEditorPage), findsOneWidget);
      expect(tester.takeException(), isNull);

      tester.view.physicalSize = const Size(800, 560);
      await tester.pumpAndSettle();
      expect(find.byType(TpSplitPane), findsOneWidget);
      expect(find.byType(SignalsEditorPage), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('contextual attention strips separate missing scripts from runtime errors',
        (WidgetTester tester) async {
      await _pump(
        tester,
        _config(<PinItem>[
          _url('Price', pinned: true),
          _lua('Missing', path: r'C:\nowhere\missing.lua'),
        ]),
        barState: BarState(
          engineReady: true,
          bars: <int, BarSnapshot>{
            0: BarSnapshot(
              itemIndex: 0,
              width: 200,
              x: -1,
              state: BarItemState.error,
              spanCount: 0,
              text: '',
              error: 'HTTP 500',
              updatedAt: DateTime.now(),
            ),
          },
        ),
      );

      expect(find.text('1 个项目找不到脚本文件'), findsOneWidget);
      expect(find.text('1 个项目运行出错'), findsOneWidget);

      // Clicking Inspect on runtime error strip opens DiagnosticsDrawer.
      await tester.tap(find.widgetWithText(TpButton, '查看错误').first);
      await tester.pumpAndSettle();
      expect(find.byType(DiagnosticsDrawer), findsOneWidget);
    });

    testWidgets('zero-orphan + New sheet writes 0 items when cancelled and creates URL item on confirm',
        (WidgetTester tester) async {
      final FileSelectorPlatform previous = FileSelectorPlatform.instance;
      FileSelectorPlatform.instance = _FakeFileSelector(null);
      addTearDown(() => FileSelectorPlatform.instance = previous);

      final TaskPinConfig config = _config(<PinItem>[]);
      await _pump(tester, config);

      expect(find.byType(TpEmptyState), findsOneWidget);
      expect(find.text('还没有项目'), findsOneWidget);

      // Open creation dialog, choose Lua script, cancel OS picker -> 0 items.
      await tester.tap(find.text('添加项目'));
      await tester.pumpAndSettle();
      expect(find.text('新建项目'), findsOneWidget);

      await tester.tap(find.text('选择 Lua 脚本'));
      await tester.pumpAndSettle();
      expect(config.items, isEmpty);

      // Open creation dialog, create URL signal on confirm.
      await tester.tap(find.text('添加项目'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('监控 URL'));
      await tester.pumpAndSettle();

      await tester.enterText(
        find.descendant(
          of: find.byType(Dialog),
          matching: find.byType(TextField),
        ).first,
        'https://status.example.com/health',
      );
      await tester.enterText(
        find.descendant(
          of: find.byType(Dialog),
          matching: find.byType(TextField),
        ).last,
        'API Latency',
      );
      await tester.tap(find.widgetWithText(TpButton, '添加'));
      await tester.pumpAndSettle();

      expect(config.items, hasLength(1));
      expect(config.items.single.name, 'API Latency');
      expect(config.items.single.url, 'https://status.example.com/health');
      expect(config.items.single.type, PinItemType.url);
    });

    testWidgets('search filters roster items', (WidgetTester tester) async {
      await _pump(
        tester,
        _config(<PinItem>[_url('Price'), _url('Weather')]),
      );

      final Finder searchField = find.descendant(
        of: find.byType(TpTextField).first,
        matching: find.byType(TextField),
      );
      await tester.enterText(searchField, 'wea');
      await tester.pump();
      expect(find.text('Weather'), findsWidgets);
      expect(find.text('Price'), findsNothing);

      await tester.enterText(searchField, 'zzz');
      await tester.pump();
      expect(find.text('没有匹配的项目'), findsOneWidget);
    });

    testWidgets('Lua inspector hides URL click selector and shows script-managed note',
        (WidgetTester tester) async {
      await _pump(
        tester,
        _config(<PinItem>[_lua('Clock')]),
      );

      // Setup tab shows unified script file picker + Open & Open with.
      expect(find.text('脚本文件'), findsOneWidget);
      expect(find.text('选择文件'), findsOneWidget);

      // Switch to Display & Click tab.
      await tester.tap(find.text('外观与点击'));
      await tester.pumpAndSettle();
      expect(find.text('点击行为由 Lua 脚本自身控制。'), findsOneWidget);
      expect(find.text('弹出窗口'), findsOneWidget);
      expect(find.text('打开链接'), findsNothing);
    });

    testWidgets('URL inspector maps Click action onto clickEnabled and clickUrl',
        (WidgetTester tester) async {
      final TaskPinConfig config = _config(<PinItem>[_url('Price')]);
      await _pump(tester, config);

      await tester.tap(find.text('外观与点击'));
      await tester.pumpAndSettle();

      expect(config.items.single.clickEnabled, isFalse);
      await tester.tap(find.text('打开链接'));
      await tester.pumpAndSettle();
      expect(config.items.single.clickEnabled, isTrue);
      expect(find.text('链接地址'), findsOneWidget);

      await tester.tap(find.text('无'));
      await tester.pumpAndSettle();
      expect(config.items.single.clickEnabled, isFalse);
    });

    testWidgets('choosing a script file fills luaPath with .lua filter', (
      WidgetTester tester,
    ) async {
      final FileSelectorPlatform previous = FileSelectorPlatform.instance;
      final _FakeFileSelector picker =
          _FakeFileSelector(r'C:\taskpin-test\scripts\clock.lua');
      FileSelectorPlatform.instance = picker;
      addTearDown(() => FileSelectorPlatform.instance = previous);

      final TaskPinConfig config = _config(<PinItem>[_lua('Clock', path: '')]);
      await _pump(tester, config);

      await tester.tap(find.widgetWithText(TpButton, '选择文件'));
      await tester.pumpAndSettle();

      expect(picker.extensions, contains('lua'));
      expect(config.items.single.luaPath, r'C:\taskpin-test\scripts\clock.lua');
    });

    testWidgets('delete asks for confirmation and removes the item', (
      WidgetTester tester,
    ) async {
      final TaskPinConfig config = _config(<PinItem>[_url('Price')]);
      await _pump(tester, config);

      await tester.tap(find.byIcon(TpIcons.more).first);
      await tester.pumpAndSettle();
      await tester.tap(find.text('删除'));
      await tester.pumpAndSettle();
      expect(find.byType(TpConfirmDialog), findsOneWidget);

      await tester.tap(find.text('取消'));
      await tester.pumpAndSettle();
      expect(config.items, hasLength(1));

      await tester.tap(find.byIcon(TpIcons.more).first);
      await tester.pumpAndSettle();
      await tester.tap(find.text('删除'));
      await tester.pumpAndSettle();
      await tester.tap(find.descendant(
        of: find.byType(TpConfirmDialog),
        matching: find.text('删除'),
      ));
      await tester.pumpAndSettle();
      expect(config.items, isEmpty);
      expect(find.text('还没有项目'), findsOneWidget);
    });
  });

  group('RGB <-> BGR color UX', () {
    testWidgets('ConfigColorField displays RGB #RRGGBB and commits BGR COLORREF',
        (WidgetTester tester) async {
      String committed = '00FF0000'; // Win32 BGR blue -> RGB #0000FF
      await tester.pumpWidget(
        MaterialApp(
          locale: const Locale('zh'),
          localizationsDelegates: const <LocalizationsDelegate<Object>>[
            AppLocalizations.delegate,
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          supportedLocales: AppLocalizations.supportedLocales,
          theme: TaskPinTheme.dark().toThemeData(),
          home: Scaffold(
            body: Center(
              child: SizedBox(
                width: 320,
                child: ConfigColorField(
                  wireValue: committed,
                  allowInherit: false,
                  onChanged: (String next) => committed = next,
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Stored BGR 00FF0000 renders as RGB #0000FF.
      expect(find.text('#0000FF'), findsOneWidget);

      // Entering RGB red (#FF0000) commits Win32 BGR 000000FF.
      await tester.enterText(find.byType(TextField), '#FF0000');
      await tester.pump();
      expect(committed, '000000FF');
    });

    testWidgets('ColorPickerPopup displays RGB hex and omits dead alpha slider',
        (WidgetTester tester) async {
      await tester.pumpWidget(
        MaterialApp(
          locale: const Locale('zh'),
          localizationsDelegates: const <LocalizationsDelegate<Object>>[
            AppLocalizations.delegate,
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          supportedLocales: AppLocalizations.supportedLocales,
          theme: TaskPinTheme.dark().toThemeData(),
          home: const Scaffold(
            body: ColorPickerPopup(initial: Color(0xFFFF0000)),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('#FF0000'), findsOneWidget);
      expect(find.text('不透明度'), findsNothing);
      expect(find.textContaining('BGR'), findsNothing);
    });
  });

  group('settings', () {
    testWidgets('defaults to ThemeMode.system, renders live preview, position toggle, and zero redundant descriptions',
        (WidgetTester tester) async {
      final TaskPinConfig config = _config(<PinItem>[]);
      final _PumpHandle h = await _pump(
        tester,
        config,
        location: AppRoutes.settings,
      );

      expect(h.container.read(persistedThemeModeProvider), ThemeMode.system);
      expect(find.byType(TpBarPreviewStrip), findsOneWidget);
      expect(find.text('运行状态'), findsOneWidget);
      expect(find.text('任务栏默认值'), findsOneWidget);
      expect(find.text('插件来源'), findsOneWidget);
      expect(find.text('关于'), findsOneWidget);

      // Redundant secondary subtitles removed.
      for (final String gone in <String>[
        '选择浅色或深色，或跟随系统。',
        '新项目使用的宽度。',
        '-1 表示自动放置。',
        '写入日志文件的详细程度。',
      ]) {
        expect(find.text(gone), findsNothing, reason: gone);
      }

      // Theme switcher updates persistedThemeModeProvider.
      await tester.tap(find.text('浅色').first);
      await tester.pumpAndSettle();
      expect(h.container.read(persistedThemeModeProvider), ThemeMode.light);

      // Switching Settings taskbar preview backdrop to Light flags low contrast
      // on default white text (FFFFFF).
      expect(find.textContaining('对比度偏低'), findsNothing);
      await tester.tap(find.text('浅色').last);
      await tester.pumpAndSettle();
      expect(h.container.read(taskbarBackdropBrightnessProvider), Brightness.light);
      expect(find.textContaining('对比度偏低'), findsOneWidget);

      // Position Auto -> Custom reveals X/Y fields without magic -1.
      expect(config.posX, -1);
      await tester.tap(find.text('自定义').first);
      await tester.pumpAndSettle();
      expect(config.posX, 0);
      expect(config.posY, 0);

      // Manage Sources opens MarketSourcesDialog.
      await tester.ensureVisible(find.widgetWithText(TpButton, '管理来源'));
      await tester.tap(find.widgetWithText(TpButton, '管理来源'));
      await tester.pumpAndSettle();
      expect(find.byType(MarketSourcesDialog), findsOneWidget);
      await tester.tap(find.widgetWithText(TpButton, '关闭'));
      await tester.pumpAndSettle();

      // Open Diagnostics opens DiagnosticsDrawer.
      await tester.ensureVisible(find.widgetWithText(TpButton, '打开诊断'));
      await tester.tap(find.widgetWithText(TpButton, '打开诊断'));
      await tester.pumpAndSettle();
      expect(find.byType(DiagnosticsDrawer), findsOneWidget);
    });

    testWidgets('light theme renders without exceptions', (
      WidgetTester tester,
    ) async {
      await _pump(
        tester,
        _config(<PinItem>[_url('Price', pinned: true)]),
        brightness: Brightness.light,
      );
      expect(find.text('Price'), findsWidgets);
      expect(tester.takeException(), isNull);
    });
  });

  group('keyboard shortcuts & focus guard', () {
    testWidgets('Ctrl+1/2/3 switch routes and Delete does not fire while editing text',
        (WidgetTester tester) async {
      final TaskPinConfig config = _config(<PinItem>[_url('Price')]);
      final _PumpHandle h = await _pump(tester, config);

      // Focus search text field and press Delete: must NOT open confirm dialog.
      final Finder search = find.descendant(
        of: find.byType(TpTextField).first,
        matching: find.byType(TextField),
      );
      await tester.tap(search);
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.delete);
      await tester.pumpAndSettle();
      expect(find.byType(TpConfirmDialog), findsNothing);
      expect(config.items, hasLength(1));

      // Ctrl+3 navigates to Settings.
      await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.digit3);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
      await tester.pumpAndSettle();
      expect(h.router.routeInformationProvider.value.uri.path, AppRoutes.settings);

      // Ctrl+1 navigates back to Signals.
      await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.digit1);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
      await tester.pumpAndSettle();
      expect(h.router.routeInformationProvider.value.uri.path, AppRoutes.signals);
    });
  });

  group('narrow window & 1.5x textScale no-overflow', () {
    for (final String location in <String>[
      AppRoutes.signals,
      '/signals/0',
      '/signals/1',
      AppRoutes.settings,
    ]) {
      testWidgets('$location lays out at 560x800 without overflow', (
        WidgetTester tester,
      ) async {
        await _pump(
          tester,
          _config(<PinItem>[
            _url('Price', pinned: true),
            _lua('Clock'),
          ]),
          size: const Size(560, 800),
          location: location,
        );
        expect(tester.takeException(), isNull);
      });
    }

    for (final String location in <String>[AppRoutes.signals, AppRoutes.settings]) {
      testWidgets('$location lays out at 1.5x text scale without overflow', (
        WidgetTester tester,
      ) async {
        await _pump(
          tester,
          _config(<PinItem>[
            _url('Running', pinned: true),
            _url('Stopped'),
            _lua('Missing', path: r'C:\nowhere\missing.lua'),
          ]),
          size: const Size(1200, 760),
          location: location,
          textScale: 1.5,
        );
        expect(tester.takeException(), isNull);
      });
    }
  });
}
