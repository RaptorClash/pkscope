import 'package:flutter_test/flutter_test.dart';
import 'package:pokevault/models/user_dex.dart';

void main() {
  group('UserDex Model Tests', () {
    test('toMap und fromMap wandeln Daten für SQLite korrekt um', () {
      final originalDex = UserDex(
        id: 'dex_123',
        title: 'Mein Kanto Dex',
        region: 'kanto',
        includeGenders: true,
        includeRegional: false,
        includeMega: false,
        includeGMax: false,
        includeOther: false,
        isShinyDex: true,
      );

      final map = originalDex.toMap();

      expect(map['id'], 'dex_123');
      expect(map['title'], 'Mein Kanto Dex');
      expect(map['is_shiny_dex'], 1);
      expect(map['include_genders'], 1);
      expect(map['include_regional'], 0);

      final restoredDex = UserDex.fromMap(map);

      expect(restoredDex.id, 'dex_123');
      expect(restoredDex.title, 'Mein Kanto Dex');
      expect(restoredDex.isShinyDex, isTrue);
      expect(restoredDex.includeRegional, isFalse);
    });

    test('toJson und fromJson speichern und laden Listen für Backups', () {
      final originalDex = UserDex(
        id: 'dex_456',
        title: 'National Backup',
        region: 'national_overall',
        includeGenders: false,
        includeRegional: true,
        includeMega: true,
        includeGMax: true,
        includeOther: true,
        isShinyDex: false,
        caughtIds: ['1_normal', '25_normal'],
        ignoredIds: ['150_normal'],
        shinyIds: [],
      );

      final json = originalDex.toJson();
      final restoredDex = UserDex.fromJson(json);

      expect(restoredDex.caughtIds.length, 2);
      expect(restoredDex.caughtIds, contains('25_normal'));
      expect(restoredDex.ignoredIds, contains('150_normal'));
      expect(restoredDex.includeMega, isTrue);
    });

    test('toJson und fromJson bewahren Sortierungen, Alpha-IDs, Bänder, Tera-Typen, Sprachen und Custom-Boxen', () {
      final originalDex = UserDex(
        id: 'dex_789',
        title: 'Full Metadata Dex',
        region: 'paldea',
        includeGenders: true,
        includeRegional: true,
        includeMega: true,
        includeGMax: true,
        includeOther: true,
        includeTrades: true,
        includeGifts: true,
        includeGlitch: true,
        isShinyDex: true,
        caughtIds: ['1_normal'],
        shinyIds: ['1_normal'],
        ignoredIds: ['2_normal'],
        alphaIds: ['1_normal'],
        viewMode: 'box',
        sortMode: 'custom',
        megaSort: 'grouped',
        gmaxSort: 'end',
        regionalSort: 'dex',
        caughtRibbons: {
          '1_normal': ['champion', 'master_rank'],
        },
        caughtTeraTypes: {
          '1_normal': ['fire', 'stellar'],
        },
        caughtLanguages: {
          '1_normal': ['de', 'jpn'],
        },
        customBoxes: [
          CustomBoxState(
            title: 'Starters',
            pokemonIds: ['1_normal'],
            columns: 6,
            rows: 5,
          ),
        ],
      );

      final restoredDex = UserDex.fromJson(originalDex.toJson());

      expect(restoredDex.megaSort, 'grouped');
      expect(restoredDex.gmaxSort, 'end');
      expect(restoredDex.regionalSort, 'dex');
      expect(restoredDex.includeTrades, isTrue);
      expect(restoredDex.includeGifts, isTrue);
      expect(restoredDex.includeGlitch, isTrue);
      expect(restoredDex.viewMode, 'box');
      expect(restoredDex.sortMode, 'custom');
      expect(restoredDex.alphaIds, ['1_normal']);
      expect(restoredDex.caughtRibbons['1_normal'], ['champion', 'master_rank']);
      expect(restoredDex.caughtTeraTypes['1_normal'], ['fire', 'stellar']);
      expect(restoredDex.caughtLanguages['1_normal'], ['de', 'jpn']);
      expect(restoredDex.customBoxes.length, 1);
      expect(restoredDex.customBoxes.first.title, 'Starters');
    });
  });
}
