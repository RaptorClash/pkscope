/// Centralized, rebrand-safe application identity constants.
///
/// Changing the application name, CLI binary command, environment prefix, or
/// default API port only requires updating this single source of truth.
class AppIdentity {
  AppIdentity._();

  static const String appName = 'PokéVault';
  static const String appSlug = 'pokevault';
  static const String appVersion = '1.7.0';

  static const String cliCommand = 'pokevault';
  static const String tuiCommand = 'pokevault-tui';
  static const String guiWindowsExe = 'PokeVault.exe';
  static const String guiLinuxBin = 'PokeVault';
  static const String guiMacosApp = 'PokeVault.app';

  static const String envPrefix = 'POKEVAULT';
  static const String dbDirEnvVar = '${envPrefix}_DB_DIR';
  static const String apiUrlEnvVar = '${envPrefix}_API_URL';
  static const String tokenEnvVar = '${envPrefix}_TOKEN';
  static const String noColorEnvVar = 'NO_COLOR';

  static const String defaultApiHost = '127.0.0.1';
  static const int defaultApiPort = 59123;

  static const String runtimeSubdir = '.runtime';
  static const String sessionFileName = 'server_session.json';
  static const String customTokenFileName = 'api_custom_token.secret';
  static const String configFileName = 'cli_config.json';
}
