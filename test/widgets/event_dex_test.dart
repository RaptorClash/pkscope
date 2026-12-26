import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pkscope/i18n/strings.g.dart';
import 'package:pkscope/models/pokemon.dart';
import 'package:pkscope/models/user_dex.dart';
import 'package:pkscope/services/proof_media_storage_service.dart';
import 'package:pkscope/widgets/event_dex/event_detail_sheet.dart';
import 'package:pkscope/widgets/event_dex/event_dex_view.dart';
import 'package:pkscope/widgets/event_dex/event_instances_sheet.dart';
import 'package:pkscope_core/models.dart'
    show EventDistribution, EventInstance, EventProofMediaRef;
import 'package:qr_flutter/qr_flutter.dart';

void main() {
  final samplePokemon = [
    Pokemon(
      id: 151,
      nameDe: 'Mew',
      nameEn: 'Mew',
      hasGenderDifferences: false,
      genderRate: -1,
      captureRate: 45,
      evolutionChainId: 1,
      eggGroups: const [],
      weight: 4.0,
      speed: 100,
      forms: [
        PokemonForm(
          name: 'normal',
          formType: 'normal',
          minGen: 1,
          imageId: 151,
          types: const ['psychic'],
          exclusiveRegions: const [],
        ),
      ],
    ),
    Pokemon(
      id: 801,
      nameDe: 'Magearna',
      nameEn: 'Magearna',
      hasGenderDifferences: false,
      genderRate: -1,
      captureRate: 3,
      evolutionChainId: 2,
      eggGroups: const [],
      weight: 80.5,
      speed: 65,
      forms: [
        PokemonForm(
          name: 'normal',
          formType: 'normal',
          minGen: 7,
          imageId: 801,
          types: const ['steel', 'fairy'],
          exclusiveRegions: const [],
        ),
      ],
    ),
  ];

  const expiredMew = EventDistribution(
    eventId: 'g6_20th_mew',
    pokemonId: 151,
    generation: 6,
    category: 'MAIN_GEN6',
    regionCode: 'EU',
    distributionType: 'SERIAL_CODE',
    titleEn: '20th Anniversary GF Mew',
    titleDe: '20. Jubiläum GF Mew',
    otName: 'GF',
    trainerId: '02016',
    level: 100,
    pokeball: 'cherish',
    ribbonsJson: '["classic"]',
    movesJson: '{"moves":["pound"],"relearn_moves":[]}',
    shinyType: 'shiny_locked',
    languageLock: 'FIXED:GER',
    startDate: '2016-02-01',
    endDate: '2016-02-24',
    lifecycleStatus: 'expired',
    serialCode: 'MEW2016',
    eventsGalleryPath: 'Released/Gen 6/Wondercards/20th Mew.wc6',
  );

  const activeQrMagearna = EventDistribution(
    eventId: 'g7_qr_magearna',
    pokemonId: 801,
    generation: 7,
    category: 'MAIN_GEN7',
    regionCode: 'EU',
    distributionType: 'QR_CODE',
    titleEn: 'QR Code Magearna',
    titleDe: 'QR-Code Magearna',
    otName: 'PLAYER',
    level: 50,
    pokeball: 'cherish',
    shinyType: 'shiny_locked',
    languageLock: 'ANY_GAME_LANG',
    startDate: '2016-12-06',
    endDate: '',
    lifecycleStatus: 'permanent',
    qrCodePayload: 'PKSCOPE_QR_MAGEARNA',
    eventsGalleryPath: 'Released/Gen 7/Magearna.wc7',
  );

  Widget wrap(Widget child, {Size size = const Size(800, 900)}) {
    return TranslationProvider(
      child: MaterialApp(
        home: MediaQuery(
          data: MediaQueryData(size: size),
          child: Scaffold(body: child),
        ),
      ),
    );
  }

  testWidgets('EventsGallery links render ONLY for expired events and respect setting toggle', (tester) async {
    await LocaleSettings.setLocale(AppLocale.en);

    // Expired event with setting enabled -> links visible
    await tester.pumpWidget(wrap(EventDetailSheet(
      event: expiredMew,
      pokemon: samplePokemon.first,
      isCaught: false,
      caughtLanguages: const [],
      instances: const [],
      showEventsGalleryLinks: true,
      languageCode: 'en',
      onToggleCaught: () {},
      onToggleLanguage: (_) {},
      onOpenInstances: () {},
    )));
    expect(find.byKey(const Key('events_gallery_github_btn')), findsOneWidget);
    expect(find.byKey(const Key('events_gallery_download_btn')), findsOneWidget);

    // Expired event with setting disabled -> links hidden
    await tester.pumpWidget(wrap(EventDetailSheet(
      event: expiredMew,
      pokemon: samplePokemon.first,
      isCaught: false,
      caughtLanguages: const [],
      instances: const [],
      showEventsGalleryLinks: false,
      languageCode: 'en',
      onToggleCaught: () {},
      onToggleLanguage: (_) {},
      onOpenInstances: () {},
    )));
    expect(find.byKey(const Key('events_gallery_github_btn')), findsNothing);
    expect(find.byKey(const Key('events_gallery_download_btn')), findsNothing);

    // Non-expired (permanent) event even with setting enabled -> links MUST NOT render, QR renders
    await tester.pumpWidget(wrap(EventDetailSheet(
      event: activeQrMagearna,
      pokemon: samplePokemon.last,
      isCaught: false,
      caughtLanguages: const [],
      instances: const [],
      showEventsGalleryLinks: true,
      languageCode: 'en',
      onToggleCaught: () {},
      onToggleLanguage: (_) {},
      onOpenInstances: () {},
    )));
    expect(find.byKey(const Key('events_gallery_github_btn')), findsNothing);
    expect(find.byKey(const Key('events_gallery_download_btn')), findsNothing);
    expect(find.byType(QrImageView), findsOneWidget);
  });

  testWidgets('EventDexView toggles Dual-View with zero progress loss and no overflow at 320x480', (tester) async {
    tester.view.physicalSize = const Size(320, 480);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    await LocaleSettings.setLocale(AppLocale.de);
    var dex = UserDex(
      id: 'ev_dex',
      title: 'Event Dex',
      region: 'event_dex',
      includeGenders: false,
      includeRegional: false,
      includeMega: false,
      includeGMax: false,
      includeOther: false,
      caughtIds: [expiredMew.dexUniqueId],
      eventViewMode: 'by_event',
      isShinyDex: false,
    );

    await tester.pumpWidget(wrap(
      StatefulBuilder(
        builder: (context, setState) => EventDexView(
          dex: dex,
          events: const [expiredMew, activeQrMagearna],
          allPokemon: samplePokemon,
          instances: const [],
          showEventsGalleryLinks: true,
          languageCode: 'de',
          onToggleCaught: (ev) {
            setState(() {
              if (dex.caughtIds.contains(ev.dexUniqueId)) {
                dex.caughtIds.remove(ev.dexUniqueId);
              } else {
                dex.caughtIds.add(ev.dexUniqueId);
              }
            });
          },
          onToggleShiny: (_) {},
          onToggleLanguage: (_, _) {},
          onChangeViewMode: (mode) => setState(() => dex = dex.copyWith(eventViewMode: mode)),
          onUpdateFilters: ({regions, categories, types}) {},
          onRefreshFeed: () async {},
          onOpenInstances: (_) {},
        ),
      ),
      size: const Size(320, 480),
    ));

    expect(tester.takeException(), isNull);
    expect(find.textContaining('20. Jubiläum GF Mew'), findsOneWidget);

    // Switch to By Pokémon mode — caught count preserved
    await tester.tap(find.byKey(const Key('event_view_by_pokemon_btn')));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(dex.caughtIds, contains(expiredMew.dexUniqueId));
    expect(find.textContaining('1 / 2'), findsWidgets);

    // Runtime switch DE -> EN
    await LocaleSettings.setLocale(AppLocale.en);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  testWidgets('EventDexView renders artwork tiles, toggles Box View, taps to catch, long-press opens detail sheet', (tester) async {
    await LocaleSettings.setLocale(AppLocale.de);
    final dex = UserDex(
      id: 'ev_grid',
      title: 'Event Dex',
      region: 'event_dex',
      includeGenders: false,
      includeRegional: false,
      includeMega: false,
      includeGMax: false,
      includeOther: false,
      caughtIds: [],
      eventViewMode: 'by_event',
      isShinyDex: false,
    );

    await tester.pumpWidget(wrap(
      StatefulBuilder(
        builder: (context, setState) => EventDexView(
          dex: dex,
          events: const [expiredMew, activeQrMagearna],
          allPokemon: samplePokemon,
          instances: const [],
          showEventsGalleryLinks: true,
          languageCode: 'de',
          onToggleCaught: (ev) {
            setState(() {
              if (dex.caughtIds.contains(ev.dexUniqueId)) {
                dex.caughtIds.remove(ev.dexUniqueId);
              } else {
                dex.caughtIds.add(ev.dexUniqueId);
              }
            });
          },
          onToggleShiny: (_) {},
          onToggleLanguage: (_, _) {},
          onChangeViewMode: (_) {},
          onUpdateFilters: ({regions, categories, types}) {},
          onRefreshFeed: () async {},
          onOpenInstances: (_) {},
        ),
      ),
    ));

    // Toggle to 30-slot Box View
    expect(find.byKey(const Key('event_layout_box_btn')), findsOneWidget);
    await tester.tap(find.byKey(const Key('event_layout_box_btn')));
    await tester.pumpAndSettle();
    expect(find.textContaining('Event Box'), findsWidgets);

    // Tap tile to toggle caught
    await tester.tap(find.byKey(Key('event_tile_${expiredMew.eventId}')));
    await tester.pumpAndSettle();
    expect(dex.caughtIds, contains(expiredMew.dexUniqueId));

    // Long press tile opens EventDetailSheet
    await tester.longPress(find.byKey(Key('event_tile_${expiredMew.eventId}')));
    await tester.pumpAndSettle();
    expect(find.byType(EventDetailSheet), findsOneWidget);
    expect(find.byKey(const Key('events_gallery_github_btn')), findsOneWidget);
  });

  testWidgets('EventDetailSheet updates language chip selection immediately while open', (tester) async {
    await LocaleSettings.setLocale(AppLocale.de);
    final toggled = <String>[];

    await tester.pumpWidget(wrap(EventDetailSheet(
      event: expiredMew,
      pokemon: samplePokemon.first,
      isCaught: false,
      caughtLanguages: const [],
      instances: const [],
      showEventsGalleryLinks: true,
      languageCode: 'de',
      onToggleCaught: () {},
      onToggleLanguage: toggled.add,
      onOpenInstances: () {},
    )));

    final gerChip = find.widgetWithText(FilterChip, 'GER');
    expect(tester.widget<FilterChip>(gerChip).selected, isFalse);

    await tester.tap(gerChip);
    await tester.pumpAndSettle();

    expect(toggled, ['GER']);
    expect(tester.widget<FilterChip>(gerChip).selected, isTrue);
  });

  testWidgets('EventInstancesSheet saves a copy cleanly and hides local IO controls in web mode', (tester) async {
    await LocaleSettings.setLocale(AppLocale.en);
    final saved = <EventInstance>[];
    final storage = ProofMediaStorageService(databaseDirectory: '/unused_web_dir');
    const mediaRef = EventProofMediaRef(
      id: 'm1',
      fileName: 'wc.jpg',
      mimeType: 'image/jpeg',
      sha256: 'aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa',
      sizeBytes: 123,
      relativePath: 'proofs/inst_web/wc.jpg',
    );
    const existing = EventInstance(
      id: 'inst_web',
      dexId: 'd1',
      eventId: 'g6_20th_mew',
      language: 'ENG',
      redeemDate: '2026-01-01',
      mediaRefs: [mediaRef],
    );

    await tester.pumpWidget(wrap(EventInstancesSheet(
      dexId: 'd1',
      event: expiredMew,
      initialInstances: const [existing],
      storageService: storage,
      isWebOverride: true,
      onSaveInstance: (inst) async => saved.add(inst),
      onDeleteInstance: (_) async {},
    )));
    await tester.pumpAndSettle();

    // Web mode hides local attach button and does not fail on local file lookup
    expect(find.text(t.event_instances_attach_media), findsNothing);
    expect(find.text(t.event_instances_cloud_only), findsOneWidget);
    expect(tester.takeException(), isNull);

    // Open Add Copy dialog, enter a note, save, and verify clean disposal
    await tester.tap(find.text(t.event_instances_add));
    await tester.pumpAndSettle();
    expect(find.byType(AlertDialog), findsOneWidget);
    expect(find.textContaining(t.language), findsOneWidget);

    await tester.enterText(find.widgetWithText(TextField, t.event_instances_notes), 'Test note');
    await tester.tap(find.text(t.save));
    await tester.pumpAndSettle();

    expect(saved.length, 1);
    expect(saved.first.notes, 'Test note');
    expect(tester.takeException(), isNull);
  });
}
