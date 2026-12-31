import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pkscope_core/pkscope_core.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../../i18n/strings.g.dart';
import '../../../providers/settings_provider.dart';
import '../../../providers/shiny_hunt_provider.dart';
import '../../../services/api/local_api_lifecycle.dart';
import '../../../services/api/local_api_server.dart';
import '../../../services/api/overlay/overlay_presets.dart';
import '../../../utils/notification_helper.dart';
import '../../../utils/tracker_platform_helper.dart';
import 'settings_helper.dart';

/// Desktop settings card for the authenticated Local Live-API server (custom Host/Port/Security),
/// OBS Browser-Source overlay controls, and CLI/TUI PATH setup.
class CliApiSettingsCard extends StatefulWidget {
  final Future<bool> Function(Uri uri)? onOpenOverlayStudio;

  const CliApiSettingsCard({
    super.key,
    this.onOpenOverlayStudio,
  });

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
  String _selectedOverlayProfileId = OverlayPresets.defaultProfileId;
  String _selectedOverlayHuntId = 'auto';
  List<String> _lanIps = const [];
  bool _lanIpsLoaded = false;

  @override
  void dispose() {
    _hostController.dispose();
    _portController.dispose();
    _tokenController.dispose();
    super.dispose();
  }

  void _ensureLanIpsLoaded(bool shouldLoad, LocalApiLifecycle apiLifecycle) {
    if (!shouldLoad || _lanIpsLoaded) return;
    _lanIpsLoaded = true;
    apiLifecycle.detectLocalLanIpv4Addresses().then((ips) {
      if (mounted && ips.isNotEmpty) {
        setState(() => _lanIps = ips);
      }
    });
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
    final strings = Translations.of(context).cli_api;
    final apiLifecycle = LocalApiLifecycle.instance;

    return ListenableBuilder(
      listenable: apiLifecycle,
      builder: (context, _) {
        _syncFromLifecycleIfClean(apiLifecycle);
        final isRunning = apiLifecycle.isRunning;
        final draftHost = _hostController.text.trim();
        final showLanWarning = _allowLanDraft ||
            (draftHost.isNotEmpty && !LocalApiServer.isLoopbackHost(draftHost));
        final isActiveLanMode = apiLifecycle.allowLan ||
            !LocalApiServer.isLoopbackHost(apiLifecycle.configuredHost);
        final tokenTrimmed = _tokenController.text.trim();
        final showTokenLengthError = showLanWarning &&
            tokenTrimmed.isNotEmpty &&
            !LocalApiServer.isLanTokenValid(tokenTrimmed);
        final tokenMinLengthError = strings.token_min_length_warning
            .replaceAll('{min}', '${LocalApiServer.minLanTokenLength}');
        final colorScheme = Theme.of(context).colorScheme;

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
                                  color: colorScheme.error,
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
                  if (apiLifecycle.enabled && isActiveLanMode)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                      child: Container(
                        key: const Key('cli_api_collapsed_lan_warning'),
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: colorScheme.errorContainer.withValues(alpha: 0.45),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Icon(
                              Icons.warning_amber_rounded,
                              size: 18,
                              color: colorScheme.error,
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                strings.lan_http_warning,
                                style: TextStyle(
                                  fontSize: 12,
                                  color: colorScheme.onErrorContainer,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  const Divider(height: 1),
                  LayoutBuilder(
                    builder: (context, constraints) {
                      final buttons = Wrap(
                        spacing: 8,
                        runSpacing: 8,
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
                      );
                      if (constraints.maxWidth < 460) {
                        return Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  const Icon(Icons.add_to_queue),
                                  const SizedBox(width: 16),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          strings.path_title,
                                          style: Theme.of(context).textTheme.bodyLarge,
                                        ),
                                        const SizedBox(height: 2),
                                        Text(
                                          strings.path_subtitle
                                              .replaceAll('{cli}', AppIdentity.cliCommand)
                                              .replaceAll('{tui}', AppIdentity.tuiCommand),
                                          style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                                                color: colorScheme.onSurfaceVariant,
                                              ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 10),
                              buttons,
                            ],
                          ),
                        );
                      }
                      return ListTile(
                        leading: const Icon(Icons.add_to_queue),
                        title: Text(strings.path_title),
                        subtitle: Text(
                          strings.path_subtitle
                              .replaceAll('{cli}', AppIdentity.cliCommand)
                              .replaceAll('{tui}', AppIdentity.tuiCommand),
                        ),
                        trailing: buttons,
                      );
                    },
                  ),
                  const Divider(height: 1),
                  ExpansionTile(
                    leading: const Icon(Icons.security),
                    title: Wrap(
                      spacing: 8,
                      runSpacing: 4,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Text(strings.network_title),
                        if (showLanWarning || isActiveLanMode)
                          Container(
                            key: const Key('cli_api_lan_http_badge'),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: colorScheme.errorContainer,
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  Icons.warning_amber_rounded,
                                  size: 14,
                                  color: colorScheme.error,
                                ),
                                const SizedBox(width: 4),
                                Text(
                                  strings.lan_http_badge,
                                  style: TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w600,
                                    color: colorScheme.onErrorContainer,
                                  ),
                                ),
                              ],
                            ),
                          ),
                      ],
                    ),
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
                                  color: colorScheme.errorContainer.withValues(alpha: 0.45),
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                child: Row(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Icon(
                                      Icons.warning_amber_rounded,
                                      size: 18,
                                      color: colorScheme.error,
                                    ),
                                    const SizedBox(width: 8),
                                    Expanded(
                                      child: Text(
                                        strings.lan_http_warning,
                                        style: TextStyle(
                                          fontSize: 12,
                                          color: colorScheme.onErrorContainer,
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
                                errorText: showTokenLengthError ? tokenMinLengthError : null,
                                errorMaxLines: 2,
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
                                    final token = _tokenController.text.trim();
                                    if (_allowLanDraft || !LocalApiServer.isLoopbackHost(host)) {
                                      if (token.isEmpty) {
                                        NotificationHelper.showWarning(
                                          strings.token_required_warning,
                                        );
                                        return;
                                      }
                                      if (!LocalApiServer.isLanTokenValid(token)) {
                                        NotificationHelper.showWarning(tokenMinLengthError);
                                        return;
                                      }
                                    }
                                    try {
                                      await apiLifecycle.setNetworkConfig(
                                        host: host,
                                        port: port,
                                        allowLan: _allowLanDraft,
                                        customToken: token,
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
                  const Divider(height: 1),
                  _buildOverlaySection(context, apiLifecycle, colorScheme),
                ],
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _buildOverlaySection(
    BuildContext context,
    LocalApiLifecycle apiLifecycle,
    ColorScheme colorScheme,
  ) {
    final strings = Translations.of(context).cli_api;
    final isRunning = apiLifecycle.isRunning;
    final isLanActive = isRunning &&
        (apiLifecycle.allowLan ||
            !LocalApiServer.isLoopbackHost(apiLifecycle.configuredHost));
    _ensureLanIpsLoaded(isLanActive, apiLifecycle);
    final profiles = apiLifecycle.overlayProfiles;
    final hasSelected = profiles.any((p) => p.id == _selectedOverlayProfileId);
    final activeProfile = hasSelected
        ? profiles.firstWhere((p) => p.id == _selectedOverlayProfileId)
        : (profiles.isNotEmpty ? profiles.first : null);
    final activeProfileId = activeProfile?.id ?? OverlayPresets.defaultProfileId;

    List<ShinyHunt> availableHunts = const [];
    try {
      final huntProvider = Provider.of<ShinyHuntProvider?>(context);
      if (huntProvider != null) {
        availableHunts = huntProvider.hunts
            .where((h) => h.deletedAt == 0 && !h.isCompleted)
            .toList();
      }
    } catch (_) {}
    final hasSelectedHunt = _selectedOverlayHuntId == 'auto' ||
        availableHunts.any((h) => h.id == _selectedOverlayHuntId);
    final activeHuntId = hasSelectedHunt ? _selectedOverlayHuntId : 'auto';

    return Padding(
      key: const Key('cli_api_overlay_section'),
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(Icons.live_tv_rounded, color: colorScheme.primary),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      strings.overlay_title,
                      style: Theme.of(context).textTheme.bodyLarge,
                    ),
                    const SizedBox(height: 2),
                    Text(
                      strings.overlay_subtitle,
                      style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                            color: colorScheme.onSurfaceVariant,
                          ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          if (!isRunning) ...[
            const SizedBox(height: 10),
            Container(
              key: const Key('cli_api_overlay_stopped_warning'),
              width: double.infinity,
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: colorScheme.errorContainer.withValues(alpha: 0.45),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(
                    Icons.info_outline_rounded,
                    size: 18,
                    color: colorScheme.error,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      strings.overlay_server_stopped_warning,
                      style: TextStyle(
                        fontSize: 12,
                        color: colorScheme.onErrorContainer,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
          const SizedBox(height: 12),
          KeyedSubtree(
            key: const Key('cli_api_overlay_profile_dropdown'),
            child: DropdownButtonFormField<String>(
              key: ValueKey<String?>(activeProfile?.id),
              initialValue: activeProfile?.id,
              isExpanded: true,
              decoration: InputDecoration(
                labelText: strings.overlay_profile_label,
                border: const OutlineInputBorder(),
                isDense: true,
              ),
              items: profiles
                  .map(
                    (p) => DropdownMenuItem<String>(
                      value: p.id,
                      child: Text(
                        '${p.name} (${p.canvasWidth}×${p.canvasHeight})',
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  )
                  .toList(),
              onChanged: (val) {
                if (val != null) {
                  setState(() => _selectedOverlayProfileId = val);
                }
              },
            ),
          ),
          if (activeProfile != null) ...[
            const SizedBox(height: 6),
            Align(
              alignment: Alignment.centerLeft,
              child: Container(
                key: const Key('cli_api_overlay_size_hint'),
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: colorScheme.primaryContainer.withValues(alpha: 0.45),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  'OBS: ${activeProfile.canvasWidth} × ${activeProfile.canvasHeight} px',
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w600,
                    color: colorScheme.onPrimaryContainer,
                  ),
                ),
              ),
            ),
          ],
          if (availableHunts.isNotEmpty) ...[
            const SizedBox(height: 10),
            KeyedSubtree(
              key: const Key('cli_api_overlay_hunt_dropdown'),
              child: DropdownButtonFormField<String>(
                key: ValueKey<String>(activeHuntId),
                initialValue: activeHuntId,
                isExpanded: true,
                decoration: InputDecoration(
                  labelText: strings.overlay_hunt_label,
                  border: const OutlineInputBorder(),
                  isDense: true,
                ),
                items: [
                  DropdownMenuItem<String>(
                    value: 'auto',
                    child: Text(
                      strings.overlay_hunt_auto,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  ...availableHunts.map(
                    (h) => DropdownMenuItem<String>(
                      value: h.id,
                      child: Text(
                        '${h.pokemonName.isNotEmpty ? h.pokemonName : h.title} (${h.currentEncounters})',
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ),
                ],
                onChanged: (val) {
                  if (val != null) {
                    setState(() => _selectedOverlayHuntId = val);
                  }
                },
              ),
            ),
          ],
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              FilledButton.tonalIcon(
                key: const Key('cli_api_overlay_open_studio'),
                icon: const Icon(Icons.dashboard_customize_outlined, size: 18),
                label: Text(strings.overlay_open_studio),
                onPressed: isRunning
                    ? () async {
                        final uri = Uri.parse(
                          apiLifecycle.buildStudioUrl(profileId: activeProfileId),
                        );
                        final opener = widget.onOpenOverlayStudio ??
                            ((Uri u) => launchUrl(u, mode: LaunchMode.externalApplication));
                        final ok = await opener(uri);
                        if (!ok) {
                          NotificationHelper.showWarning(strings.overlay_studio_open_failed);
                        }
                      }
                    : null,
              ),
              OutlinedButton.icon(
                key: const Key('cli_api_overlay_copy_url'),
                icon: const Icon(Icons.link, size: 18),
                label: Text(strings.overlay_copy_url),
                onPressed: isRunning
                    ? () async {
                        final url = apiLifecycle.buildOverlayUrl(
                          activeProfileId,
                          huntId: activeHuntId,
                        );
                        await Clipboard.setData(ClipboardData(text: url));
                        NotificationHelper.showSuccess(strings.overlay_url_copied);
                      }
                    : null,
              ),
              OutlinedButton.icon(
                key: const Key('cli_api_overlay_rotate_token'),
                icon: const Icon(Icons.refresh, size: 18),
                label: Text(strings.overlay_rotate_token),
                onPressed: () async {
                  await apiLifecycle.rotateOverlayToken();
                  NotificationHelper.showSuccess(strings.overlay_token_rotated);
                },
              ),
            ],
          ),
          if (isLanActive && _lanIps.isNotEmpty) ...[
            const SizedBox(height: 8),
            InkWell(
              borderRadius: BorderRadius.circular(8),
              onTap: () async {
                final url = apiLifecycle.buildOverlayUrl(
                  activeProfileId,
                  hostOverride: _lanIps.first,
                  huntId: activeHuntId,
                );
                await Clipboard.setData(ClipboardData(text: url));
                NotificationHelper.showSuccess(strings.overlay_url_copied);
              },
              child: Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                decoration: BoxDecoration(
                  color: colorScheme.secondaryContainer.withValues(alpha: 0.45),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Row(
                  children: [
                    Icon(Icons.lan_outlined, size: 16, color: colorScheme.onSecondaryContainer),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        strings.overlay_lan_url_hint
                            .replaceAll('{ip}', _lanIps.first)
                            .replaceAll('{port}', '${apiLifecycle.activePort}'),
                        style: TextStyle(
                          fontSize: 12,
                          color: colorScheme.onSecondaryContainer,
                        ),
                      ),
                    ),
                    Icon(Icons.content_copy, size: 15, color: colorScheme.onSecondaryContainer),
                  ],
                ),
              ),
            ),
          ],
          const SizedBox(height: 8),
          Theme(
            data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
            child: ExpansionTile(
              key: const Key('cli_api_overlay_guide_tile'),
              tilePadding: EdgeInsets.zero,
              childrenPadding: const EdgeInsets.only(bottom: 6),
              leading: Icon(Icons.help_outline, size: 20, color: colorScheme.primary),
              title: Text(
                strings.overlay_guide_title,
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
              ),
              children: [
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: colorScheme.primaryContainer.withValues(alpha: 0.25),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(strings.overlay_guide_step1, style: const TextStyle(fontSize: 12.5)),
                      const SizedBox(height: 4),
                      Text(strings.overlay_guide_step2, style: const TextStyle(fontSize: 12.5)),
                      const SizedBox(height: 4),
                      Text(strings.overlay_guide_step3, style: const TextStyle(fontSize: 12.5)),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
