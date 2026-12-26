import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:pkscope/providers/dex_provider.dart';
import 'package:pkscope/providers/settings_provider.dart';
import 'package:pkscope/providers/shiny_hunt_provider.dart';
import 'package:pkscope/services/api/provider_local_api_backend.dart';
import 'package:pkscope_core/pkscope_core.dart';

class _MockDexProvider extends Mock implements DexProvider {}

class _MockShinyHuntProvider extends Mock implements ShinyHuntProvider {}

class _MockSettingsProvider extends Mock implements SettingsProvider {}

UserDex _makeDex({
  required String id,
  required String title,
  required String region,
  List<String> shinyIds = const [],
}) {
  return UserDex(
    id: id,
    title: title,
    region: region,
    includeGenders: false,
    includeRegional: false,
    includeMega: false,
    includeGMax: false,
    includeOther: false,
    isShinyDex: false,
    shinyIds: shinyIds,
  );
}

void main() {
  late _MockDexProvider dexProvider;
  late _MockShinyHuntProvider shinyHuntProvider;
  late _MockSettingsProvider settingsProvider;
  late ProviderLocalApiBackend backend;

  setUpAll(() {
    registerFallbackValue(_makeDex(id: 'fallback', title: 'Fallback', region: 'kanto'));
  });

  setUp(() {
    dexProvider = _MockDexProvider();
    shinyHuntProvider = _MockShinyHuntProvider();
    settingsProvider = _MockSettingsProvider();

    when(() => dexProvider.initialized).thenAnswer((_) async {});
    when(() => shinyHuntProvider.initialized).thenAnswer((_) async {});
    when(() => dexProvider.getCaughtCount(any())).thenReturn(3);

    backend = ProviderLocalApiBackend(
      dexProvider: dexProvider,
      shinyHuntProvider: shinyHuntProvider,
      settingsProvider: settingsProvider,
    );
  });

  tearDown(() {
    backend.dispose();
  });

  test('exportData(format: csv) neutralizes formula injection in id, title, and region', () async {
    when(() => dexProvider.userDexes).thenReturn([
      _makeDex(id: 'dex_ok', title: 'Kanto Living Dex', region: 'kanto', shinyIds: ['25']),
      _makeDex(id: '=bad_id', title: "=CMD|' /C calc'!A0", region: '+kanto,1'),
      _makeDex(id: 'dex_plus', title: '+1+1', region: 'johto'),
      _makeDex(id: 'dex_minus', title: '-2+3', region: 'hoenn'),
      _makeDex(id: 'dex_at', title: '@SUM(1+1)', region: 'sinnoh'),
      _makeDex(id: 'dex_tab', title: '\t=1+1', region: 'unova'),
      _makeDex(id: 'dex_cr', title: '\r=1+1', region: 'kalos'),
      _makeDex(id: 'dex_ws', title: '  =1+1', region: 'alola'),
    ]);

    final result = await backend.exportData(format: 'csv');
    expect(result['format'], 'csv');

    final content = result['content'] as String;
    expect(
      content,
      'dex_id,title,region,caught_count,shiny_count\n'
      'dex_ok,"Kanto Living Dex",kanto,3,1\n'
      '\'=bad_id,"\'=CMD|\' /C calc\'!A0","\'+kanto,1",3,0\n'
      'dex_plus,"\'+1+1",johto,3,0\n'
      'dex_minus,"\'-2+3",hoenn,3,0\n'
      'dex_at,"\'@SUM(1+1)",sinnoh,3,0\n'
      'dex_tab,"\'\t=1+1",unova,3,0\n'
      'dex_cr,"\'\r=1+1",kalos,3,0\n'
      'dex_ws,"\'  =1+1",alola,3,0\n',
    );
  });
}
