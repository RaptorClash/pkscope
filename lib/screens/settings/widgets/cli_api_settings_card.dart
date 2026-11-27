import 'package:material_ui/material_ui.dart';
import 'package:pokevault_core/pokevault_core.dart';
import 'package:provider/provider.dart';
import '../../../providers/settings_provider.dart';
import '../../../services/api/local_api_lifecycle.dart';
import '../../../utils/notification_helper.dart';
import '../../../utils/tracker_platform_helper.dart';
import 'settings_helper.dart';

/// Desktop settings card for the authenticated Local Live-API server and CLI/TUI PATH setup.
class CliApiSettingsCard extends StatefulWidget {
  const CliApiSettingsCard({super.key});

  @override
  State<CliApiSettingsCard> createState() => _CliApiSettingsCardState();
}

class _CliApiSettingsCardState extends State<CliApiSettingsCard> {
  final TextEditingController _tokenController = TextEditingController();
  bool _allowLanDraft = false;
  bool _initialized = false;

  @override
  void dispose() {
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
                          ? 'Lokaler Live-Sync-Server (CLI / TUI / Lua)'
                          : 'Local Live Sync Server (CLI / TUI / Lua)',
                    ),
                    subtitle: Text(
                      isRunning
                          ? 'http://${AppIdentity.defaultApiHost}:${apiLifecycle.activePort} (Bearer Token aktiv)'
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
                          ? 'Erweiterte Server-Sicherheit (LAN)'
                          : 'Advanced Server Security (LAN)',
                    ),
                    subtitle: Text(
                      _allowLanDraft
                          ? (isDe
                              ? 'LAN-Zugriff aktiv (eigener Token Pflicht)'
                              : 'LAN access enabled (custom token required)')
                          : (isDe
                              ? 'Sicherer Standard: nur 127.0.0.1'
                              : 'Secure default: 127.0.0.1 only'),
                    ),
                    children: [
                      Padding(
                        padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            SwitchListTile(
                              contentPadding: EdgeInsets.zero,
                              title: Text(
                                isDe
                                    ? 'Zugriff aus lokalem Netzwerk erlauben (0.0.0.0)'
                                    : 'Allow LAN access (0.0.0.0)',
                              ),
                              subtitle: Text(
                                isDe
                                    ? 'Nur aktivieren, wenn externe Geräte zugreifen sollen. Benötigt einen eigenen Auth-Token.'
                                    : 'Enable only if remote devices need access. Requires a custom auth token.',
                              ),
                              value: _allowLanDraft,
                              onChanged: (v) => setState(() => _allowLanDraft = v),
                            ),
                            const SizedBox(height: 8),
                            TextField(
                              controller: _tokenController,
                              obscureText: true,
                              decoration: InputDecoration(
                                labelText: isDe
                                    ? 'Eigener Auth-Token (optional für Loopback, Pflicht für LAN)'
                                    : 'Custom Auth Token (optional for loopback, required for LAN)',
                                border: const OutlineInputBorder(),
                              ),
                            ),
                            const SizedBox(height: 12),
                            Align(
                              alignment: Alignment.centerRight,
                              child: FilledButton(
                                onPressed: () async {
                                  if (_allowLanDraft &&
                                      _tokenController.text.trim().isEmpty) {
                                    NotificationHelper.showWarning(
                                      isDe
                                          ? 'Für LAN-Zugriff muss ein eigener Token gesetzt werden.'
                                          : 'A custom token is required for LAN access.',
                                    );
                                    return;
                                  }
                                  await apiLifecycle.setSecurity(
                                    allowLan: _allowLanDraft,
                                    customToken: _tokenController.text.trim(),
                                  );
                                  NotificationHelper.showSuccess(
                                    isDe
                                        ? 'Server-Sicherheit gespeichert.'
                                        : 'Server security saved.',
                                  );
                                },
                                child: Text(isDe ? 'Speichern' : 'Save'),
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
