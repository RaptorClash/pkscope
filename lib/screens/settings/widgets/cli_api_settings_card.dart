import 'package:material_ui/material_ui.dart';
import 'package:pokevault_core/pokevault_core.dart';
import 'package:provider/provider.dart';
import '../../../providers/settings_provider.dart';
import '../../../services/api/local_api_lifecycle.dart';
import '../../../services/api/local_api_server.dart';
import '../../../utils/notification_helper.dart';
import '../../../utils/tracker_platform_helper.dart';
import 'settings_helper.dart';

/// Desktop settings card for the authenticated Local Live-API server (custom Host/Port/Security)
/// and CLI/TUI PATH setup.
class CliApiSettingsCard extends StatefulWidget {
  const CliApiSettingsCard({super.key});

  @override
  State<CliApiSettingsCard> createState() => _CliApiSettingsCardState();
}

class _CliApiSettingsCardState extends State<CliApiSettingsCard> {
  final TextEditingController _hostController = TextEditingController();
  final TextEditingController _portController = TextEditingController();
  final TextEditingController _tokenController = TextEditingController();
  bool _allowLanDraft = false;
  bool _initialized = false;

  @override
  void dispose() {
    _hostController.dispose();
    _portController.dispose();
    _tokenController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!TrackerPlatformHelper.isDesktop || TrackerPlatformHelper.isWeb) {
      return const SizedBox.shrink();
    }

    final settings = context.watch<SettingsProvider>();
    final apiLifecycle = LocalApiLifecycle.instance;
    final isDe = settings.currentLanguage.toLowerCase().startsWith('de');

    return ListenableBuilder(
      listenable: apiLifecycle,
      builder: (context, _) {
        if (!_initialized) {
          _initialized = true;
          _hostController.text = apiLifecycle.configuredHost;
          _portController.text = '${apiLifecycle.configuredPort}';
          _allowLanDraft = apiLifecycle.allowLan;
          _tokenController.text = apiLifecycle.customToken;
        }
        final isRunning = apiLifecycle.isRunning;

        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            SettingsHelper.buildSectionHeader(
              context,
              isDe ? 'CLI, TUI & Lokaler Live-Server' : 'CLI, TUI & Local Live API',
              Icons.terminal,
            ),
            Card(
              child: Column(
                children: [
                  SwitchListTile(
                    secondary: Icon(
                      isRunning ? Icons.wifi_tethering : Icons.portable_wifi_off,
                      color: isRunning ? Colors.green : null,
                    ),
                    title: Text(
                      isDe
                          ? 'Lokaler Live-Sync-Server (CLI / TUI / WebSocket)'
                          : 'Local Live Sync Server (CLI / TUI / WebSocket)',
                    ),
                    subtitle: Text(
                      isRunning
                          ? 'http://${apiLifecycle.activeHost}:${apiLifecycle.activePort} (Bearer Token aktiv)'
                          : (isDe
                              ? 'Nur Loopback (127.0.0.1), Token-geschützt'
                              : 'Loopback only (127.0.0.1), token-protected'),
                    ),
                    value: apiLifecycle.enabled,
                    onChanged: (val) => apiLifecycle.setEnabled(val),
                  ),
                  const Divider(height: 1),
                  ListTile(
                    leading: const Icon(Icons.add_to_queue),
                    title: Text(
                      isDe
                          ? 'CLI & TUI zum System-PATH hinzufügen'
                          : 'Add CLI & TUI to System PATH',
                    ),
                    subtitle: Text(
                      isDe
                          ? 'Ermöglicht "${AppIdentity.cliCommand}" und "${AppIdentity.tuiCommand}" in jedem Terminal'
                          : 'Allows running "${AppIdentity.cliCommand}" and "${AppIdentity.tuiCommand}" from any terminal',
                    ),
                    trailing: FilledButton.tonal(
                      onPressed: () async {
                        final dir = PathInstaller.defaultBinDirectory();
                        final result = await PathInstaller.installToUserPath(dir);
                        if (result.success) {
                          NotificationHelper.showSuccess(result.message);
                        } else {
                          NotificationHelper.showError(result.message);
                        }
                      },
                      child: Text(isDe ? 'Installieren' : 'Install'),
                    ),
                  ),
                  const Divider(height: 1),
                  ExpansionTile(
                    leading: const Icon(Icons.security),
                    title: Text(
                      isDe
                          ? 'Netzwerk & Sicherheit (Host IP, Port, Token)'
                          : 'Network & Security (Host IP, Port, Token)',
                    ),
                    subtitle: Text(
                      '${apiLifecycle.configuredHost}:${apiLifecycle.configuredPort} • '
                      '${_allowLanDraft ? (isDe ? 'LAN aktiv' : 'LAN enabled') : (isDe ? 'Standard: 127.0.0.1' : 'Default: 127.0.0.1')}',
                    ),
                    children: [
                      Padding(
                        padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Expanded(
                                  flex: 2,
                                  child: TextField(
                                    controller: _hostController,
                                    decoration: InputDecoration(
                                      labelText: isDe ? 'Bind IP / Host' : 'Bind IP / Host',
                                      hintText: AppIdentity.defaultApiHost,
                                      border: const OutlineInputBorder(),
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: TextField(
                                    controller: _portController,
                                    keyboardType: TextInputType.number,
                                    decoration: InputDecoration(
                                      labelText: isDe ? 'Port (WebSocket & REST)' : 'Port (WS & REST)',
                                      hintText: '${AppIdentity.defaultApiPort}',
                                      border: const OutlineInputBorder(),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 8),
                            SwitchListTile(
                              contentPadding: EdgeInsets.zero,
                              title: Text(
                                isDe
                                    ? 'Zugriff aus lokalem Netzwerk erlauben (0.0.0.0)'
                                    : 'Allow LAN access (0.0.0.0)',
                              ),
                              subtitle: Text(
                                isDe
                                    ? 'Für externe IPs oder LAN-Zugriff ist ein eigener Auth-Token Pflicht.'
                                    : 'Non-loopback IPs or LAN access require a custom auth token.',
                              ),
                              value: _allowLanDraft,
                              onChanged: (v) {
                                setState(() {
                                  _allowLanDraft = v;
                                  if (v && _hostController.text.trim() == AppIdentity.defaultApiHost) {
                                    _hostController.text = '0.0.0.0';
                                  } else if (!v && _hostController.text.trim() == '0.0.0.0') {
                                    _hostController.text = AppIdentity.defaultApiHost;
                                  }
                                });
                              },
                            ),
                            const SizedBox(height: 8),
                            TextField(
                              controller: _tokenController,
                              obscureText: true,
                              decoration: InputDecoration(
                                labelText: isDe
                                    ? 'Eigener Auth-Token (optional für Loopback, Pflicht für LAN/Custom IP)'
                                    : 'Custom Auth Token (optional for loopback, required for LAN/custom IP)',
                                border: const OutlineInputBorder(),
                              ),
                            ),
                            const SizedBox(height: 12),
                            Align(
                              alignment: Alignment.centerRight,
                              child: FilledButton(
                                onPressed: () async {
                                  final host = _hostController.text.trim();
                                  final port = int.tryParse(_portController.text.trim());
                                  if (port == null || port < 1024 || port > 65535) {
                                    NotificationHelper.showWarning(
                                      isDe
                                          ? 'Bitte einen gültigen Port (1024–65535) eingeben.'
                                          : 'Please enter a valid port (1024–65535).',
                                    );
                                    return;
                                  }
                                  if ((_allowLanDraft || !LocalApiServer.isLoopbackHost(host)) &&
                                      _tokenController.text.trim().isEmpty) {
                                    NotificationHelper.showWarning(
                                      isDe
                                          ? 'Für LAN- oder Custom-IP-Zugriff muss ein eigener Token gesetzt werden.'
                                          : 'A custom token is required for LAN or non-loopback IP access.',
                                    );
                                    return;
                                  }
                                  try {
                                    await apiLifecycle.setNetworkConfig(
                                      host: host,
                                      port: port,
                                      allowLan: _allowLanDraft,
                                      customToken: _tokenController.text.trim(),
                                    );
                                    NotificationHelper.showSuccess(
                                      isDe
                                          ? 'Server-Konfiguration (${apiLifecycle.configuredHost}:${apiLifecycle.configuredPort}) gespeichert.'
                                          : 'Server configuration (${apiLifecycle.configuredHost}:${apiLifecycle.configuredPort}) saved.',
                                    );
                                  } catch (e) {
                                    NotificationHelper.showError(e.toString());
                                  }
                                },
                                child: Text(isDe ? 'Speichern & Neustarten' : 'Save & Restart'),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        );
      },
    );
  }
}
