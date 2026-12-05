import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:pokevault/models/dex_view_models.dart';
import 'package:pokevault/models/pokemon.dart';
import 'package:pokevault/models/user_dex.dart';
import 'package:pokevault/utils/dex_logic_helper.dart';
import 'package:pokevault/utils/dex_progress_helper.dart';

void main() {
  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  group('DexLogicHelper.isCrossGenDex & getTypesForDex', () {
    final togepiForm = PokemonForm(
      name: 'normal',
      formType: 'normal',
      minGen: 2,
      imageId: 175,
      types: const ['fairy'],
      exclusiveRegions: const [],
      pastTypes: const [
        PastTypeEntry(maxGen: 5, types: ['normal']),
      ],
    );

    final magnemiteForm = PokemonForm(
      name: 'normal',
      formType: 'normal',
      minGen: 1,
      imageId: 81,
      types: const ['electric', 'steel'],
      exclusiveRegions: const [],
      pastTypes: const [
        PastTypeEntry(maxGen: 1, types: ['electric']),
      ],
    );

    final rotomHeatForm = PokemonForm(
      name: 'heat',
      formType: 'other',
      minGen: 4,
      imageId: 10008,
      types: const ['electric', 'fire'],
      exclusiveRegions: const [],
      pastTypes: const [
        PastTypeEntry(maxGen: 4, types: ['electric', 'ghost']),
      ],
    );

    test('isCrossGenDex identifies cross-gen vs fixed-gen dexes', () {
      for (final crossGen in [
        'national_overall',
        'custom_empty',
        'mega_dex',
        'icognito_dex',
        'moves_dex',
        'abilities_dex',
        'glitch_dex',
        '',
      ]) {
        expect(
          DexLogicHelper.isCrossGenDex(crossGen),
          isTrue,
          reason: '$crossGen should be cross-gen',
        );
      }

      for (final regional in [
        'kanto_regional',
        'letsgo_kanto_regional',
        'johto_regional',
        'updated_johto_regional',
        'hoenn_regional',
        'updated_hoenn_regional',
        'sinnoh_regional',
        'extended_sinnoh_regional',
        'unova_regional',
        'updated_unova_regional',
        'kalos_central_regional',
        'alola_regional',
        'galar_regional',
        'hisui_regional',
        'paldea_regional',
      ]) {
        expect(
          DexLogicHelper.isCrossGenDex(regional),
          isFalse,
          reason: '$regional should be fixed-gen regional',
        );
      }
    });

    test('getTypesForDex resolves historical types for Togepi, Magnemite, and Rotom-Heat', () {
      expect(
        DexLogicHelper.getTypesForDex(togepiForm, 'updated_johto_regional'),
        ['normal'],
      );
      expect(
        DexLogicHelper.getTypesForDex(togepiForm, 'johto_regional'),
        ['normal'],
      );
      expect(
        DexLogicHelper.getTypesForDex(togepiForm, 'kalos_central_regional'),
        ['fairy'],
      );
      expect(
        DexLogicHelper.getTypesForDex(togepiForm, 'national_overall'),
        ['fairy'],
      );
      expect(
        DexLogicHelper.getTypesForDex(togepiForm, 'custom_empty'),
        ['fairy'],
      );

      expect(
        DexLogicHelper.getTypesForDex(magnemiteForm, 'kanto_regional'),
        ['electric'],
      );
      expect(
        DexLogicHelper.getTypesForDex(magnemiteForm, 'letsgo_kanto_regional'),
        ['electric', 'steel'],
      );
      expect(
        DexLogicHelper.getTypesForDex(magnemiteForm, 'johto_regional'),
        ['electric', 'steel'],
      );

      expect(
        DexLogicHelper.getTypesForDex(rotomHeatForm, 'extended_sinnoh_regional'),
        ['electric', 'ghost'],
      );
      expect(
        DexLogicHelper.getTypesForDex(rotomHeatForm, 'unova_regional'),
        ['electric', 'fire'],
      );

      expect(DexLogicHelper.getTypesForDex(null, 'updated_johto_regional'), isEmpty);
    });
  });

  group('DexProgressHelper historical type stats', () {
    final togepiForm = PokemonForm(
      name: 'normal',
      formType: 'normal',
      minGen: 2,
      imageId: 175,
      types: const ['fairy'],
      exclusiveRegions: const [],
      pastTypes: const [
        PastTypeEntry(maxGen: 5, types: ['normal']),
      ],
    );
    final togepi = Pokemon(
      id: 175,
      nameDe: 'Togepi',
      nameEn: 'Togepi',
      hasGenderDifferences: false,
      genderRate: 1,
      captureRate: 190,
      evolutionChainId: 87,
      eggGroups: const ['no-eggs'],
      weight: 1.5,
      speed: 20,
      forms: [togepiForm],
    );
    final togepiEntry = DexDisplayEntry(
      pokemon: togepi,
      uniqueId: '175_normal',
      displaySuffix: '',
      imageUrl: '',
      form: togepiForm,
    );

    test('counts Togepi as normal in HGSS and fairy in Nationaldex', () {
      final hgssDex = UserDex(
        id: 'hgss',
        title: 'HGSS',
        region: 'updated_johto_regional',
        includeGenders: false,
        includeRegional: false,
        includeMega: false,
        includeGMax: false,
        includeOther: false,
        isShinyDex: false,
        caughtIds: ['175_normal'],
      );
      final hgssStats = DexProgressHelper.calculate(hgssDex, [togepiEntry]);
      final hgssNormal = hgssStats.typeStats.where((t) => t.key == 'normal').firstOrNull;
      final hgssFairy = hgssStats.typeStats.where((t) => t.key == 'fairy').firstOrNull;
      expect(hgssNormal?.total, 1);
      expect(hgssNormal?.caught, 1);
      expect(hgssFairy, isNull);

      final natDex = UserDex(
        id: 'nat',
        title: 'National',
        region: 'national_overall',
        includeGenders: false,
        includeRegional: false,
        includeMega: false,
        includeGMax: false,
        includeOther: false,
        isShinyDex: false,
        caughtIds: ['175_normal'],
      );
      final natStats = DexProgressHelper.calculate(natDex, [togepiEntry]);
      final natNormal = natStats.typeStats.where((t) => t.key == 'normal').firstOrNull;
      final natFairy = natStats.typeStats.where((t) => t.key == 'fairy').firstOrNull;
      expect(natFairy?.total, 1);
      expect(natFairy?.caught, 1);
      expect(natNormal, isNull);
    });
  });

  group('pokedex.sqlite past_types integrity', () {
    test('forms table contains past_types column and all 29 historical entries', () async {
      final dbFile = File('assets/db/pokedex.sqlite');
      expect(dbFile.existsSync(), isTrue);

      final db = await databaseFactory.openDatabase(
        dbFile.absolute.path,
        options: OpenDatabaseOptions(readOnly: true),
      );
      try {
        final cols = await db.rawQuery('PRAGMA table_info(forms)');
        final colNames = cols.map((c) => c['name']?.toString()).toSet();
        expect(colNames, contains('past_types'));

        final countRes = await db.rawQuery(
          'SELECT COUNT(*) AS cnt FROM forms WHERE past_types IS NOT NULL',
        );
        expect((countRes.first['cnt'] as num).toInt(), 29);

        final togepiRows = await db.query(
          'forms',
          where: 'image_id = ?',
          whereArgs: [175],
        );
        expect(togepiRows, hasLength(1));
        final togepiForm = PokemonForm.fromMap(togepiRows.first);
        expect(togepiForm.getTypesForGeneration(4), ['normal']);
        expect(togepiForm.getTypesForGeneration(6), ['fairy']);

        final magnemiteRows = await db.query(
          'forms',
          where: 'image_id = ?',
          whereArgs: [81],
        );
        expect(magnemiteRows, hasLength(1));
        final magnemiteForm = PokemonForm.fromMap(magnemiteRows.first);
        expect(magnemiteForm.getTypesForGeneration(1), ['electric']);
        expect(magnemiteForm.getTypesForGeneration(2), ['electric', 'steel']);

        final rotomHeatRows = await db.query(
          'forms',
          where: 'image_id = ?',
          whereArgs: [10008],
        );
        expect(rotomHeatRows, hasLength(1));
        final rotomHeatForm = PokemonForm.fromMap(rotomHeatRows.first);
        expect(rotomHeatForm.getTypesForGeneration(4), ['electric', 'ghost']);
        expect(rotomHeatForm.getTypesForGeneration(5), ['electric', 'fire']);

        final megaGardevoirRows = await db.query(
          'forms',
          where: 'image_id = ?',
          whereArgs: [10051],
        );
        expect(megaGardevoirRows, hasLength(1));
        expect(megaGardevoirRows.first['past_types'], isNull);
      } finally {
        await db.close();
      }
    });
  });
}
