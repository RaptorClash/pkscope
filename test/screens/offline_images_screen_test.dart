import 'dart:async';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:pkscope/i18n/strings.g.dart';
import 'package:pkscope/models/offline_image_models.dart';
import 'package:pkscope/models/pokemon.dart';
import 'package:pkscope/models/user_dex.dart';
import 'package:pkscope/providers/dex_provider.dart';
import 'package:pkscope/providers/offline_image_provider.dart';
import 'package:pkscope/providers/settings_provider.dart';
import 'package:pkscope/screens/settings/offline_images_screen.dart';
import 'package:pkscope/services/network_connectivity_monitor.dart';
import 'package:pkscope/services/offline_image_store.dart';
import 'package:pkscope/services/wakelock_controller.dart';

class _FakeConnectivity implements NetworkConnectivityMonitor {
  final _ctrl = StreamController<bool>.broadcast();
  bool wifi = true;
  @override
  Future<bool> isOnWifiOrEthernet() async => wifi;
  @override
  Stream<bool> get onWifiOrEthernetChanged => _ctrl.stream;
  @override
  void dispose() => _ctrl.close();
}

class _FakeWakelock implements WakelockController {
  @override
  Future<void> enable() async {}
  @override
  Future<void> disable() async {}
}

class _StubDexProvider extends ChangeNotifier implements DexProvider {
  @override
  final List<UserDex> userDexes;
  @override
  final List<Pokemon> allPokemon;

  _StubDexProvider({required this.userDexes, required this.allPokemon});

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  late Directory tempDir;
  late OfflineImageStore store;
  late _FakeConnectivity connectivity;
  late OfflineImageProvider offlineProvider;
  late SettingsProvider settingsProvider;

  final samplePokemon = [
    Pokemon(
      id: 1,
      nameDe: 'Bisasam',
      nameEn: 'Bulbasaur',
      hasGenderDifferences: false,
      genderRate: 1,
      captureRate: 45,
      evolutionChainId: 1,
      eggGroups: const ['monster'],
      weight: 6.9,
      speed: 45,
      forms: const [],
    ),
    Pokemon(
      id: 25,
      nameDe: 'Pikachu',
      nameEn: 'Pikachu',
      hasGenderDifferences: true,
      genderRate: 4,
      captureRate: 190,
      evolutionChainId: 10,
      eggGroups: const ['field'],
      weight: 6.0,
      speed: 90,
      forms: const [],
    ),
  ];

  final sampleDex = UserDex(
    id: 'kanto_1',
    title: 'Kanto Living Dex',
    region: 'kanto',
    includeGenders: false,
    includeRegional: false,
    includeMega: false,
    includeGMax: false,
    includeOther: false,
    isShinyDex: false,
  );

  setUp(() async {
    SharedPreferences.setMockInitialValues({
      'language': 'en',
      'wifiOnlyImageDownloads': true,
      'offlineImagesOnly': false,
    });
    LocaleSettings.setLocaleSync(AppLocale.en);

    tempDir = await Directory.systemTemp.createTemp('pkscope_offline_ui_test_');
    OfflineImageStore.overrideRootDir = tempDir;
    store = OfflineImageStore.instance;
    store.resetForTesting();
    await store.initialize(dbVersion: 33);

    connectivity = _FakeConnectivity();
    settingsProvider = SettingsProvider();
    offlineProvider = OfflineImageProvider(
      store: store,
      connectivityMonitor: connectivity,
      wakelockController: _FakeWakelock(),
      httpClient: MockClient((_) async => http.Response.bytes(List<int>.filled(32, 1), 200)),
      wifiOnlyGetter: () => settingsProvider.wifiOnlyImageDownloads,
      retryDelay: (_) async {},
    );
    await offlineProvider.refreshStats();
  });

  tearDown(() async {
    offlineProvider.dispose();
    connectivity.dispose();
    OfflineImageStore.resetOverrides();
    if (tempDir.existsSync()) {
      await tempDir.delete(recursive: true);
    }
  });

  Widget buildTestApp({
    String? initialDexId,
    List<Pokemon>? pokemonOverride,
  }) {
    final pokemon = pokemonOverride ?? samplePokemon;
    final dexStub = _StubDexProvider(
      userDexes: [sampleDex],
      allPokemon: pokemon,
    );
    return TranslationProvider(
      child: MultiProvider(
        providers: [
          ChangeNotifierProvider<SettingsProvider>.value(value: settingsProvider),
          ChangeNotifierProvider<OfflineImageProvider>.value(value: offlineProvider),
          ChangeNotifierProvider<DexProvider>.value(value: dexStub),
        ],
        child: MaterialApp(
          home: OfflineImagesScreen(
            initialDexId: initialDexId,
            debugPokemonList: pokemon,
            debugSpecialObtainables: const [],
          ),
        ),
      ),
    );
  }

  testWidgets('renders summary card, switches tabs, and toggles settings', (tester) async {
    await tester.pumpWidget(buildTestApp());
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('offline_images_total_bytes')), findsOneWidget);
    expect(find.text('All Images'), findsOneWidget);

    await tester.tap(find.byKey(const Key('offline_tab_packs')));
    await tester.pumpAndSettle();
    expect(find.text('Normal Artwork & Forms'), findsOneWidget);
    expect(find.text('Shiny Artwork & Forms'), findsOneWidget);

    final offlineSwitch = find.byKey(const Key('offline_images_offline_only_switch'));
    await tester.scrollUntilVisible(offlineSwitch, 200);
    await tester.ensureVisible(offlineSwitch);
    await tester.pumpAndSettle();
    await tester.tap(offlineSwitch);
    await tester.pumpAndSettle();
    expect(settingsProvider.offlineImagesOnly, isTrue);
  });

  testWidgets('highlights initialDexId in By Dex tab when opened from Dex menu', (tester) async {
    await tester.pumpWidget(buildTestApp(initialDexId: 'kanto_1'));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('offline_dex_row_kanto_1')), findsOneWidget);
    expect(find.text('Selected'), findsOneWidget);
  });

  testWidgets('renders cleanly on narrow 320x480 viewport without overflow', (tester) async {
    tester.view.physicalSize = const Size(320, 480);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    await tester.pumpWidget(buildTestApp());
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);

    final dexTab = find.byKey(const Key('offline_tab_dexes'));
    await tester.ensureVisible(dexTab);
    await tester.pumpAndSettle();
    await tester.tap(dexTab);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  testWidgets('switches locale dynamically from EN to DE', (tester) async {
    await tester.pumpWidget(buildTestApp());
    await tester.pumpAndSettle();
    expect(find.text('Offline Images'), findsOneWidget);

    LocaleSettings.setLocaleSync(AppLocale.de);
    await tester.pumpAndSettle();
    expect(find.text('Offline-Bilder'), findsOneWidget);
  });

  testWidgets('delete unused button displays real unused byte count and is disabled when catalog is empty', (tester) async {
    await tester.runAsync(() async {
      await store.saveBytes(
        'https://raw.githubusercontent.com/PokeAPI/sprites/master/sprites/pokemon/other/official-artwork/999.png',
        List<int>.filled(2048, 1),
      );
      await offlineProvider.refreshStats();
    });

    await tester.pumpWidget(buildTestApp());
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
    await tester.pumpAndSettle();

    final deleteUnusedBtn = find.byKey(const Key('offline_images_delete_unused_btn'));
    await tester.scrollUntilVisible(deleteUnusedBtn, 200);
    await tester.ensureVisible(deleteUnusedBtn);
    await tester.pumpAndSettle();

    expect(deleteUnusedBtn, findsOneWidget);
    final btnWidget = tester.widget<OutlinedButton>(deleteUnusedBtn);
    expect(btnWidget.onPressed, isNotNull);
    final labelText = tester.widget<Text>(
      find.descendant(of: deleteUnusedBtn, matching: find.byType(Text)),
    );
    expect(labelText.data, isNot(contains('—')));
    expect(labelText.data, contains('2.0 KB'));

    await tester.tap(deleteUnusedBtn);
    await tester.pumpAndSettle();
    expect(find.textContaining('2.0 KB'), findsWidgets);

    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();

    // Now test empty catalog disables the delete unused button
    await tester.pumpWidget(buildTestApp(pokemonOverride: const []));
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
    await tester.pumpAndSettle();

    final disabledBtn = tester.widget<OutlinedButton>(
      find.byKey(const Key('offline_images_delete_unused_btn')),
    );
    expect(disabledBtn.onPressed, isNull);
  });

  testWidgets('shows failed count and error banner on 320x480 and updates on EN <-> DE locale switch', (tester) async {
    tester.view.physicalSize = const Size(320, 480);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    final failingProvider = OfflineImageProvider(
      store: store,
      connectivityMonitor: connectivity,
      wakelockController: _FakeWakelock(),
      httpClient: MockClient((_) async => http.Response('Server Error', 500)),
      wifiOnlyGetter: () => settingsProvider.wifiOnlyImageDownloads,
      retryDelay: (_) async {},
    );
    addTearDown(failingProvider.dispose);

    await tester.runAsync(() async {
      await failingProvider.startDownload(
        label: 'TestPack',
        entries: const [
          OfflineImageEntry(
            url: 'https://raw.githubusercontent.com/PokeAPI/sprites/master/sprites/pokemon/other/official-artwork/1.png',
            relativePath: 'pokemon/other/official-artwork/1.png',
            category: OfflineImageCategory.normalArtwork,
          ),
          OfflineImageEntry(
            url: 'https://raw.githubusercontent.com/PokeAPI/sprites/master/sprites/pokemon/other/official-artwork/2.png',
            relativePath: 'pokemon/other/official-artwork/2.png',
            category: OfflineImageCategory.normalArtwork,
          ),
        ],
      );
    });

    final dexStub = _StubDexProvider(
      userDexes: [sampleDex],
      allPokemon: samplePokemon,
    );

    await tester.pumpWidget(
      TranslationProvider(
        child: MultiProvider(
          providers: [
            ChangeNotifierProvider<SettingsProvider>.value(value: settingsProvider),
            ChangeNotifierProvider<OfflineImageProvider>.value(value: failingProvider),
            ChangeNotifierProvider<DexProvider>.value(value: dexStub),
          ],
          child: MaterialApp(
            home: OfflineImagesScreen(
              debugPokemonList: samplePokemon,
              debugSpecialObtainables: const [],
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.byKey(const Key('offline_images_progress_banner')), findsOneWidget);
    expect(find.byKey(const Key('offline_images_failed_count')), findsOneWidget);
    final failedEn = tester.widget<Text>(find.byKey(const Key('offline_images_failed_count')));
    expect(failedEn.data, contains('2'));
    expect(failedEn.data!.toLowerCase(), contains('fail'));

    LocaleSettings.setLocaleSync(AppLocale.de);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    final failedDeFinder = find.byKey(const Key('offline_images_failed_count'));
    await tester.scrollUntilVisible(failedDeFinder, 120);
    await tester.ensureVisible(failedDeFinder);
    await tester.pumpAndSettle();
    final failedDe = tester.widget<Text>(failedDeFinder);
    expect(failedDe.data, contains('2'));
    expect(failedDe.data!.toLowerCase(), contains('fehlgeschlagen'));
  });

  testWidgets('disables pause/resume button when pausedNoWifi', (tester) async {
    connectivity.wifi = false;
    await tester.runAsync(() async {
      await offlineProvider.refreshStats();
    });

    final dexStub = _StubDexProvider(
      userDexes: [sampleDex],
      allPokemon: samplePokemon,
    );

    late Future<void> dlFuture;
    await tester.runAsync(() async {
      dlFuture = offlineProvider.startDownload(
        label: 'WifiWait',
        entries: const [
          OfflineImageEntry(
            url: 'https://raw.githubusercontent.com/PokeAPI/sprites/master/sprites/pokemon/other/official-artwork/1.png',
            relativePath: 'pokemon/other/official-artwork/1.png',
            category: OfflineImageCategory.normalArtwork,
          ),
        ],
      );
      await Future<void>.delayed(const Duration(milliseconds: 30));
    });

    await tester.pumpWidget(
      TranslationProvider(
        child: MultiProvider(
          providers: [
            ChangeNotifierProvider<SettingsProvider>.value(value: settingsProvider),
            ChangeNotifierProvider<OfflineImageProvider>.value(value: offlineProvider),
            ChangeNotifierProvider<DexProvider>.value(value: dexStub),
          ],
          child: MaterialApp(
            home: OfflineImagesScreen(
              debugPokemonList: samplePokemon,
              debugSpecialObtainables: const [],
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(offlineProvider.progress.status, OfflineDownloadStatus.pausedNoWifi);
    final btnFinder = find.byKey(const Key('offline_images_pause_resume_btn'));
    expect(btnFinder, findsOneWidget);
    final btn = tester.widget<OutlinedButton>(btnFinder);
    expect(btn.onPressed, isNull);

    offlineProvider.cancel();
    await tester.runAsync(() => dlFuture);
  });

  testWidgets('By Dex tab rebuilds cleanly on 320x480 during provider notifications', (tester) async {
    tester.view.physicalSize = const Size(320, 480);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    await tester.pumpWidget(buildTestApp(initialDexId: 'kanto_1'));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('offline_dex_row_kanto_1')), findsOneWidget);
    expect(tester.takeException(), isNull);

    // Trigger a rebuild via provider notification as happens during active downloads.
    offlineProvider.pause();
    await tester.runAsync(() => offlineProvider.refreshStats());
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('offline_dex_row_kanto_1')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
