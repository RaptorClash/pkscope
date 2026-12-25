import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pkscope_core/pkscope_core.dart';
import 'package:provider/provider.dart';
import '../../../i18n/strings.g.dart';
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
  bool _obscureToken = true;
  bool _initialized = false;
  bool _isDirty = false;
  String _lastSyncedHost = '';
  int _lastSyncedPort = LocalApiLifecycle.defaultPort;
  bool _lastSyncedAllowLan = false;
  String _lastSyncedToken = '';

  @override
  void dispose() {
    _hostController.dispose();
    _portController.dispose();
    _tokenController.dispose();
    super.dispose();
  }

  void _syncFromLifecycleIfClean(LocalApiLifecycle apiLifecycle) {
    if (_initialized && _isDirty) return;
    final hostChanged = apiLifecycle.configuredHost != _lastSyncedHost;
    final portChanged = apiLifecycle.configuredPort != _lastSyncedPort;
    final lanChanged = apiLifecycle.allowLan != _lastSyncedAllowLan;
    final tokenChanged = apiLifecycle.customToken != _lastSyncedToken;
    if (!_initialized || hostChanged || portChanged || lanChanged || tokenChanged) {
      _initialized = true;
      _lastSyncedHost = apiLifecycle.configuredHost;
      _lastSyncedPort = apiLifecycle.configuredPort;
      _lastSyncedAllowLan = apiLifecycle.allowLan;
      _lastSyncedToken = apiLifecycle.customToken;
      _hostController.text = apiLifecycle.configuredHost;
      _portController.text = '${apiLifecycle.configuredPort}';
      _allowLanDraft = apiLifecycle.allowLan;
      _tokenController.text = apiLifecycle.customToken;
    }
  }

  String _buildTuiConnectCommand(LocalApiLifecycle apiLifecycle) {
    final rawHost = _hostController.text.trim().isNotEmpty
        ? _hostController.text.trim()
        : apiLifecycle.activeHost;
    final port = _portController.text.trim().isNotEmpty
        ? _portController.text.trim()
        : '${apiLifecycle.activePort}';
    final isLoopback =
        !_allowLanDraft && LocalApiServer.isLoopbackHost(rawHost);

    if (isLoopback) {
      final parts = <String>[AppIdentity.tuiCommand];
      if (rawHost != AppIdentity.defaultApiHost) {
        parts.addAll(['--host', rawHost]);
      }
      if (port != '${AppIdentity.defaultApiPort}') {
        parts.addAll(['--port', port]);
      }
      return parts.join(' ');
    }

    final connectHost =
        (rawHost == '0.0.0.0' || rawHost == '::') ? '<LAN-IP>' : rawHost;
    final cmd = '${AppIdentity.tuiCommand} --host $connectHost --port $port';
    final token = _tokenController.text.trim().isNotEmpty
        ? _tokenController.text.trim()
        : apiLifecycle.activeToken;
    if (token.isEmpty) return cmd;

    final isWindows = Theme.of(context).platform == TargetPlatform.windows;
    if (isWindows) {
      final escaped = token.replaceAll("'", "''");
      return "\$env:${AppIdentity.tokenEnvVar}='$escaped'; $cmd";
    }
    final escaped = token.replaceAll("'", "'\\''");
    return "${AppIdentity.tokenEnvVar}='$escaped' $cmd";
  }

  @override
  Widget build(BuildContext context) {
    if (!TrackerPlatformHelper.isDesktop || TrackerPlatformHelper.isWeb) {
      return const SizedBox.shrink();
    }

    context.watch<SettingsProvider>();
    final strings = t.cli_api;
    final apiLifecycle = LocalApiLifecycle.instance;

    return ListenableBuilder(
      listenable: apiLifecycle,
      builder: (context, _) {
        _syncFromLifecycleIfClean(apiLifecycle);
        final isRunning = apiLifecycle.isRunning;
        final draftHost = _hostController.text.trim();
        final showLanWarning = _allowLanDraft ||
            (draftHost.isNotEmpty && !LocalApiServer.isLoopbackHost(draftHost));

        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            SettingsHelper.buildSectionHeader(
              context,
              strings.section_title,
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
                    title: Text(strings.server_title),
                    subtitle: (!isRunning &&
                            apiLifecycle.lastError != null &&
                            apiLifecycle.lastError!.isNotEmpty)
                        ? Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(strings.server_subtitle_stopped),
                              const SizedBox(height: 2),
                              Text(
                                apiLifecycle.lastError!,
                                style: TextStyle(
                                  color: Theme.of(context).colorScheme.error,
                                  fontSize: 12,
                                ),
                              ),
                            ],
                          )
                        : Text(
                            isRunning
                                ? strings.server_subtitle_running
                                    .replaceAll('{host}', apiLifecycle.activeHost)
                                    .replaceAll('{port}', '${apiLifecycle.activePort}')
                                : strings.server_subtitle_stopped,
                          ),
                    value: apiLifecycle.enabled,
                    onChanged: (val) => apiLifecycle.setEnabled(val),
                  ),
                  const Divider(height: 1),
                  ListTile(
                    leading: const Icon(Icons.add_to_queue),
                    title: Text(strings.path_title),
                    subtitle: Text(
                      strings.path_subtitle
                          .replaceAll('{cli}', AppIdentity.cliCommand)
                          .replaceAll('{tui}', AppIdentity.tuiCommand),
                    ),
                    trailing: Wrap(
                      spacing: 8,
                      children: [
                        FilledButton.tonal(
                          onPressed: () async {
                            final dir = PathInstaller.defaultBinDirectory();
                            final result = await PathInstaller.installToUserPath(dir);
                            if (result.success) {
                              NotificationHelper.showSuccess(result.message);
                            } else {
                              NotificationHelper.showError(result.message);
                            }
                          },
                          child: Text(strings.install_button),
                        ),
                        OutlinedButton(
                          onPressed: () async {
                            final dir = PathInstaller.defaultBinDirectory();
                            final result = await PathInstaller.uninstallFromUserPath(dir);
                            if (result.success) {
                              NotificationHelper.showSuccess(result.message);
                            } else {
                              NotificationHelper.showError(result.message);
                            }
                          },
                          child: Text(strings.uninstall_button),
                        ),
                      ],
                    ),
                  ),
                  const Divider(height: 1),
                  ExpansionTile(
                    leading: const Icon(Icons.security),
                    title: Text(strings.network_title),
                    subtitle: Text(
                      strings.network_subtitle
                          .replaceAll('{host}', apiLifecycle.configuredHost)
                          .replaceAll('{port}', '${apiLifecycle.configuredPort}')
                          .replaceAll(
                            '{mode}',
                            _allowLanDraft
                                ? strings.network_mode_lan
                                : strings.network_mode_default,
                          ),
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
                                    key: const Key('cli_api_host_field'),
                                    controller: _hostController,
                                    onChanged: (_) => setState(() => _isDirty = true),
                                    decoration: InputDecoration(
                                      labelText: strings.bind_host_label,
                                      hintText: AppIdentity.defaultApiHost,
                                      border: const OutlineInputBorder(),
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: TextField(
                                    key: const Key('cli_api_port_field'),
                                    controller: _portController,
                                    keyboardType: TextInputType.number,
                                    onChanged: (_) => setState(() => _isDirty = true),
                                    decoration: InputDecoration(
                                      labelText: strings.port_label,
                                      hintText: '${LocalApiLifecycle.defaultPort}',
                                      border: const OutlineInputBorder(),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 8),
                            SwitchListTile(
                              key: const Key('cli_api_allow_lan_switch'),
                              contentPadding: EdgeInsets.zero,
                              title: Text(strings.allow_lan_title),
                              subtitle: Text(strings.allow_lan_subtitle),
                              value: _allowLanDraft,
                              onChanged: (v) {
                                setState(() {
                                  _isDirty = true;
                                  _allowLanDraft = v;
                                  if (v && _hostController.text.trim() == AppIdentity.defaultApiHost) {
                                    _hostController.text = '0.0.0.0';
                                  } else if (!v && _hostController.text.trim() == '0.0.0.0') {
                                    _hostController.text = AppIdentity.defaultApiHost;
                                  }
                                });
                              },
                            ),
                            if (showLanWarning) ...[
                              const SizedBox(height: 4),
                              Container(
                                padding: const EdgeInsets.all(10),
                                decoration: BoxDecoration(
                                  color: Theme.of(context).colorScheme.errorContainer.withValues(alpha: 0.45),
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                child: Row(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Icon(
                                      Icons.warning_amber_rounded,
                                      size: 18,
                                      color: Theme.of(context).colorScheme.error,
                                    ),
                                    const SizedBox(width: 8),
                                    Expanded(
                                      child: Text(
                                        strings.lan_http_warning,
                                        style: TextStyle(
                                          fontSize: 12,
                                          color: Theme.of(context).colorScheme.onErrorContainer,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                            const SizedBox(height: 8),
                            TextField(
                              key: const Key('cli_api_token_field'),
                              controller: _tokenController,
                              obscureText: _obscureToken,
                              onChanged: (_) => setState(() => _isDirty = true),
                              decoration: InputDecoration(
                                labelText: strings.custom_token_label,
                                border: const OutlineInputBorder(),
                                suffixIcon: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    IconButton(
                                      key: const Key('cli_api_toggle_token_visibility'),
                                      tooltip: strings.toggle_token_visibility_tooltip,
                                      icon: Icon(
                                        _obscureToken ? Icons.visibility : Icons.visibility_off,
                                      ),
                                      onPressed: () {
                                        setState(() => _obscureToken = !_obscureToken);
                                      },
                                    ),
                                    IconButton(
                                      key: const Key('cli_api_generate_token'),
                                      tooltip: strings.generate_token_tooltip,
                                      icon: const Icon(Icons.key),
                                      onPressed: () {
                                        setState(() {
                                          _isDirty = true;
                                          _tokenController.text =
                                              ServerSessionStore.generateSecureToken();
                                        });
                                      },
                                    ),
                                  ],
                                ),
                              ),
                            ),
                            const SizedBox(height: 12),
                            Wrap(
                              spacing: 8,
                              runSpacing: 8,
                              alignment: WrapAlignment.end,
                              children: [
                                OutlinedButton.icon(
                                  key: const Key('cli_api_copy_tui_command'),
                                  icon: const Icon(Icons.content_copy, size: 18),
                                  label: Text(strings.copy_tui_command),
                                  onPressed: () async {
                                    final cmd = _buildTuiConnectCommand(apiLifecycle);
                                    await Clipboard.setData(ClipboardData(text: cmd));
                                    NotificationHelper.showSuccess(strings.tui_command_copied);
                                  },
                                ),
                                FilledButton(
                                  onPressed: () async {
                                    final host = _hostController.text.trim();
                                    final port = int.tryParse(_portController.text.trim());
                                    if (port == null || port < 1024 || port > 65535) {
                                      NotificationHelper.showWarning(
                                        strings.invalid_port_warning,
                                      );
                                      return;
                                    }
                                    if ((_allowLanDraft || !LocalApiServer.isLoopbackHost(host)) &&
                                        _tokenController.text.trim().isEmpty) {
                                      NotificationHelper.showWarning(
                                        strings.token_required_warning,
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
                                      if (mounted) {
                                        setState(() {
                                          _isDirty = false;
                                          _lastSyncedHost = apiLifecycle.configuredHost;
                                          _lastSyncedPort = apiLifecycle.configuredPort;
                                          _lastSyncedAllowLan = apiLifecycle.allowLan;
                                          _lastSyncedToken = apiLifecycle.customToken;
                                        });
                                      }
                                      NotificationHelper.showSuccess(
                                        strings.config_saved_success
                                            .replaceAll('{host}', apiLifecycle.configuredHost)
                                            .replaceAll('{port}', '${apiLifecycle.configuredPort}'),
                                      );
                                    } catch (e) {
                                      NotificationHelper.showError(e.toString());
                                    }
                                  },
                                  child: Text(strings.save_and_restart),
                                ),
                              ],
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
