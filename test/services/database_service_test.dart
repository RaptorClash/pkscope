import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:pkscope/services/database_service.dart';
import 'package:pkscope/models/user_dex.dart';
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
import 'package:plugin_platform_interface/plugin_platform_interface.dart';

class MockPathProviderPlatform extends Fake
    with MockPlatformInterfaceMixin
    implements PathProviderPlatform {
  @override
  Future<String?> getApplicationDocumentsPath() async => Directory.systemTemp.path;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
    PathProviderPlatform.instance = MockPathProviderPlatform();
  });

  test('Test saveUserDex persists custom box behavioral flags', () async {
    final dex = UserDex(
      id: 'test_dex_persist',
      title: 'Persist Dex',
      region: 'kanto',
      includeGenders: false,
      includeRegional: false,
      includeMega: false,
      includeGMax: false,
      includeOther: false,
      isShinyDex: false,
      customBoxes: [
        CustomBoxState(
          title: 'Box 1',
          pokemonIds: ['1'],
          autoShift: false,
          strictLimits: false,
          patternAutoCreate: true,
          autoDeleteEmpty: false,
        ),
      ],
    );

    await DatabaseService.instance.saveUserDex(dex);

    final dexes = await DatabaseService.instance.getAllUserDexes();
    final loaded = dexes.firstWhere((d) => d.id == 'test_dex_persist');
    expect(loaded.customBoxes.first.autoShift, isFalse);
    expect(loaded.customBoxes.first.strictLimits, isFalse);
    expect(loaded.customBoxes.first.patternAutoCreate, isTrue);
    expect(loaded.customBoxes.first.autoDeleteEmpty, isFalse);
  });

  test('cleanupOrphanedPokemon soft-resets unreferenced instance records', () async {
    const dexId = 'test_cleanup_dex';

    // Insert test status rows directly or via savePokemonStatus
    await DatabaseService.instance.savePokemonStatus(dexId, '1', isCaught: true);
    await DatabaseService.instance.savePokemonStatus(dexId, '1__dup1', isCaught: true);
    await DatabaseService.instance.savePokemonStatus(dexId, '1__dup2', isCaught: true);
    await DatabaseService.instance.savePokemonStatus(dexId, '2__dup1', isCaught: true);

    // Active unique IDs contains '1__dup1', while '1__dup2' and '2__dup1' are orphaned
    final activeIds = {'1', '1__dup1'};
    final resetCount = await DatabaseService.instance.cleanupOrphanedPokemon(dexId, activeIds);
    expect(resetCount, equals(2));

    final db = await DatabaseService.instance.userDatabase;
    final rows = await db.query(
      'user_pokemon',
      where: 'dex_id = ?',
      whereArgs: [dexId],
    );
    final byId = {for (final r in rows) r['unique_id'] as String: r};

    expect(byId['1']?['is_caught'], 1, reason: 'Base Pokémon without __ is preserved');
    expect(byId['1__dup1']?['is_caught'], 1, reason: 'Active duplicate is preserved');
    expect(byId['1__dup2']?['is_caught'], 0, reason: 'Orphaned duplicate is soft-reset');
    expect(byId['2__dup1']?['is_caught'], 0, reason: 'Orphaned duplicate is soft-reset');
    expect((byId['1__dup2']?['updated_at'] as num).toInt(), greaterThan(0));
    expect((byId['2__dup1']?['updated_at'] as num).toInt(), greaterThan(0));
  });
}
