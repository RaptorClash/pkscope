import 'package:pokevault_core/pokevault_core.dart';
import 'package:test/test.dart';

void main() {
  group('AppIdentity', () {
    test('provides centralized non-empty rebrand-safe constants', () {
      expect(AppIdentity.appName, isNotEmpty);
      expect(AppIdentity.cliCommand, isNotEmpty);
      expect(AppIdentity.tuiCommand, isNotEmpty);
      expect(AppIdentity.envPrefix, isNotEmpty);
      expect(AppIdentity.defaultApiHost, '127.0.0.1');
      expect(AppIdentity.defaultApiPort, inInclusiveRange(1024, 65535));
      expect(AppIdentity.dbDirEnvVar, '${AppIdentity.envPrefix}_DB_DIR');
      expect(AppIdentity.apiUrlEnvVar, '${AppIdentity.envPrefix}_API_URL');
      expect(AppIdentity.tokenEnvVar, '${AppIdentity.envPrefix}_TOKEN');
    });
  });

  group('CliConfig & Alias Validation', () {
    const builtIns = {
      'dex',
      'folder',
      'search',
      'mark',
      'shiny',
      'export',
      'sync',
      'config',
      'alias',
      'calc',
      'guide',
      'tracker',
      'shell',
      'gui',
      'tui',
      'install-path',
      'uninstall-path',
      'help',
    };

    test('default config values are safe and consistent', () {
      final cfg = CliConfig.defaults();
      expect(cfg.tuiStyle, TuiStyle.modern);
      expect(cfg.tuiMouseEnabled, isTrue);
      expect(cfg.tuiPixelArtEnabled, isTrue);
      expect(cfg.defaultOutputJson, isFalse);
      expect(cfg.uiLanguage, 'de');
      expect(cfg.pokemonLanguage, 'auto');
      expect(cfg.aliases, isEmpty);
    });

    test('round-trips JSON serialization losslessly', () {
      final cfg = CliConfig(
        tuiStyle: TuiStyle.classic,
        tuiMouseEnabled: false,
        tuiPixelArtEnabled: false,
        defaultOutputJson: true,
        uiLanguage: 'en',
        pokemonLanguage: 'ja',
        aliases: {'f': 'mark --caught', 's': 'shiny inc'},
      );

      final parsed = CliConfig.fromJson(cfg.toJson());
      expect(parsed.tuiStyle, TuiStyle.classic);
      expect(parsed.tuiMouseEnabled, isFalse);
      expect(parsed.tuiPixelArtEnabled, isFalse);
      expect(parsed.defaultOutputJson, isTrue);
      expect(parsed.uiLanguage, 'en');
      expect(parsed.pokemonLanguage, 'ja');
      expect(parsed.aliases, {'f': 'mark --caught', 's': 'shiny inc'});
    });

    test('rejects invalid aliases, built-in collisions, duplicates, and loops', () {
      final cfg = CliConfig.defaults();

      expect(
        () => cfg.addAlias('', 'mark --caught', builtIns),
        throwsArgumentError,
      );
      expect(
        () => cfg.addAlias('bad name', 'mark --caught', builtIns),
        throwsArgumentError,
      );
      expect(
        () => cfg.addAlias('mark', 'dex list', builtIns),
        throwsArgumentError,
      );
      expect(
        () => cfg.addAlias('MARK', 'dex list', builtIns),
        throwsArgumentError,
      );

      // Valid add
      cfg.addAlias('f', 'mark --caught', builtIns);
      expect(cfg.aliases['f'], 'mark --caught');

      // Duplicate without overwrite fails
      expect(
        () => cfg.addAlias('f', 'dex list', builtIns),
        throwsStateError,
      );

      // Duplicate with overwrite succeeds
      cfg.addAlias('f', 'mark --caught --shiny', builtIns, overwrite: true);
      expect(cfg.aliases['f'], 'mark --caught --shiny');

      // Self-referencing / cycle fails
      expect(
        () => cfg.addAlias('self', 'self --foo', builtIns),
        throwsArgumentError,
      );
      expect(
        () => cfg.addAlias('a', 'b --x', builtIns),
        returnsNormally,
      );
      expect(
        () => cfg.addAlias('b', 'a --y', builtIns),
        throwsArgumentError,
      );
    });

    test('expands aliases cleanly and forwards remaining parameters', () {
      final cfg = CliConfig(
        aliases: {
          'f': 'mark --dex main --caught',
          'inc': 'shiny inc --step 2',
        },
      );

      expect(
        cfg.resolveCommandArgs(['f', '--pokemon', '25', '--shiny']),
        ['mark', '--dex', 'main', '--caught', '--pokemon', '25', '--shiny'],
      );
      expect(
        cfg.resolveCommandArgs(['dex', 'list']),
        ['dex', 'list'],
      );
      expect(cfg.resolveCommandArgs([]), isEmpty);
    });
  });
}
