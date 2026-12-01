import 'package:pokevault_core/pokevault_core.dart';
import 'package:universal_io/io.dart';

/// Resolved API connection overrides for launching `pokevault-tui`.
class TuiConnectionOptions {
  final Uri? overrideUri;
  final String? overrideToken;

  const TuiConnectionOptions({
    this.overrideUri,
    this.overrideToken,
  });
}

/// Resolves TUI connection overrides using strict precedence:
/// - Host/Port: explicit `--host` / `--port` flags, defaulting the missing half to [AppIdentity].
/// - Token: explicit `--token` > `POKEVAULT_TOKEN` environment variable > `null` (session auto-discovery).
TuiConnectionOptions resolveTuiConnectionOptions({
  String? hostOpt,
  String? portOpt,
  String? tokenOpt,
  Map<String, String>? environment,
}) {
  final trimmedHost = hostOpt?.trim() ?? '';
  final parsedPort = int.tryParse((portOpt ?? '').trim());
  final overrideUri = (trimmedHost.isNotEmpty || parsedPort != null)
      ? Uri(
          scheme: 'http',
          host: trimmedHost.isNotEmpty ? trimmedHost : AppIdentity.defaultApiHost,
          port: parsedPort ?? AppIdentity.defaultApiPort,
        )
      : null;

  final env = environment ?? Platform.environment;
  final explicitToken = tokenOpt?.trim() ?? '';
  final envToken = (env[AppIdentity.tokenEnvVar] ?? '').trim();
  final overrideToken = explicitToken.isNotEmpty
      ? explicitToken
      : (envToken.isNotEmpty ? envToken : null);

  return TuiConnectionOptions(
    overrideUri: overrideUri,
    overrideToken: overrideToken,
  );
}
