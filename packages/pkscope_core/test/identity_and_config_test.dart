import 'package:universal_io/io.dart';
import 'package:path/path.dart' as p;
import 'package:pkscope_core/pkscope_core.dart';
import 'package:test/test.dart';

void main() {
  group('AppIdentity', () {
    test('provides centralized non-empty rebrand-safe constants', () {
      expect(AppIdentity.appName, 'PKScope');
      expect(AppIdentity.devAppName, 'PKScope Dev');
      expect(AppIdentity.appSlug, 'pkscope');
      expect(AppIdentity.cliCommand, 'pkscope');
      expect(AppIdentity.tuiCommand, 'pkscope-tui');
      expect(AppIdentity.guiWindowsExe, 'PKScope.exe');
      expect(AppIdentity.guiLinuxBin, 'PKScope');
      expect(AppIdentity.guiMacosApp, 'PKScope.app');
      expect(AppIdentity.envPrefix, 'PKSCOPE');
      expect(AppIdentity.defaultApiHost, '127.0.0.1');
      expect(AppIdentity.defaultApiPort, inInclusiveRange(1024, 65535));
      expect(AppIdentity.defaultDevApiPort, 59124);
      expect(AppIdentity.defaultDevApiPort, isNot(AppIdentity.defaultApiPort));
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
      expect(cfg.tuiPixelArtMode, TuiPixelArtMode.emblem);
      expect(cfg.tuiPixelArtEnabled, isTrue);
      expect(cfg.defaultOutputJson, isFalse);
      expect(cfg.uiLanguage, 'de');
      expect(cfg.pokemonLanguage, 'auto');
      expect(cfg.aliases, isEmpty);
    });

    test('round-trips JSON serialization losslessly including TuiPixelArtMode', () {
      final cfg = CliConfig(
        tuiStyle: TuiStyle.classic,
        tuiMouseEnabled: false,
        tuiPixelArtMode: TuiPixelArtMode.sprites,
        defaultOutputJson: true,
        uiLanguage: 'en',
        pokemonLanguage: 'ja',
        aliases: {'f': 'mark --caught', 's': 'shiny inc'},
      );

      final json = cfg.toJson();
      expect(json['tuiPixelArtMode'], 'sprites');
      expect(json['tuiPixelArtEnabled'], isTrue);

      final parsed = CliConfig.fromJson(json);
      expect(parsed.tuiStyle, TuiStyle.classic);
      expect(parsed.tuiMouseEnabled, isFalse);
      expect(parsed.tuiPixelArtMode, TuiPixelArtMode.sprites);
      expect(parsed.tuiPixelArtEnabled, isTrue);
      expect(parsed.defaultOutputJson, isTrue);
      expect(parsed.uiLanguage, 'en');
      expect(parsed.pokemonLanguage, 'ja');
      expect(parsed.aliases, {'f': 'mark --caught', 's': 'shiny inc'});
    });

    test('maintains backward compatibility with legacy tuiPixelArtEnabled JSON flag', () {
      final legacyOff = CliConfig.fromJson({'tuiPixelArtEnabled': false});
      expect(legacyOff.tuiPixelArtMode, TuiPixelArtMode.off);
      expect(legacyOff.tuiPixelArtEnabled, isFalse);

      final legacyOn = CliConfig.fromJson({'tuiPixelArtEnabled': true});
      expect(legacyOn.tuiPixelArtMode, TuiPixelArtMode.emblem);
      expect(legacyOn.tuiPixelArtEnabled, isTrue);

      final cfg = CliConfig.defaults();
      cfg.tuiPixelArtEnabled = false;
      expect(cfg.tuiPixelArtMode, TuiPixelArtMode.off);
      cfg.tuiPixelArtEnabled = true;
      expect(cfg.tuiPixelArtMode, TuiPixelArtMode.emblem);
      expect(TuiPixelArtMode.fromId('sprites'), TuiPixelArtMode.sprites);
      expect(TuiPixelArtMode.fromId('unknown'), TuiPixelArtMode.emblem);
    });

    test('CoreI18n resolves DE and EN filter and modal keys cleanly', () {
      expect(CoreI18n.tr('de', 'filter_all'), isNot('filter_all'));
      expect(CoreI18n.tr('de', 'filter_caught'), isNot('filter_caught'));
      expect(CoreI18n.tr('de', 'filter_missing'), isNot('filter_missing'));
      expect(CoreI18n.tr('de', 'filter_shiny'), isNot('filter_shiny'));
      expect(CoreI18n.tr('de', 'modal_create_dex'), isNot('modal_create_dex'));
      expect(CoreI18n.tr('en', 'modal_create_dex'), isNot('modal_create_dex'));
      expect(CoreI18n.tr('en', 'btn_confirm'), isNot('btn_confirm'));
      expect(CoreI18n.tr('en', 'btn_cancel'), isNot('btn_cancel'));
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

  group('PathInstaller', () {
    test('ensureShellProfileExportsLocalBin appends ~/.local/bin export idempotently', () async {
      final tmp = await Directory.systemTemp.createTemp('pokevault_path_test_');
      addTearDown(() => tmp.delete(recursive: true));

      final zshrc = File(p.join(tmp.path, '.zshrc'));
      await zshrc.writeAsString('# Existing config\nexport LANG=en_US.UTF-8\n');

      final added = PathInstaller.ensureShellProfileExportsLocalBin(
        profileFile: zshrc,
        localBinDir: '/Users/tester/.local/bin',
        currentPathEnv: '/usr/bin:/bin',
      );
      expect(added, isTrue);
      final firstContent = await zshrc.readAsString();
      expect(firstContent, contains(r'export PATH="$HOME/.local/bin:$PATH"'));

      // Second invocation must be idempotent
      final addedAgain = PathInstaller.ensureShellProfileExportsLocalBin(
        profileFile: zshrc,
        localBinDir: '/Users/tester/.local/bin',
        currentPathEnv: '/usr/bin:/bin',
      );
      expect(addedAgain, isFalse);
      expect(await zshrc.readAsString(), firstContent);

      // Already in PATH -> do not touch profile
      final freshProfile = File(p.join(tmp.path, '.zshrc_fresh'));
      final skipped = PathInstaller.ensureShellProfileExportsLocalBin(
        profileFile: freshProfile,
        localBinDir: '/Users/tester/.local/bin',
        currentPathEnv: '/Users/tester/.local/bin:/usr/bin',
      );
      expect(skipped, isFalse);
      expect(freshProfile.existsSync(), isFalse);
    });

    test('ensureShellProfileExportsLocalBin works idempotently for Linux .bashrc and .profile', () async {
      final tmp = await Directory.systemTemp.createTemp('pokevault_linux_path_');
      addTearDown(() => tmp.delete(recursive: true));

      final bashrc = File(p.join(tmp.path, '.bashrc'));
      await bashrc.writeAsString('# ~/.bashrc\n');
      expect(
        PathInstaller.ensureShellProfileExportsLocalBin(
          profileFile: bashrc,
          localBinDir: '/home/tester/.local/bin',
          currentPathEnv: '/usr/local/bin:/usr/bin',
        ),
        isTrue,
      );
      expect(
        PathInstaller.ensureShellProfileExportsLocalBin(
          profileFile: bashrc,
          localBinDir: '/home/tester/.local/bin',
          currentPathEnv: '/usr/local/bin:/usr/bin',
        ),
        isFalse,
      );
      expect(
        await bashrc.readAsString(),
        contains(r'export PATH="$HOME/.local/bin:$PATH"'),
      );
    });

    test('defaultBinDirectory prefers <exeDir>/bin when CLI/TUI binaries exist inside bin/', () async {
      final tmp = await Directory.systemTemp.createTemp('pokevault_bindir_test_');
      addTearDown(() => tmp.delete(recursive: true));

      final guiExe = File(p.join(tmp.path, 'PKScope.exe'))..writeAsStringSync('');
      expect(
        p.normalize(PathInstaller.defaultBinDirectory(executablePath: guiExe.path)),
        p.normalize(tmp.path),
      );

      final binDir = Directory(p.join(tmp.path, 'bin'))..createSync();
      File(p.join(binDir.path, AppIdentity.cliCommand)).writeAsStringSync('');
      expect(
        p.normalize(PathInstaller.defaultBinDirectory(executablePath: guiExe.path)),
        p.normalize(binDir.path),
      );
    });

    test('ensureShellProfileExportsLocalBin ignores commented-out PATH lines', () async {
      final tmp = await Directory.systemTemp.createTemp('pokevault_comment_path_');
      addTearDown(() => tmp.delete(recursive: true));

      final profile = File(p.join(tmp.path, '.zshrc'));
      await profile.writeAsString(
        '# export PATH="\$HOME/.local/bin:\$PATH"\nexport LANG=en_US.UTF-8\n',
      );

      final added = PathInstaller.ensureShellProfileExportsLocalBin(
        profileFile: profile,
        localBinDir: '/Users/tester/.local/bin',
        currentPathEnv: '/usr/bin:/bin',
      );
      expect(added, isTrue);
      final content = await profile.readAsString();
      expect(content, contains('# Added by PKScope CLI'));
      expect(content, contains(r'export PATH="$HOME/.local/bin:$PATH"'));
    });

    test('ensureShellProfileExportsLocalBin treats legacy PokéVault CLI marker as already installed', () async {
      final tmp = await Directory.systemTemp.createTemp('pkscope_legacy_marker_');
      addTearDown(() => tmp.delete(recursive: true));

      final legacyProfile = File(p.join(tmp.path, '.bashrc'));
      const legacyContent = '# Added by PokéVault CLI\nexport PATH="\$HOME/.local/bin:\$PATH"\n';
      await legacyProfile.writeAsString(legacyContent);

      final added = PathInstaller.ensureShellProfileExportsLocalBin(
        profileFile: legacyProfile,
        localBinDir: '/home/tester/.local/bin',
        currentPathEnv: '/usr/bin:/bin',
      );
      expect(added, isFalse);
      expect(await legacyProfile.readAsString(), legacyContent);
    });
  });

  group('buildPokemonUniqueId', () {
    test('builds canonical uniqueId for normal, forms, genders, and omitNormalSuffix', () {
      expect(buildPokemonUniqueId(pokemonId: 25), '25_normal');
      expect(buildPokemonUniqueId(pokemonId: 25, form: '  '), '25_normal');
      expect(buildPokemonUniqueId(pokemonId: 25, form: 'alola'), '25_alola');
      expect(
        buildPokemonUniqueId(pokemonId: 25, form: 'alola', gender: 'f'),
        '25_alola_f',
      );
      expect(
        buildPokemonUniqueId(pokemonId: 25, form: 'normal', gender: 'm'),
        '25_normal_m',
      );
      expect(
        buildPokemonUniqueId(pokemonId: 25, omitNormalSuffix: true),
        '25',
      );
      expect(
        buildPokemonUniqueId(pokemonId: 25, form: 'alola', omitNormalSuffix: true),
        '25_alola',
      );
    });
  });
}
