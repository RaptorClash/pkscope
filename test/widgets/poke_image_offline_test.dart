import 'dart:io';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pkscope/providers/settings_provider.dart';
import 'package:pkscope/services/offline_image_store.dart';
import 'package:pkscope/widgets/universal_poke_image.dart';

// 1x1 transparent PNG
const List<int> _kTransparentPng = <int>[
  0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A,
  0x00, 0x00, 0x00, 0x0D, 0x49, 0x48, 0x44, 0x52,
  0x00, 0x00, 0x00, 0x01, 0x00, 0x00, 0x00, 0x01,
  0x08, 0x06, 0x00, 0x00, 0x00, 0x1F, 0x15, 0xC4,
  0x89, 0x00, 0x00, 0x00, 0x0A, 0x49, 0x44, 0x41,
  0x54, 0x78, 0x9C, 0x63, 0x00, 0x01, 0x00, 0x00,
  0x05, 0x00, 0x01, 0x0D, 0x0A, 0x2D, 0xB4, 0x00,
  0x00, 0x00, 0x00, 0x49, 0x45, 0x4E, 0x44, 0xAE,
  0x42, 0x60, 0x82,
];

void main() {
  late Directory tempDir;
  late OfflineImageStore store;

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('pkscope_poke_img_test_');
    OfflineImageStore.overrideRootDir = tempDir;
    store = OfflineImageStore.instance;
    store.resetForTesting();
    await store.initialize(dbVersion: 33);
    SettingsProvider.offlineImagesOnlyMirror = false;
  });

  tearDown(() async {
    SettingsProvider.offlineImagesOnlyMirror = false;
    OfflineImageStore.resetOverrides();
    PaintingBinding.instance.imageCache.clear();
    PaintingBinding.instance.imageCache.clearLiveImages();
    try {
      if (tempDir.existsSync()) {
        await tempDir.delete(recursive: true);
      }
    } catch (_) {}
  });

  testWidgets('renders local FileImage when asset exists in OfflineImageStore', (tester) async {
    const url = 'https://raw.githubusercontent.com/PokeAPI/sprites/master/sprites/pokemon/other/official-artwork/25.png';
    await tester.runAsync(() => store.saveBytes(url, _kTransparentPng));

    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: UniversalPokeImage(
            imageUrl: url,
            width: 64,
            height: 64,
          ),
        ),
      ),
    );
    await tester.pump();

    final imageFinder = find.byType(Image);
    expect(imageFinder, findsOneWidget);
    final widget = tester.widget<Image>(imageFinder);
    expect(widget.image, isA<ResizeImage>());
    final resized = widget.image as ResizeImage;
    expect(resized.imageProvider, isA<FileImage>());
  });

  testWidgets('falls back to local fallbackUrl file when primary is missing in offline-only mode', (tester) async {
    SettingsProvider.offlineImagesOnlyMirror = true;
    const primaryUrl = 'https://raw.githubusercontent.com/PokeAPI/sprites/master/sprites/pokemon/other/official-artwork/999.png';
    const fallbackUrl = 'https://raw.githubusercontent.com/PokeAPI/sprites/master/sprites/pokemon/999.png';
    await tester.runAsync(() => store.saveBytes(fallbackUrl, _kTransparentPng));

    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: UniversalPokeImage(
            imageUrl: primaryUrl,
            fallbackUrl: fallbackUrl,
            width: 48,
            height: 48,
          ),
        ),
      ),
    );
    await tester.pump();

    final imageFinder = find.byType(Image);
    expect(imageFinder, findsOneWidget);
    final widget = tester.widget<Image>(imageFinder);
    final resized = widget.image as ResizeImage;
    expect(resized.imageProvider, isA<FileImage>());
  });

  testWidgets('renders placeholder without network request in offline-only mode', (tester) async {
    SettingsProvider.offlineImagesOnlyMirror = true;
    const uncachedUrl = 'https://raw.githubusercontent.com/PokeAPI/sprites/master/sprites/pokemon/other/official-artwork/150.png';

    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: UniversalPokeImage(
            imageUrl: uncachedUrl,
            width: 64,
            height: 64,
            errorIconSize: 28,
          ),
        ),
      ),
    );
    await tester.pump();

    expect(find.byIcon(Icons.catching_pokemon), findsOneWidget);
    expect(find.byType(Image), findsNothing);
  });

  testWidgets('renders custom errorWidget instead of default icon when uncached in offline-only mode', (tester) async {
    SettingsProvider.offlineImagesOnlyMirror = true;
    const uncachedUrl = 'https://raw.githubusercontent.com/PokeAPI/sprites/master/sprites/pokemon/other/official-artwork/151.png';

    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: UniversalPokeImage(
            imageUrl: uncachedUrl,
            width: 64,
            height: 64,
            errorWidget: SizedBox.shrink(),
          ),
        ),
      ),
    );
    await tester.pump();

    expect(find.byIcon(Icons.catching_pokemon), findsNothing);
    expect(find.byType(Image), findsNothing);
    expect(find.byType(SizedBox), findsOneWidget);
  });

  testWidgets('skips CachedNetworkImage in online mode when primary is known 404 and local fallback exists', (tester) async {
    SettingsProvider.offlineImagesOnlyMirror = false;
    const primaryUrl = 'https://raw.githubusercontent.com/PokeAPI/sprites/master/sprites/pokemon/other/official-artwork/998.png';
    const primaryRel = 'pokemon/other/official-artwork/998.png';
    const fallbackUrl = 'https://raw.githubusercontent.com/PokeAPI/sprites/master/sprites/pokemon/998.png';
    await tester.runAsync(() async {
      await store.markUnavailable(primaryRel);
      await store.saveBytes(fallbackUrl, _kTransparentPng);
    });

    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: UniversalPokeImage(
            imageUrl: primaryUrl,
            fallbackUrl: fallbackUrl,
            width: 48,
            height: 48,
          ),
        ),
      ),
    );
    await tester.pump();

    final imageFinder = find.byType(Image);
    expect(imageFinder, findsOneWidget);
    final widget = tester.widget<Image>(imageFinder);
    expect(widget.image, isA<ResizeImage>());
    final resized = widget.image as ResizeImage;
    expect(resized.imageProvider, isA<FileImage>());
  });
}
