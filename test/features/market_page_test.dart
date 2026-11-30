// The plugin market page, against a fake source. No test here uses the network:
// `httpFetcherProvider` and `marketInChinaProvider` are overridden.

import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:taskpin/app/shell/routes.dart';
import 'package:taskpin/core/bar/bar_controller.dart';
import 'package:taskpin/core/config/config_providers.dart';
import 'package:taskpin/core/config/config_repository.dart';
import 'package:taskpin/core/config/config_schema.dart';
import 'package:taskpin/core/engine/engine_provider.dart';
import 'package:taskpin/core/net/http_providers.dart';
import 'package:taskpin/features/market/market_page.dart' show kMarketCardHeight;
import 'package:taskpin/features/market/market_providers.dart';
import 'package:taskpin/features/signals/widgets/avatar.dart';
import 'package:taskpin/l10n/app_localizations.dart';
import 'package:taskpin_design/taskpin_design.dart';

import '../support/fakes.dart';

const String _repo = 'bestK/taskpin-plugins';

const String _manifest = '''
{
  "scripts": [
    {"name": "Docker", "file": "docker_status.lua", "description": "Container status", "author": "bestK", "version": "1.2"},
    {"name": "Crypto", "file": "crypto_price.lua", "description": "Coin prices"}
  ]
}
''';

const String _script = '''
-- @refresh 5000
-- @param api_key API Key
return "ok"
''';

/// A repository that never writes config.json.
class _MemoryRepository extends ConfigRepository {
  _MemoryRepository(String scriptsDir)
      : super(
          paths: ConfigPaths(
            baseDir: scriptsDir,
            configFile: '$scriptsDir${Platform.pathSeparator}config.json',
            scriptsDir: scriptsDir,
            portable: false,
          ),
        );

  @override
  void save(TaskPinConfig cfg) {}

  @override
  Future<void> flush() async {}
}

class _IdleBars extends BarNotifier {
  @override
  BarState build() => const BarState();
}

FakeFetcher _fakeSource() {
  final FakeFetcher f = FakeFetcher();
  f.onText('$_repo/master/manifest.json', _manifest);
  f.onBytes('$_repo/master/docker_status.lua', _script.codeUnits);
  f.onBytes('$_repo/master/crypto_price.lua', _script.codeUnits);
  return f;
}

late Directory _tmp;

Future<GoRouter> _pump(
  WidgetTester tester, {
  required FakeFetcher fetcher,
  TaskPinConfig? config,
  bool inChina = false,
  Size size = const Size(1400, 900),
}) async {
  _tmp = Directory.systemTemp.createTempSync('taskpin_market_test');
  addTearDown(() {
    try {
      _tmp.deleteSync(recursive: true);
    } on Object {
      // Best effort.
    }
  });

  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);

  final GoRouter router = buildRouter();
  router.go(AppRoutes.market);

  await tester.pumpWidget(
    ProviderScope(
      overrides: <Override>[
        configRepositoryProvider.overrideWithValue(
          _MemoryRepository('${_tmp.path}${Platform.pathSeparator}scripts'),
        ),
        initialConfigProvider.overrideWithValue(
          config ?? TaskPinConfig(sources: <String>[_repo]),
        ),
        barControllerProvider.overrideWith(_IdleBars.new),
        engineProvider.overrideWith((Ref ref) async {
          throw StateError('engine disabled in tests');
        }),
        httpFetcherProvider.overrideWithValue(fetcher),
        marketInChinaProvider.overrideWith((Ref ref) async => inChina),
      ],
      child: MaterialApp.router(
        routerConfig: router,
        locale: const Locale('zh'),
        localizationsDelegates: const <LocalizationsDelegate<Object>>[
          AppLocalizations.delegate,
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        supportedLocales: AppLocalizations.supportedLocales,
        theme: TaskPinTheme.dark().toThemeData(),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return router;
}

Finder _button(String label) => find.widgetWithText(TpButton, label);

void main() {
  testWidgets('lists the scripts as sleek developer cards without avatar or fake bar',
      (WidgetTester tester) async {
    await _pump(tester, fetcher: _fakeSource());

    expect(find.text('插件市场'), findsWidgets);
    expect(find.byType(TpListGroup), findsNothing);
    expect(find.byType(TpAvatar), findsNothing);
    expect(find.text('任务栏'), findsNothing);
    expect(find.text('Docker'), findsOneWidget);
    expect(find.text('Container status'), findsOneWidget);
    expect(find.text('bestK v1.2'), findsOneWidget);
    expect(find.text('docker_status.lua'), findsOneWidget);
    expect(find.text('Crypto'), findsOneWidget);
    expect(_button('安装'), findsNWidgets(2));
    expect(find.byTooltip('查看代码'), findsNWidgets(2));
    expect(find.text('已安装'), findsNothing);
    expect(_button('管理来源'), findsOneWidget);
    expect(find.text('2 个插件，已安装 0 个，来源：$_repo'), findsOneWidget);
    expect(find.text(_repo), findsNWidgets(2));
    expect(find.text('已通过 gh-proxy 加速'), findsNothing);
  });

  testWidgets('shows the proxy line when gh-proxy is in use', (
    WidgetTester tester,
  ) async {
    final FakeFetcher fetcher = _fakeSource();
    await _pump(tester, fetcher: fetcher, inChina: true);
    expect(find.text('已通过 gh-proxy 加速'), findsOneWidget);
    expect(fetcher.requestedUrls.first, contains('gh-proxy'));
  });

  testWidgets('one grid across all sources, each card names its source', (
    WidgetTester tester,
  ) async {
    final FakeFetcher fetcher = _fakeSource();
    fetcher.onText(
      'other/plugins/master/manifest.json',
      '{"scripts":[{"name":"Weather","file":"weather.lua","description":"Forecast"}]}',
    );
    await _pump(
      tester,
      fetcher: fetcher,
      config: TaskPinConfig(sources: <String>[_repo, 'other/plugins']),
    );
    expect(find.text(_repo), findsNWidgets(2));
    expect(find.text('other/plugins'), findsOneWidget);
    expect(find.text('Weather'), findsOneWidget);
    expect(find.textContaining('来源：$_repo、other/plugins'), findsOneWidget);
  });

  testWidgets('grid is multi-column wide and one column narrow without overflow',
      (WidgetTester tester) async {
    await _pump(tester, fetcher: _fakeSource());
    final double dockerLeft = tester.getTopLeft(find.text('Docker')).dx;
    final double cryptoLeft = tester.getTopLeft(find.text('Crypto')).dx;
    expect(cryptoLeft, greaterThan(dockerLeft));

    tester.view.physicalSize = const Size(560, 900);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(
      tester.getTopLeft(find.text('Crypto')).dx,
      tester.getTopLeft(find.text('Docker')).dx,
    );
    expect(
      tester.getTopLeft(find.text('Crypto')).dy,
      greaterThan(tester.getTopLeft(find.text('Docker')).dy),
    );
  });

  testWidgets('cards with and without a description have the same height', (
    WidgetTester tester,
  ) async {
    final FakeFetcher fetcher = _fakeSource();
    fetcher.onText(
      '$_repo/master/manifest.json',
      '{"scripts":['
          '{"name":"Docker","file":"docker_status.lua","description":"Container status"},'
          '{"name":"Crypto","file":"crypto_price.lua"}'
          ']}',
    );
    await _pump(tester, fetcher: fetcher);

    final Size withDescription =
        tester.getSize(find.byType(TpSurface).first);
    final Size withoutDescription =
        tester.getSize(find.byType(TpSurface).last);
    expect(withDescription.height, withoutDescription.height);
    expect(withDescription.height, kMarketCardHeight);
    expect(find.text('暂无描述'), findsOneWidget);
  });

  testWidgets('an item pointing at a missing file is not installed', (
    WidgetTester tester,
  ) async {
    await _pump(
      tester,
      fetcher: _fakeSource(),
      config: TaskPinConfig(
        sources: <String>[_repo],
        items: <PinItem>[
          PinItem(
            type: PinItemType.lua,
            name: 'Trending',
            luaPath: '${_tmp.path}\\moved-away\\docker_status.lua',
          ),
        ],
      ),
    );

    expect(find.text('已安装'), findsNothing);
    expect(_button('安装'), findsNWidgets(2));
    expect(find.text('2 个插件，已安装 0 个，来源：$_repo'), findsOneWidget);
  });

  testWidgets('filter segments switch between installed and not installed', (
    WidgetTester tester,
  ) async {
    await _pump(tester, fetcher: _fakeSource());
    expect(find.text('全部 2'), findsOneWidget);
    expect(find.text('已安装 0'), findsOneWidget);
    expect(find.text('未安装 2'), findsOneWidget);

    await tester.tap(find.text('已安装 0'));
    await tester.pump();
    expect(find.text('没有匹配的插件'), findsNothing);
    expect(find.text('来源中没有插件'), findsOneWidget);

    await tester.tap(find.text('未安装 2'));
    await tester.pump();
    expect(find.text('Docker'), findsOneWidget);
    expect(find.text('Crypto'), findsOneWidget);
  });

  testWidgets('search filters by name and description and clears via button', (
    WidgetTester tester,
  ) async {
    await _pump(tester, fetcher: _fakeSource());

    await tester.enterText(find.byType(TextField), 'docker');
    await tester.pump();
    expect(find.text('Docker'), findsOneWidget);
    expect(find.text('Crypto'), findsNothing);

    await tester.enterText(find.byType(TextField), 'coin');
    await tester.pump();
    expect(find.text('Docker'), findsNothing);
    expect(find.text('Crypto'), findsOneWidget);

    await tester.enterText(find.byType(TextField), 'zzz');
    await tester.pump();
    expect(find.text('Docker'), findsNothing);
    expect(find.text('没有匹配的插件'), findsOneWidget);

    await tester.tap(find.byIcon(TpIcons.close));
    await tester.pump();
    expect(find.text('Docker'), findsOneWidget);
    expect(find.text('Crypto'), findsOneWidget);
  });

  testWidgets('install shows toast with Pin now, flips card to Pin/Configure/Update',
      (WidgetTester tester) async {
    final FakeFetcher fetcher = _fakeSource();
    final TaskPinConfig config = TaskPinConfig(sources: <String>[_repo]);
    final GoRouter router =
        await _pump(tester, fetcher: fetcher, config: config);

    await tester.tap(_button('安装').first);
    await tester.pump();

    for (int i = 0; i < 20 && find.text('已安装 Docker').evaluate().isEmpty; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)),
      );
      await tester.pump();
    }

    expect(find.text('已安装'), findsOneWidget);
    expect(find.text('已安装 Docker'), findsOneWidget);
    expect(_button('立即固定'), findsOneWidget);
    expect(_button('安装'), findsOneWidget);
    expect(_button('配置'), findsOneWidget);
    expect(find.byType(TpSwitch), findsOneWidget);
    expect(find.byTooltip('更新'), findsOneWidget);
    expect(fetcher.countMatching('docker_status.lua'), 1);
    expect(
      File('${_tmp.path}${Platform.pathSeparator}scripts'
              '${Platform.pathSeparator}docker_status.lua')
          .existsSync(),
      isTrue,
    );

    // Inline pin switch toggles pinned state directly on the card.
    expect(config.items.single.pinned, isFalse);
    await tester.tap(find.byType(TpSwitch));
    await tester.pump();
    expect(config.items.single.pinned, isTrue);

    // Update re-fetches script while preserving saved @param values.
    config.items.single.params.first.value = 'secret-token';
    await tester.tap(find.byTooltip('更新'));
    await tester.pump();
    for (int i = 0; i < 20 && find.text('已更新').evaluate().isEmpty; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)),
      );
      await tester.pump();
    }
    expect(find.text('已更新'), findsOneWidget);
    expect(config.items.single.params.first.value, 'secret-token');

    // Configure goes to the item's signal detail route.
    await tester.tap(_button('配置'));
    await tester.pumpAndSettle();
    expect(router.routeInformationProvider.value.uri.path, '/signals/0');

    // Let toast auto-dismiss timers complete cleanly.
    await tester.pump(const Duration(seconds: 5));
  });

  testWidgets('code preview modal displays fetched Lua source', (
    WidgetTester tester,
  ) async {
    await _pump(tester, fetcher: _fakeSource());

    await tester.tap(find.byTooltip('查看代码').first);
    await tester.pumpAndSettle();

    expect(find.text('脚本源码'), findsOneWidget);
    expect(find.textContaining('-- @refresh 5000'), findsOneWidget);

    await tester.tap(_button('关闭'));
    await tester.pumpAndSettle();
    expect(find.text('脚本源码'), findsNothing);
  });

  testWidgets('pin switch enforces maxBars cap with caution toast', (
    WidgetTester tester,
  ) async {
    final List<PinItem> items = <PinItem>[
      for (int i = 0; i < ConfigLimits.maxBars; i++)
        PinItem(
          type: PinItemType.url,
          name: 'Pinned $i',
          url: 'https://example.com/$i',
          pinned: true,
        ),
    ];
    final TaskPinConfig config =
        TaskPinConfig(sources: <String>[_repo], items: items);
    await _pump(tester, fetcher: _fakeSource(), config: config);

    // Install Docker (item #16, unpinned).
    await tester.tap(_button('安装').first);
    await tester.pump();
    for (int i = 0; i < 20 && find.byType(TpSwitch).evaluate().isEmpty; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)),
      );
      await tester.pump();
    }

    // Attempt to pin it while 16 items are already pinned.
    await tester.tap(find.byType(TpSwitch));
    await tester.pump();

    expect(config.items.last.pinned, isFalse);
    expect(find.textContaining('16'), findsWidgets);

    await tester.pump(const Duration(seconds: 5));
  });

  testWidgets('a failed fetch shows an InfoBar and Retry reloads', (
    WidgetTester tester,
  ) async {
    final FakeFetcher fetcher = _fakeSource()..offline = true;
    await _pump(tester, fetcher: fetcher);

    expect(find.byType(TpInfoBar), findsOneWidget);
    expect(find.text('无法加载插件列表'), findsOneWidget);
    expect(find.textContaining('无法连接网络'), findsOneWidget);
    expect(find.text('Docker'), findsNothing);

    fetcher.offline = false;
    await tester.tap(_button('重试'));
    await tester.pumpAndSettle();
    expect(find.byType(TpInfoBar), findsNothing);
    expect(find.text('Docker'), findsOneWidget);
    expect(find.text('Crypto'), findsOneWidget);
  });

  testWidgets('the source dialog disables Add at 8 sources', (
    WidgetTester tester,
  ) async {
    final List<String> eight = <String>[
      for (int i = 0; i < 8; i++) 'user$i/plugins',
    ];
    await _pump(
      tester,
      fetcher: _fakeSource(),
      config: TaskPinConfig(sources: eight),
    );

    await tester.tap(_button('管理来源'));
    await tester.pumpAndSettle();
    expect(find.text('最多支持 8 个源'), findsOneWidget);
    expect(find.text('user7/plugins'), findsWidgets);

    final TpButton add = tester.widget<TpButton>(_button('添加'));
    expect(add.enabled, isFalse);
  });

  testWidgets('the source dialog adds and removes a source', (
    WidgetTester tester,
  ) async {
    await _pump(tester, fetcher: _fakeSource());

    await tester.tap(_button('管理来源'));
    await tester.pumpAndSettle();
    expect(find.text('最多支持 8 个源'), findsNothing);

    await tester.enterText(find.byType(TextField).last, 'a/b');
    await tester.tap(_button('添加'));
    await tester.pumpAndSettle();
    expect(find.text('a/b'), findsOneWidget);

    await tester.enterText(find.byType(TextField).last, 'bad input');
    await tester.tap(_button('添加'));
    await tester.pumpAndSettle();
    expect(find.text('格式应为 user/repo。'), findsOneWidget);

    await tester.tap(find.byTooltip('删除').first);
    await tester.pumpAndSettle();
    expect(find.text(_repo), findsNothing);
    expect(find.text('a/b'), findsOneWidget);
  });
}
