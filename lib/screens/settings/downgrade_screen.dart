import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:pokevault_core/pokevault_core.dart';
import 'package:provider/provider.dart';
import '../../i18n/strings.g.dart';
import '../../providers/dex_provider.dart';
import '../../services/database_service.dart';
import '../../services/google_drive_sync_service.dart';
import '../../utils/notification_helper.dart';
import '../../utils/update_helper.dart';
import '../../widgets/dialogs/downgrade_dialog.dart';

enum _AppVersionFilter { all, stable, prerelease }

enum _DbVersionFilter { all, compatible }

/// Unified Versions & Downgrades screen supporting both App Releases and
/// OTA Pokédex Database Snapshots with shared search, filters, and offline reset.
class DowngradeScreen extends StatefulWidget {
  final int initialTab;
  final Future<List<UpdateInfo>> Function()? fetchReleasesOverride;
  final Future<DbUpdateManifest?> Function()? fetchManifestOverride;
  final DatabaseUpdateService? updateServiceOverride;
  final Future<void> Function(DbVersionEntry entry)? onActivateDbVersionOverride;
  final Future<void> Function()? onResetBundledDbOverride;
  final Future<void> Function()? onUnpinDbOverride;
  final Future<bool> Function()? onApplyPendingDbOverride;
  final DbUpdateLocalState? initialDbStateOverride;

  const DowngradeScreen({
    super.key,
    this.initialTab = 0,
    this.fetchReleasesOverride,
    this.fetchManifestOverride,
    this.updateServiceOverride,
    this.onActivateDbVersionOverride,
    this.onResetBundledDbOverride,
    this.onUnpinDbOverride,
    this.onApplyPendingDbOverride,
    this.initialDbStateOverride,
  });

  @override
  State<DowngradeScreen> createState() => _DowngradeScreenState();
}

class _DowngradeScreenState extends State<DowngradeScreen> {
  late int _selectedTab;
  final TextEditingController _searchController = TextEditingController();
  String _searchQuery = '';

  _AppVersionFilter _appFilter = _AppVersionFilter.all;
  _DbVersionFilter _dbFilter = _DbVersionFilter.all;

  late Future<List<UpdateInfo>> _releasesFuture;
  Future<DbUpdateManifest?>? _manifestFuture;
  DatabaseUpdateService? _resolvedUpdateService;
  DbUpdateLocalState _localState = const DbUpdateLocalState();
  Object? _dbLoadError;
  bool _isApplyingDb = false;
  double _downloadProgress = 0;

  @override
  void initState() {
    super.initState();
    _selectedTab = kIsWeb ? 0 : widget.initialTab.clamp(0, 1);
    if (widget.initialDbStateOverride != null) {
      _localState = widget.initialDbStateOverride!;
    }
    _releasesFuture = _fetchAppReleases();
    _manifestFuture = _loadDbData();
  }

  @override
  void dispose() {
    _searchController.dispose();
    _resolvedUpdateService?.dispose();
    super.dispose();
  }

  Future<List<UpdateInfo>> _fetchAppReleases() async {
    final allReleases = widget.fetchReleasesOverride != null
        ? await widget.fetchReleasesOverride!()
        : await UpdateHelper.getAllReleases();
    final packageInfo = await PackageInfo.fromPlatform();

    final currentVersion = packageInfo.version.replaceAll(
      RegExp(r'[^0-9.]'),
      '',
    );

    return allReleases.where((release) {
      final releaseVersion = release.version.replaceAll(
        RegExp(r'[^0-9.]'),
        '',
      );
      return releaseVersion != currentVersion;
    }).toList();
  }

  Future<DatabaseUpdateService?> _getUpdateService() async {
    if (widget.updateServiceOverride != null) {
      return widget.updateServiceOverride;
    }
    _resolvedUpdateService ??= await DatabaseService.instance
        .createDatabaseUpdateService();
    return _resolvedUpdateService;
  }

  Future<DbUpdateManifest?> _loadDbData() async {
    _dbLoadError = null;
    try {
      if (widget.initialDbStateOverride == null) {
        final svc = await _getUpdateService();
        if (svc != null) {
          final state = await svc.loadLocalState();
          if (mounted) {
            setState(() => _localState = state);
          }
        }
      }
      if (widget.fetchManifestOverride != null) {
        return await widget.fetchManifestOverride!();
      }
      final svc = await _getUpdateService();
      if (svc == null) return null;
      return await svc.fetchManifest();
    } catch (e) {
      _dbLoadError = e;
      return null;
    }
  }

  void _retryLoadDbData() {
    setState(() {
      _dbLoadError = null;
      _manifestFuture = _loadDbData();
    });
  }

  Future<void> _confirmAndActivateDbEntry(
    DbVersionEntry entry,
    DbUpdateManifest manifest, {
    required bool isLatestCompat,
  }) async {
    if (_isApplyingDb) return;
    if (!isLatestCompat) {
      final tr = _tr(context);
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (dialogCtx) => AlertDialog(
          title: Text(tr.versions_confirm_downgrade_title),
          content: Text(
            tr.versions_confirm_downgrade_body.replaceAll(
              '{version}',
              entry.version,
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogCtx, false),
              child: Text(tr.cancel),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(dialogCtx, true),
              child: Text(tr.versions_action_downgrade),
            ),
          ],
        ),
      );
      if (confirmed != true || !mounted) return;
    }
    await _activateDbEntry(entry, manifest);
  }

  Future<void> _confirmAndResetToBundled() async {
    if (_isApplyingDb) return;
    final tr = _tr(context);
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogCtx) => AlertDialog(
        title: Text(tr.versions_confirm_reset_title),
        content: Text(tr.versions_confirm_reset_body),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogCtx, false),
            child: Text(tr.cancel),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogCtx, true),
            child: Text(tr.versions_action_reset),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    await _resetToBundled();
  }

  Future<void> _applyPendingDbNow() async {
    if (_isApplyingDb) return;
    setState(() {
      _isApplyingDb = true;
      _downloadProgress = 0;
    });
    try {
      final versionLabel = _localState.pendingVersion ??
          _tr(context).db_update_bundled_label.replaceAll(
            '{version}',
            DatabaseService.currentAppDbVersion.toString(),
          );
      final applied = await (widget.onApplyPendingDbOverride?.call() ??
          DatabaseService.instance.reloadAppDatabase());
      if (applied && mounted) {
        _triggerDexRefreshIfMounted();
      }
      final svc = await _getUpdateService();
      if (svc != null && mounted) {
        final nextState = await svc.loadLocalState();
        if (!mounted) return;
        setState(() => _localState = nextState);
      }
      if (mounted) {
        if (applied && !_localState.hasPendingAction) {
          NotificationHelper.showSuccess(
            _tr(context).db_update_applied_success.replaceAll(
              '{version}',
              versionLabel.isEmpty ? _localState.activeVersion : versionLabel,
            ),
          );
        } else {
          NotificationHelper.showInfo(_tr(context).db_update_apply_deferred_lock);
        }
      }
    } catch (e) {
      if (mounted) {
        NotificationHelper.showError('${_tr(context).error} $e');
      }
    } finally {
      if (mounted) {
        setState(() {
          _isApplyingDb = false;
          _downloadProgress = 0;
        });
      }
    }
  }

  Future<void> _activateDbEntry(
    DbVersionEntry entry,
    DbUpdateManifest manifest,
  ) async {
    if (_isApplyingDb) return;
    setState(() {
      _isApplyingDb = true;
      _downloadProgress = 0;
    });
    try {
      final latestCompat = manifest.latestCompatible(
        DatabaseUpdateService.effectiveSupportedSchemaVersion,
        minSupportedSchemaVersion:
            DatabaseUpdateService.minSupportedSchemaVersion,
      );
      final isLatestCompat = latestCompat?.version == entry.version;

      var applied = true;
      if (widget.onActivateDbVersionOverride != null) {
        await widget.onActivateDbVersionOverride!(entry);
      } else {
        final svc = await _getUpdateService();
        if (svc == null) return;
        await svc.downloadAndStageVersion(
          entry,
          onProgress: (p) {
            if (mounted) setState(() => _downloadProgress = p);
          },
        );
        await svc.setPinnedVersion(
          isLatestCompat ? null : entry.version,
          preservePendingVersion: entry.version,
        );
        applied = await DatabaseService.instance.reloadAppDatabase();
        if (applied) {
          _triggerDexRefreshIfMounted();
        }
      }

      final svc = await _getUpdateService();
      if (svc != null && mounted) {
        final nextState = await svc.loadLocalState();
        if (!mounted) return;
        setState(() => _localState = nextState);
      }
      _triggerCloudUploadIfSignedIn();
      if (mounted) {
        if (applied && !_localState.hasPendingAction) {
          NotificationHelper.showSuccess(
            _tr(context).versions_db_switched.replaceAll('{version}', entry.version),
          );
        } else {
          NotificationHelper.showInfo(_tr(context).db_update_apply_deferred_lock);
        }
      }
    } catch (e) {
      if (mounted) {
        NotificationHelper.showError('${_tr(context).error} $e');
      }
    } finally {
      if (mounted) {
        setState(() {
          _isApplyingDb = false;
          _downloadProgress = 0;
        });
      }
    }
  }

  Future<void> _unpinToLatest(DbUpdateManifest? manifest) async {
    final latestCompat = manifest?.latestCompatible(
      DatabaseUpdateService.effectiveSupportedSchemaVersion,
      minSupportedSchemaVersion:
          DatabaseUpdateService.minSupportedSchemaVersion,
    );
    if (_isApplyingDb) return;
    setState(() {
      _isApplyingDb = true;
      _downloadProgress = 0;
    });
    try {
      var applied = true;
      if (widget.onUnpinDbOverride != null) {
        await widget.onUnpinDbOverride!();
      } else {
        final svc = await _getUpdateService();
        if (svc == null) return;
        final current = await svc.loadLocalState();
        if (latestCompat == null) {
          await svc.setPinnedVersion(null);
        } else {
          final alreadyOnLatest =
              current.activeVersion == latestCompat.version &&
              (latestCompat.sha256Sqlite.isEmpty ||
                  current.activeSha256 == latestCompat.sha256Sqlite);
          if (alreadyOnLatest) {
            await svc.setPinnedVersion(null);
          } else {
            await svc.downloadAndStageVersion(
              latestCompat,
              onProgress: (p) {
                if (mounted) setState(() => _downloadProgress = p);
              },
            );
            await svc.setPinnedVersion(
              null,
              preservePendingVersion: latestCompat.version,
            );
            applied = await DatabaseService.instance.reloadAppDatabase();
            if (applied) {
              _triggerDexRefreshIfMounted();
            }
          }
        }
      }
      final svc = await _getUpdateService();
      if (svc != null && mounted) {
        final nextState = await svc.loadLocalState();
        if (!mounted) return;
        setState(() => _localState = nextState);
      }
      _triggerCloudUploadIfSignedIn();
      if (mounted) {
        if (applied && !_localState.hasPendingAction) {
          final resolvedLabel = latestCompat?.version ?? _localState.activeVersion;
          NotificationHelper.showSuccess(
            _tr(context).versions_db_unpinned.replaceAll(
              '{version}',
              resolvedLabel,
            ),
          );
        } else {
          NotificationHelper.showInfo(_tr(context).db_update_apply_deferred_lock);
        }
      }
    } catch (e) {
      if (mounted) {
        NotificationHelper.showError('${_tr(context).error} $e');
      }
    } finally {
      if (mounted) {
        setState(() {
          _isApplyingDb = false;
          _downloadProgress = 0;
        });
      }
    }
  }

  Future<void> _resetToBundled() async {
    if (_isApplyingDb) return;
    setState(() => _isApplyingDb = true);
    try {
      if (widget.onResetBundledDbOverride != null) {
        await widget.onResetBundledDbOverride!();
      } else {
        await DatabaseService.instance.resetAppDatabaseToBundled();
        _triggerDexRefreshIfMounted();
      }
      final svc = await _getUpdateService();
      if (svc != null && mounted) {
        final nextState = await svc.loadLocalState();
        if (!mounted) return;
        setState(() => _localState = nextState);
      }
      _triggerCloudUploadIfSignedIn();
      if (mounted) {
        NotificationHelper.showSuccess(_tr(context).versions_bundled_reset_done);
      }
    } catch (e) {
      if (mounted) {
        NotificationHelper.showError('${_tr(context).error} $e');
      }
    } finally {
      if (mounted) {
        setState(() => _isApplyingDb = false);
      }
    }
  }

  void _triggerDexRefreshIfMounted() {
    if (!mounted) return;
    try {
      context.read<DexProvider>().retryInit();
    } catch (_) {
      // Screens opened in isolation or recovery mode may not have DexProvider.
    }
  }

  void _triggerCloudUploadIfSignedIn() {
    try {
      if (GoogleDriveSyncService.instance.isSignedIn && mounted) {
        context.read<DexProvider>().syncCoordinator.triggerAutoUpload();
      }
    } catch (_) {
      // Screens opened in isolation or recovery mode may not have DexProvider.
    }
  }

  Translations _tr(BuildContext context) {
    final inheritedLocale = context
        .dependOnInheritedWidgetOfExactType<
          InheritedLocaleData<AppLocale, Translations>
        >();
    return inheritedLocale?.translations ?? t;
  }

  @override
  Widget build(BuildContext context) {
    final tr = _tr(context);
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(
        title: Text(tr.downgrades_title),
        actions: [
          if (_selectedTab == 1 && _localState.isPinned && !_isApplyingDb)
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: FutureBuilder<DbUpdateManifest?>(
                future: _manifestFuture,
                builder: (context, snap) {
                  final manifest = snap.data;
                  final latestCompat = manifest?.latestCompatible(
                    DatabaseUpdateService.effectiveSupportedSchemaVersion,
                    minSupportedSchemaVersion:
                        DatabaseUpdateService.minSupportedSchemaVersion,
                  );
                  if (manifest != null && latestCompat == null) {
                    return const SizedBox.shrink();
                  }
                  final isNarrowViewport =
                      MediaQuery.sizeOf(context).width < 420;
                  if (isNarrowViewport) {
                    return IconButton(
                      onPressed: () => _unpinToLatest(manifest),
                      icon: const Icon(Icons.auto_awesome, size: 20),
                      tooltip: tr.versions_action_unpin,
                    );
                  }
                  return TextButton.icon(
                    onPressed: () => _unpinToLatest(manifest),
                    icon: const Icon(Icons.auto_awesome, size: 16),
                    label: Text(tr.versions_action_unpin),
                  );
                },
              ),
            ),
        ],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (!kIsWeb) ...[
                  SegmentedButton<int>(
                    segments: [
                      ButtonSegment<int>(
                        value: 0,
                        icon: const Icon(Icons.apps, size: 18),
                        label: Text(
                          tr.versions_tab_app,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      ButtonSegment<int>(
                        value: 1,
                        icon: const Icon(Icons.storage_rounded, size: 18),
                        label: Text(
                          tr.versions_tab_db,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                    selected: {_selectedTab},
                    onSelectionChanged: (selection) {
                      setState(() {
                        _selectedTab = selection.first;
                      });
                    },
                  ),
                  const SizedBox(height: 12),
                ],
                TextField(
                  controller: _searchController,
                  onChanged: (value) => setState(() => _searchQuery = value),
                  decoration: InputDecoration(
                    prefixIcon: const Icon(Icons.search),
                    hintText: _selectedTab == 0
                        ? tr.versions_search_hint_app
                        : tr.versions_search_hint_db,
                    isDense: true,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                    suffixIcon: _searchQuery.isNotEmpty
                        ? IconButton(
                            tooltip: tr.search_clear_tooltip,
                            onPressed: () {
                              _searchController.clear();
                              setState(() => _searchQuery = '');
                            },
                            icon: const Icon(Icons.clear, size: 18),
                          )
                        : null,
                  ),
                ),
                const SizedBox(height: 8),
                _buildFilterChips(tr),
                if (_isApplyingDb) ...[
                  const SizedBox(height: 8),
                  LinearProgressIndicator(
                    value: _downloadProgress > 0 && _downloadProgress < 1
                        ? _downloadProgress
                        : null,
                  ),
                ],
              ],
            ),
          ),
          const Divider(height: 1),
          Expanded(
            child: _selectedTab == 0
                ? _buildAppVersionsTab(tr, theme)
                : _buildDbVersionsTab(tr, theme),
          ),
        ],
      ),
    );
  }

  Widget _buildFilterChips(Translations tr) {
    if (_selectedTab == 0) {
      return Wrap(
        spacing: 8,
        runSpacing: 4,
        children: [
          FilterChip(
            label: Text(tr.versions_filter_all),
            selected: _appFilter == _AppVersionFilter.all,
            onSelected: (_) =>
                setState(() => _appFilter = _AppVersionFilter.all),
          ),
          FilterChip(
            label: Text(tr.versions_filter_stable),
            selected: _appFilter == _AppVersionFilter.stable,
            onSelected: (_) =>
                setState(() => _appFilter = _AppVersionFilter.stable),
          ),
          FilterChip(
            label: Text(tr.versions_filter_prerelease),
            selected: _appFilter == _AppVersionFilter.prerelease,
            onSelected: (_) =>
                setState(() => _appFilter = _AppVersionFilter.prerelease),
          ),
        ],
      );
    }

    return Wrap(
      spacing: 8,
      runSpacing: 4,
      children: [
        FilterChip(
          label: Text(tr.versions_filter_all),
          selected: _dbFilter == _DbVersionFilter.all,
          onSelected: (_) => setState(() => _dbFilter = _DbVersionFilter.all),
        ),
        FilterChip(
          label: Text(tr.versions_filter_compatible),
          selected: _dbFilter == _DbVersionFilter.compatible,
          onSelected: (_) =>
              setState(() => _dbFilter = _DbVersionFilter.compatible),
        ),
      ],
    );
  }

  Widget _buildAppVersionsTab(Translations tr, ThemeData theme) {
    return FutureBuilder<List<UpdateInfo>>(
      future: _releasesFuture,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Center(child: CircularProgressIndicator());
        } else if (snapshot.hasError) {
          return Center(child: Text('${tr.error} ${snapshot.error}'));
        } else if (!snapshot.hasData || snapshot.data!.isEmpty) {
          return Center(child: Text(tr.no_older_versions));
        }

        final q = _searchQuery.trim().toLowerCase();
        final releases = snapshot.data!.where((r) {
          if (_appFilter == _AppVersionFilter.stable && r.isPrerelease) {
            return false;
          }
          if (_appFilter == _AppVersionFilter.prerelease && !r.isPrerelease) {
            return false;
          }
          if (q.isEmpty) return true;
          return r.version.toLowerCase().contains(q) ||
              r.title.toLowerCase().contains(q) ||
              r.releaseNotes.toLowerCase().contains(q) ||
              r.publishedAt.toLowerCase().contains(q);
        }).toList();

        if (releases.isEmpty) {
          return Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Text(
                _searchQuery.trim().isEmpty
                    ? tr.versions_no_filter_results
                    : tr.versions_no_search_results.replaceAll(
                        '{query}',
                        _searchQuery.trim(),
                      ),
                textAlign: TextAlign.center,
              ),
            ),
          );
        }

        return ListView.separated(
          padding: const EdgeInsets.all(16),
          itemCount: releases.length,
          separatorBuilder: (_, _) => const SizedBox(height: 8),
          itemBuilder: (context, index) {
            final release = releases[index];
            return Card(
              elevation: 0,
              color: theme.colorScheme.surfaceContainerHighest.withValues(
                alpha: 0.3,
              ),
              child: ListTile(
                leading: const Icon(Icons.history, color: Colors.redAccent),
                title: Wrap(
                  spacing: 8,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(
                      release.title,
                      style: const TextStyle(fontWeight: FontWeight.bold),
                    ),
                    if (release.isPrerelease)
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.amber.withValues(alpha: 0.2),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text(
                          tr.versions_badge_prerelease,
                          style: const TextStyle(fontSize: 10),
                        ),
                      ),
                  ],
                ),
                subtitle: Text(
                  tr.versions_version_label.replaceAll(
                    '{version}',
                    release.version,
                  ),
                ),
                trailing: const Icon(Icons.arrow_forward_ios, size: 16),
                onTap: () {
                  showDialog(
                    context: context,
                    barrierDismissible: false,
                    builder: (_) => DowngradeDialog(releaseInfo: release),
                  );
                },
              ),
            );
          },
        );
      },
    );
  }

  Widget _buildDbVersionsTab(Translations tr, ThemeData theme) {
    return FutureBuilder<DbUpdateManifest?>(
      future: _manifestFuture,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Center(child: CircularProgressIndicator());
        }

        final manifest = snapshot.data;
        final q = _searchQuery.trim().toLowerCase();
        final latestCompat = manifest?.latestCompatible(
          DatabaseUpdateService.effectiveSupportedSchemaVersion,
          minSupportedSchemaVersion:
              DatabaseUpdateService.minSupportedSchemaVersion,
        );

        final entries = (manifest?.versions ?? const <DbVersionEntry>[]).where((
          entry,
        ) {
          final isCompat = entry.isCompatibleWith(
            DatabaseUpdateService.effectiveSupportedSchemaVersion,
            minSupportedSchemaVersion:
                DatabaseUpdateService.minSupportedSchemaVersion,
          );
          if (_dbFilter == _DbVersionFilter.compatible && !isCompat) {
            return false;
          }
          if (q.isEmpty) return true;
          final localizedDiff = _formatDiffSummary(entry, tr);
          return entry.version.toLowerCase().contains(q) ||
              entry.publishedAt.toLowerCase().contains(q) ||
              localizedDiff.toLowerCase().contains(q) ||
              entry.diffSummary.toLowerCase().contains(q);
        }).toList();

        return ListView(
          padding: const EdgeInsets.all(16),
          children: [
            if (manifest == null || manifest.versions.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 24),
                child: Column(
                  children: [
                    Text(
                      _formatDbLoadError(_dbLoadError, tr),
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 12),
                    OutlinedButton.icon(
                      onPressed: _isApplyingDb ? null : _retryLoadDbData,
                      icon: const Icon(Icons.refresh, size: 18),
                      label: Text(tr.versions_retry_load),
                    ),
                  ],
                ),
              )
            else if (entries.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 24),
                child: Center(
                  child: Text(
                    _searchQuery.trim().isEmpty
                        ? tr.versions_no_filter_results
                        : tr.versions_no_search_results.replaceAll(
                            '{query}',
                            _searchQuery.trim(),
                          ),
                    textAlign: TextAlign.center,
                  ),
                ),
              )
            else
              ...entries.map((entry) {
                final isCompat = entry.isCompatibleWith(
                  DatabaseUpdateService.effectiveSupportedSchemaVersion,
                  minSupportedSchemaVersion:
                      DatabaseUpdateService.minSupportedSchemaVersion,
                );
                final isCurrent = _localState.activeVersion == entry.version;
                final isPending = _localState.pendingVersion == entry.version;
                final isLatestCompat =
                    latestCompat != null &&
                    latestCompat.version == entry.version;
                final diffText = _formatDiffSummary(entry, tr);

                Widget buildEntryMeta() => Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Wrap(
                          spacing: 6,
                          runSpacing: 4,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            Text(
                              entry.version,
                              style: const TextStyle(
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            if (isLatestCompat)
                              _badge(
                                tr.versions_badge_latest_compat,
                                Colors.green,
                              ),
                            if (isCurrent)
                              _badge(
                                tr.versions_badge_active,
                                theme.colorScheme.primary,
                              ),
                            if (isPending && !isCurrent)
                              _badge(
                                tr.versions_db_pending_badge,
                                Colors.amber.shade700,
                              ),
                            if (!isCompat)
                              _badge(
                                tr.versions_schema_label.replaceAll(
                                  '{schema}',
                                  entry.schemaVersion.toString(),
                                ),
                                Colors.amber,
                              ),
                          ],
                        ),
                        if (diffText.isNotEmpty) ...[
                          const SizedBox(height: 4),
                          Text(
                            diffText,
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: theme.colorScheme.primary,
                            ),
                          ),
                        ],
                        const SizedBox(height: 2),
                        Text(
                          isCompat
                              ? '${entry.sizeMb.toStringAsFixed(1)} MB'
                              : tr.versions_incompatible_schema.replaceAll(
                                  '{schema}',
                                  entry.schemaVersion.toString(),
                                ),
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    );

                Widget buildEntryAction() {
                  if (!isCompat) {
                    return Text(
                      tr.versions_requires_app_update,
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    );
                  }
                  if (isCurrent) {
                    return Text(
                      tr.versions_badge_installed,
                      style: theme.textTheme.labelMedium?.copyWith(
                        color: theme.colorScheme.primary,
                        fontWeight: FontWeight.bold,
                      ),
                    );
                  }
                  if (isPending) {
                    return FilledButton.tonal(
                      onPressed: _isApplyingDb ? null : _applyPendingDbNow,
                      child: Text(tr.db_update_apply_now),
                    );
                  }
                  return FilledButton.tonal(
                    onPressed: _isApplyingDb
                        ? null
                        : () => _confirmAndActivateDbEntry(
                            entry,
                            manifest,
                            isLatestCompat: isLatestCompat,
                          ),
                    child: Text(
                      isLatestCompat
                          ? tr.versions_action_update
                          : tr.versions_action_downgrade,
                    ),
                  );
                }

                return Opacity(
                  opacity: isCompat ? 1.0 : 0.55,
                  child: Card(
                    elevation: 0,
                    margin: const EdgeInsets.only(bottom: 8),
                    color: isCurrent
                        ? theme.colorScheme.primaryContainer.withValues(
                            alpha: 0.35,
                          )
                        : theme.colorScheme.surfaceContainerHighest.withValues(
                            alpha: 0.3,
                          ),
                    child: Padding(
                      padding: const EdgeInsets.all(12),
                      child: LayoutBuilder(
                        builder: (context, constraints) {
                          final textScale = MediaQuery.textScalerOf(context)
                              .scale(1.0)
                              .clamp(1.0, 1.4);
                          final isNarrow =
                              constraints.maxWidth < 380 * textScale;
                          if (isNarrow) {
                            return Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                buildEntryMeta(),
                                const SizedBox(height: 8),
                                Align(
                                  alignment: Alignment.centerRight,
                                  child: buildEntryAction(),
                                ),
                              ],
                            );
                          }
                          return Row(
                            crossAxisAlignment: CrossAxisAlignment.center,
                            children: [
                              Expanded(child: buildEntryMeta()),
                              const SizedBox(width: 8),
                              Flexible(
                                flex: 0,
                                child: buildEntryAction(),
                              ),
                            ],
                          );
                        },
                      ),
                    ),
                  ),
                );
              }),
            const SizedBox(height: 8),
            const Divider(),
            const SizedBox(height: 8),
            Card(
              elevation: 0,
              color: theme.colorScheme.surfaceContainerHighest.withValues(
                alpha: 0.25,
              ),
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: LayoutBuilder(
                  builder: (context, constraints) {
                    final textScale = MediaQuery.textScalerOf(context)
                        .scale(1.0)
                        .clamp(1.0, 1.4);
                    final isNarrow = constraints.maxWidth < 380 * textScale;
                    final isPendingReset =
                        _localState.pendingResetToBundled &&
                        !_localState.isBundled;
                    final meta = Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Wrap(
                          spacing: 6,
                          runSpacing: 4,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            Text(
                              tr.versions_bundled_title.replaceAll(
                                '{version}',
                                DatabaseService.currentAppDbVersion.toString(),
                              ),
                              style: const TextStyle(
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            _badge(
                              tr.versions_bundled_badge,
                              theme.colorScheme.secondary,
                            ),
                            if (isPendingReset)
                              _badge(
                                tr.db_update_pending_reset_badge,
                                Colors.amber.shade700,
                              ),
                          ],
                        ),
                        const SizedBox(height: 4),
                        Text(
                          tr.versions_bundled_sub,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    );
                    final action = isPendingReset
                        ? FilledButton.tonal(
                            onPressed:
                                _isApplyingDb ? null : _applyPendingDbNow,
                            child: Text(tr.db_update_apply_now),
                          )
                        : OutlinedButton(
                            onPressed:
                                (_isApplyingDb || _localState.isBundled)
                                    ? null
                                    : _confirmAndResetToBundled,
                            child: Text(
                              _localState.isBundled
                                  ? tr.versions_badge_active
                                  : tr.versions_action_reset,
                            ),
                          );
                    if (isNarrow) {
                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          meta,
                          const SizedBox(height: 8),
                          Align(
                            alignment: Alignment.centerRight,
                            child: action,
                          ),
                        ],
                      );
                    }
                    return Row(
                      children: [
                        Expanded(child: meta),
                        const SizedBox(width: 8),
                        Flexible(flex: 0, child: action),
                      ],
                    );
                  },
                ),
              ),
            ),
          ],
        );
      },
    );
  }

  String _formatDbLoadError(Object? error, Translations tr) {
    if (error is DbUpdateException) {
      if (error.statusCode == 404) {
        return tr.db_update_no_snapshots_published;
      }
      if (error.isNetworkError) {
        return tr.db_update_offline_error;
      }
    }
    return tr.versions_no_db_snapshots;
  }

  String _formatDiffSummary(DbVersionEntry entry, Translations tr) {
    if (entry.diffCounts.isNotEmpty) {
      final parts = <String>[];
      for (final kv in entry.diffCounts.entries) {
        if (kv.value == 0) continue;
        final sign = kv.value > 0 ? '+${kv.value}' : '${kv.value}';
        final label = _diffTableLabel(kv.key, tr);
        parts.add('$sign $label');
        if (parts.length >= 4) break;
      }
      if (parts.isNotEmpty) {
        return parts.join(' · ');
      }
    }
    if (entry.diffKind == 'initial') return tr.db_diff_initial;
    if (entry.diffKind == 'corrections') return tr.db_diff_corrections;
    return entry.diffSummary;
  }

  String _diffTableLabel(String table, Translations tr) {
    return switch (table) {
      'pokemon' => tr.db_diff_table_pokemon,
      'forms' => tr.db_diff_table_forms,
      'dex_orders' => tr.db_diff_table_dex_orders,
      'special_dexes' => tr.db_diff_table_special_dexes,
      'ribbons' => tr.db_diff_table_ribbons,
      'encounters' => tr.db_diff_table_encounters,
      'pokemon_moves' => tr.db_diff_table_pokemon_moves,
      'pokemon_abilities' => tr.db_diff_table_pokemon_abilities,
      'shiny_locks' => tr.db_diff_table_shiny_locks,
      'matching_balls' => tr.db_diff_table_matching_balls,
      'abilities' => tr.db_diff_table_abilities,
      'moves' => tr.db_diff_table_moves,
      'evolutions' => tr.db_diff_table_evolutions,
      _ => table,
    };
  }

  Widget _badge(String text, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.16),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(
        text,
        style: TextStyle(
          fontSize: 10,
          fontWeight: FontWeight.w600,
          color: color,
        ),
      ),
    );
  }
}
