import 'dart:async';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import '../../i18n/strings.g.dart';
import '../../models/offline_image_models.dart';
import '../../models/pokemon.dart';
import '../../models/user_dex.dart';
import '../../providers/dex_provider.dart';
import '../../providers/offline_image_provider.dart';
import '../../providers/settings_provider.dart';
import '../../services/database_service.dart';
import '../../services/offline_image_catalog.dart';
import '../../services/offline_image_store.dart';
import '../../utils/notification_helper.dart';

/// Formats a byte count into a human-readable MB / GB / KB label.
String formatOfflineBytes(int bytes) {
  if (bytes <= 0) return '0.0 MB';
  const kb = 1024.0;
  const mb = kb * 1024.0;
  const gb = mb * 1024.0;
  if (bytes >= gb) {
    return '${(bytes / gb).toStringAsFixed(2)} GB';
  }
  if (bytes >= mb) {
    return '${(bytes / mb).toStringAsFixed(1)} MB';
  }
  if (bytes >= kb) {
    return '${(bytes / kb).toStringAsFixed(1)} KB';
  }
  return '$bytes B';
}

/// Management screen for downloading, pausing, monitoring, and deleting
/// deduplicated offline Pokémon images (Issue #78).
class OfflineImagesScreen extends StatefulWidget {
  /// Optional Dex ID to auto-select the "By Dex" tab and highlight that row.
  final String? initialDexId;

  /// Optional test overrides to keep widget tests fast and DB-free.
  @visibleForTesting
  final List<Pokemon>? debugPokemonList;

  @visibleForTesting
  final List<Map<String, dynamic>>? debugSpecialObtainables;

  const OfflineImagesScreen({
    super.key,
    this.initialDexId,
    this.debugPokemonList,
    this.debugSpecialObtainables,
  });

  @override
  State<OfflineImagesScreen> createState() => _OfflineImagesScreenState();
}

class _OfflineImagesScreenState extends State<OfflineImagesScreen> {
  int _selectedTab = 0; // 0: All, 1: Packages, 2: By Dex
  bool _loadingCatalog = true;
  List<Pokemon> _allPokemon = const [];
  List<Map<String, dynamic>> _specialObtainables = const [];
  List<OfflineImageEntry> _allEntries = const [];
  List<OfflineImageEntry> _normalEntries = const [];
  List<OfflineImageEntry> _shinyEntries = const [];
  List<OfflineImageEntry> _spriteEntries = const [];
  final Map<String, ({String sig, List<OfflineImageEntry> entries})>
      _dexEntriesCache = {};
  int _unusedBytes = 0;
  int _lastUnusedTotalBytes = -1;
  int _lastUnusedTotalFiles = -1;
  int _lastUnusedDexCount = -1;
  bool _recomputingUnused = false;

  @override
  void initState() {
    super.initState();
    if (widget.initialDexId != null) {
      _selectedTab = 2;
    }
    unawaited(_loadCatalog());
  }

  @override
  void didUpdateWidget(covariant OfflineImagesScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.debugPokemonList != widget.debugPokemonList ||
        oldWidget.debugSpecialObtainables != widget.debugSpecialObtainables) {
      _lastUnusedTotalBytes = -1;
      unawaited(_loadCatalog());
    }
  }

  String _dexCacheSignature(UserDex dex) {
    final boxesSig = dex.customBoxes
        .map((b) => '${b.regionKey}:${b.pokemonIds.length}')
        .join(',');
    return [
      dex.region,
      dex.isShinyDex,
      dex.includeGenders,
      dex.includeRegional,
      dex.includeMega,
      dex.includeGMax,
      dex.includeOther,
      dex.includeTrades,
      dex.includeGifts,
      dex.includeGlitch,
      dex.includeUnderleveled,
      dex.specialGames.join(','),
      dex.ignoredIds.length,
      boxesSig,
    ].join('|');
  }

  List<OfflineImageEntry> _getCachedDexEntries(UserDex dex) {
    final sig = _dexCacheSignature(dex);
    final cached = _dexEntriesCache[dex.id];
    if (cached != null && cached.sig == sig) {
      return cached.entries;
    }
    final entries = OfflineImageCatalog.collectForDex(
      dex,
      _allPokemon,
      _specialObtainables,
    );
    _dexEntriesCache[dex.id] = (sig: sig, entries: entries);
    return entries;
  }

  Future<void> _recomputeUnusedBytes(List<UserDex> userDexes, OfflineStorageStats stats) async {
    if (_loadingCatalog || _allPokemon.isEmpty || _recomputingUnused) return;
    _recomputingUnused = true;
    try {
      final referenced = OfflineImageCatalog.collectReferencedPaths(
        userDexes,
        _allPokemon,
        _specialObtainables,
      );
      final bytes = await OfflineImageStore.instance.estimateUnusedBytes(referenced);
      if (!mounted) return;
      _lastUnusedTotalBytes = stats.totalBytes;
      _lastUnusedTotalFiles = stats.totalFiles;
      _lastUnusedDexCount = userDexes.length;
      if (bytes != _unusedBytes) {
        setState(() => _unusedBytes = bytes);
      }
    } finally {
      _recomputingUnused = false;
    }
  }

  Future<void> _loadCatalog() async {
    try {
      List<Pokemon> pokemon;
      List<Map<String, dynamic>> specials;
      if (widget.debugPokemonList != null) {
        pokemon = widget.debugPokemonList!;
        specials = widget.debugSpecialObtainables ?? const [];
      } else {
        final dexProvider = context.read<DexProvider>();
        pokemon = dexProvider.allPokemon;
        if (pokemon.isEmpty) {
          pokemon = await DatabaseService.instance.pokemonDao.getAllPokemon();
        }
        try {
          specials = await DatabaseService.instance.pokemonDao
              .getSpecialObtainables();
        } catch (_) {
          specials = const [];
        }
      }

      if (!mounted) return;
      final normal = OfflineImageCatalog.collectForCategory(
        OfflineImageCategory.normalArtwork,
        pokemon,
      );
      final shiny = OfflineImageCatalog.collectForCategory(
        OfflineImageCategory.shinyArtwork,
        pokemon,
      );
      final sprites = OfflineImageCatalog.collectForCategory(
        OfflineImageCategory.pixelSpritesAndItems,
        pokemon,
      );
      final allMap = <String, OfflineImageEntry>{};
      for (final e in [...normal, ...shiny, ...sprites]) {
        allMap.putIfAbsent(e.relativePath, () => e);
      }

      _dexEntriesCache.clear();
      setState(() {
        _allPokemon = pokemon;
        _specialObtainables = specials;
        _normalEntries = normal;
        _shinyEntries = shiny;
        _spriteEntries = sprites;
        _allEntries = allMap.values.toList(growable: false);
        _loadingCatalog = false;
        if (pokemon.isEmpty) {
          _unusedBytes = 0;
        }
      });
      if (pokemon.isNotEmpty) {
        List<UserDex> dexes = const [];
        try {
          dexes = context.read<DexProvider>().userDexes;
        } catch (_) {}
        final stats = context.read<OfflineImageProvider>().stats;
        await _recomputeUnusedBytes(dexes, stats);
      }
    } catch (_) {
      if (mounted) {
        setState(() => _loadingCatalog = false);
      }
    }
  }

  Future<void> _confirmAndDownload({
    required BuildContext context,
    required OfflineImageProvider provider,
    required SettingsProvider settings,
    required String label,
    required List<OfflineImageEntry> entries,
  }) async {
    final tr = Translations.of(context);
    final estimate = OfflineImageCatalog.estimateDownload(
      entries,
      OfflineImageStore.instance,
      stats: provider.stats,
    );
    if (estimate.missingCount == 0) return;

    final showWifiWarn = settings.wifiOnlyImageDownloads && !provider.isOnWifi;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(tr.offline_images_confirm_dl_title.replaceAll('{label}', label)),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(tr.offline_images_confirm_dl_desc),
            const SizedBox(height: 12),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Theme.of(ctx).colorScheme.surfaceContainerHighest,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    tr.offline_images_confirm_dl_missing
                        .replaceAll('{count}', '${estimate.missingCount}'),
                  ),
                  Text(
                    tr.offline_images_confirm_dl_local
                        .replaceAll('{count}', '${estimate.alreadyLocalCount}'),
                  ),
                  Text(
                    tr.offline_images_confirm_dl_size.replaceAll(
                      '{size}',
                      formatOfflineBytes(estimate.estimatedMissingBytes),
                    ),
                    style: const TextStyle(fontWeight: FontWeight.bold),
                  ),
                ],
              ),
            ),
            if (showWifiWarn) ...[
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: Colors.amber.withValues(alpha: 0.16),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: Colors.amber),
                ),
                child: Text(
                  tr.offline_images_confirm_dl_wifi_warn,
                  style: const TextStyle(fontSize: 12),
                ),
              ),
            ],
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(tr.cancel),
          ),
          FilledButton(
            key: const Key('offline_images_confirm_dl_btn'),
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(tr.offline_images_btn_download),
          ),
        ],
      ),
    );

    if (confirmed == true && mounted) {
      unawaited(provider.startDownload(label: label, entries: entries));
    }
  }

  Future<void> _confirmAndDelete({
    required BuildContext context,
    required String title,
    required String description,
    required int bytesToFree,
    required Future<int> Function() action,
  }) async {
    final tr = Translations.of(context);
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(title),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(description),
            const SizedBox(height: 12),
            Text(
              tr.offline_images_confirm_del_freed.replaceAll(
                '{size}',
                formatOfflineBytes(bytesToFree),
              ),
              style: const TextStyle(fontWeight: FontWeight.bold),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(tr.cancel),
          ),
          FilledButton(
            key: const Key('offline_images_confirm_del_btn'),
            style: FilledButton.styleFrom(
              backgroundColor: Theme.of(ctx).colorScheme.error,
              foregroundColor: Theme.of(ctx).colorScheme.onError,
            ),
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(tr.offline_images_delete_btn),
          ),
        ],
      ),
    );

    if (confirmed == true && mounted) {
      final freed = await action();
      if (mounted) {
        NotificationHelper.showSuccess(
          tr.offline_images_deleted_toast
              .replaceAll('{size}', formatOfflineBytes(freed)),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final tr = Translations.of(context);
    final provider = context.watch<OfflineImageProvider>();
    final settings = context.watch<SettingsProvider>();
    DexProvider? dexProvider;
    try {
      dexProvider = context.watch<DexProvider>();
    } catch (_) {
      dexProvider = null;
    }
    final userDexes = dexProvider?.userDexes ?? const <UserDex>[];
    final stats = provider.stats;
    final progress = provider.progress;
    final store = OfflineImageStore.instance;

    if (!_loadingCatalog &&
        _allPokemon.isNotEmpty &&
        (stats.totalBytes != _lastUnusedTotalBytes ||
            stats.totalFiles != _lastUnusedTotalFiles ||
            userDexes.length != _lastUnusedDexCount)) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          unawaited(_recomputeUnusedBytes(userDexes, stats));
        }
      });
    }

    final allEstimate = OfflineImageCatalog.estimateDownload(
      _allEntries,
      store,
      stats: stats,
    );
    final normalEstimate = OfflineImageCatalog.estimateDownload(
      _normalEntries,
      store,
      stats: stats,
    );
    final shinyEstimate = OfflineImageCatalog.estimateDownload(
      _shinyEntries,
      store,
      stats: stats,
    );
    final spriteEstimate = OfflineImageCatalog.estimateDownload(
      _spriteEntries,
      store,
      stats: stats,
    );

    return Scaffold(
      appBar: AppBar(
        title: Row(
          children: [
            Flexible(
              child: Text(
                tr.offline_images_title,
                overflow: TextOverflow.ellipsis,
              ),
            ),
            const SizedBox(width: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
              decoration: BoxDecoration(
                color: Theme.of(context).colorScheme.surfaceContainerHighest,
                borderRadius: BorderRadius.circular(999),
              ),
              child: Text(
                tr.offline_images_badge_dedup,
                style: Theme.of(context).textTheme.labelSmall,
              ),
            ),
          ],
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          _buildStorageCard(context, tr, stats, allEstimate),
          if (progress.isActive ||
              progress.status == OfflineDownloadStatus.completed ||
              progress.status == OfflineDownloadStatus.cancelled ||
              progress.status == OfflineDownloadStatus.error) ...[
            const SizedBox(height: 12),
            _buildProgressBanner(context, tr, provider, progress),
          ],
          if (progress.status == OfflineDownloadStatus.pausedNoWifi) ...[
            const SizedBox(height: 12),
            _buildAlertBanner(
              context,
              icon: Icons.wifi_off_rounded,
              color: Colors.amber,
              title: tr.offline_images_wifi_paused_title,
              body: tr.offline_images_wifi_paused_desc,
            ),
          ],
          if (progress.status == OfflineDownloadStatus.pausedDiskFull) ...[
            const SizedBox(height: 12),
            _buildAlertBanner(
              context,
              icon: Icons.disc_full_rounded,
              color: Theme.of(context).colorScheme.error,
              title: tr.offline_images_disk_full_title,
              body: tr.offline_images_disk_full_desc,
            ),
          ],
          const SizedBox(height: 16),
          _buildDownloadCard(
            context,
            tr,
            provider,
            settings,
            userDexes,
            allEstimate,
            normalEstimate,
            shinyEstimate,
            spriteEstimate,
          ),
          const SizedBox(height: 16),
          _buildNetworkCard(context, tr, provider, settings),
          const SizedBox(height: 16),
          _buildCleanupCard(context, tr, provider, stats, userDexes),
          const SizedBox(height: 24),
        ],
      ),
    );
  }

  Widget _buildStorageCard(
    BuildContext context,
    Translations tr,
    OfflineStorageStats stats,
    OfflineDownloadEstimate allEstimate,
  ) {
    final theme = Theme.of(context);
    final totalBytes = stats.totalBytes;
    final normalRatio =
        totalBytes > 0 ? stats.normalArtworkBytes / totalBytes : 0.0;
    final shinyRatio =
        totalBytes > 0 ? stats.shinyArtworkBytes / totalBytes : 0.0;
    final spriteRatio =
        totalBytes > 0 ? stats.pixelSpritesAndItemsBytes / totalBytes : 0.0;
    final coveragePct = _allEntries.isEmpty
        ? 0
        : (allEstimate.localCoverageFraction * 100).round();

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 12,
              runSpacing: 8,
              children: [
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      formatOfflineBytes(totalBytes),
                      key: const Key('offline_images_total_bytes'),
                      style: theme.textTheme.headlineSmall?.copyWith(
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    Text(
                      tr.offline_images_files_saved
                          .replaceAll('{count}', '${stats.totalFiles}'),
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.hintColor,
                      ),
                    ),
                  ],
                ),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.green.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text(
                    tr.offline_images_coverage_badge
                        .replaceAll('{pct}', '$coveragePct'),
                    style: const TextStyle(
                      color: Colors.green,
                      fontWeight: FontWeight.w600,
                      fontSize: 12,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            ClipRRect(
              borderRadius: BorderRadius.circular(999),
              child: Container(
                height: 12,
                color: theme.colorScheme.surfaceContainerHighest,
                child: Row(
                  children: [
                    if (normalRatio > 0)
                      Expanded(
                        flex: (normalRatio * 1000).round().clamp(1, 1000),
                        child: Container(color: theme.colorScheme.primary),
                      ),
                    if (shinyRatio > 0)
                      Expanded(
                        flex: (shinyRatio * 1000).round().clamp(1, 1000),
                        child: Container(color: Colors.amber),
                      ),
                    if (spriteRatio > 0)
                      Expanded(
                        flex: (spriteRatio * 1000).round().clamp(1, 1000),
                        child: Container(color: Colors.teal),
                      ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 12,
              runSpacing: 6,
              children: [
                _legendDot(
                  theme.colorScheme.primary,
                  tr.offline_images_legend_normal.replaceAll(
                    '{size}',
                    formatOfflineBytes(stats.normalArtworkBytes),
                  ),
                ),
                _legendDot(
                  Colors.amber,
                  tr.offline_images_legend_shiny.replaceAll(
                    '{size}',
                    formatOfflineBytes(stats.shinyArtworkBytes),
                  ),
                ),
                _legendDot(
                  Colors.teal,
                  tr.offline_images_legend_sprites.replaceAll(
                    '{size}',
                    formatOfflineBytes(stats.pixelSpritesAndItemsBytes),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              tr.offline_images_local_only_hint,
              style: theme.textTheme.bodySmall?.copyWith(color: theme.hintColor),
            ),
          ],
        ),
      ),
    );
  }

  Widget _legendDot(Color color, String label) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 10,
          height: 10,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        const SizedBox(width: 6),
        Flexible(
          child: Text(label, style: const TextStyle(fontSize: 12)),
        ),
      ],
    );
  }

  Widget _buildProgressBanner(
    BuildContext context,
    Translations tr,
    OfflineImageProvider provider,
    OfflineDownloadProgress progress,
  ) {
    final theme = Theme.of(context);
    final isDownloading = progress.status == OfflineDownloadStatus.downloading;
    final canResume = progress.status == OfflineDownloadStatus.pausedByUser ||
        progress.status == OfflineDownloadStatus.pausedDiskFull;
    final isError = progress.status == OfflineDownloadStatus.error;
    final accentColor = isError ? theme.colorScheme.error : theme.colorScheme.primary;
    final title = switch (progress.status) {
      OfflineDownloadStatus.completed =>
        tr.offline_images_completed_label.replaceAll('{label}', progress.label),
      OfflineDownloadStatus.cancelled =>
        tr.offline_images_cancelled_label.replaceAll('{label}', progress.label),
      OfflineDownloadStatus.error =>
        tr.offline_images_error_label.replaceAll('{label}', progress.label),
      _ => tr.offline_images_downloading_label
          .replaceAll('{label}', progress.label),
    };

    return Container(
      key: const Key('offline_images_progress_banner'),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: accentColor.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: accentColor),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 8,
            runSpacing: 6,
            children: [
              Text(title, style: const TextStyle(fontWeight: FontWeight.bold)),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                decoration: BoxDecoration(
                  color: isDownloading
                      ? theme.colorScheme.primary.withValues(alpha: 0.18)
                      : theme.colorScheme.surfaceContainerHighest,
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  isDownloading
                      ? tr.offline_images_wakelock_active
                      : tr.offline_images_wakelock_idle,
                  style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            spacing: 12,
            runSpacing: 4,
            children: [
              Text(
                '${progress.completedCount} / ${progress.totalCount} · ${formatOfflineBytes(progress.downloadedBytes)}',
                style: theme.textTheme.bodySmall,
              ),
              Text(
                tr.offline_images_skipped_fallback
                    .replaceAll('{skipped}', '${progress.skippedCount}')
                    .replaceAll('{fallback}', '${progress.fallbackCount}'),
                style: theme.textTheme.bodySmall,
              ),
              if (progress.failedCount > 0)
                Text(
                  tr.offline_images_failed_count
                      .replaceAll('{failed}', '${progress.failedCount}'),
                  key: const Key('offline_images_failed_count'),
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.error,
                    fontWeight: FontWeight.w600,
                  ),
                ),
            ],
          ),
          const SizedBox(height: 8),
          ClipRRect(
            borderRadius: BorderRadius.circular(999),
            child: LinearProgressIndicator(
              value: progress.totalCount > 0 ? progress.fraction : 1.0,
              minHeight: 8,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            tr.offline_images_progress_hint,
            style: theme.textTheme.bodySmall?.copyWith(color: theme.hintColor),
          ),
          if (progress.isActive) ...[
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 6,
              children: [
                OutlinedButton(
                  key: const Key('offline_images_pause_resume_btn'),
                  onPressed: isDownloading
                      ? provider.pause
                      : (canResume ? provider.resume : null),
                  child: Text(
                    isDownloading
                        ? tr.offline_images_pause
                        : tr.offline_images_resume,
                  ),
                ),
                TextButton(
                  onPressed: provider.cancel,
                  child: Text(
                    tr.offline_images_cancel,
                    style: TextStyle(color: theme.colorScheme.error),
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildAlertBanner(
    BuildContext context, {
    required IconData icon,
    required Color color,
    required String title,
    required String body,
  }) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: color),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: color, size: 22),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: const TextStyle(fontWeight: FontWeight.bold)),
                const SizedBox(height: 2),
                Text(body, style: const TextStyle(fontSize: 12)),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildDownloadCard(
    BuildContext context,
    Translations tr,
    OfflineImageProvider provider,
    SettingsProvider settings,
    List<UserDex> userDexes,
    OfflineDownloadEstimate allEstimate,
    OfflineDownloadEstimate normalEstimate,
    OfflineDownloadEstimate shinyEstimate,
    OfflineDownloadEstimate spriteEstimate,
  ) {
    final theme = Theme.of(context);
    final isBusy = provider.progress.isActive || provider.isDeleting;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 8,
              runSpacing: 6,
              children: [
                Text(
                  tr.offline_images_download_section,
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                  decoration: BoxDecoration(
                    color: theme.colorScheme.surfaceContainerHighest,
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text(
                    tr.offline_images_calibrated_badge,
                    style: theme.textTheme.labelSmall,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                _tabButton(tr.offline_images_tab_all, 0, const Key('offline_tab_all')),
                const SizedBox(width: 6),
                _tabButton(tr.offline_images_tab_packs, 1, const Key('offline_tab_packs')),
                const SizedBox(width: 6),
                _tabButton(tr.offline_images_tab_dexes, 2, const Key('offline_tab_dexes')),
              ],
            ),
            const SizedBox(height: 12),
            if (_loadingCatalog)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 16),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    ),
                    const SizedBox(width: 10),
                    Flexible(child: Text(tr.offline_images_loading_catalog)),
                  ],
                ),
              )
            else if (_selectedTab == 0)
              _buildDownloadRow(
                title: tr.offline_images_all_title,
                subtitle: tr.offline_images_all_sub
                    .replaceAll(
                      '{size}',
                      formatOfflineBytes(allEstimate.estimatedMissingBytes),
                    )
                    .replaceAll('{missing}', '${allEstimate.missingCount}')
                    .replaceAll('{local}', '${allEstimate.alreadyLocalCount}'),
                buttonLabel: allEstimate.isComplete
                    ? tr.offline_images_btn_complete
                    : tr.offline_images_all_btn,
                primary: true,
                enabled: !isBusy && allEstimate.missingCount > 0,
                badge: allEstimate.isComplete
                    ? tr.offline_images_badge_complete
                    : null,
                onPressed: () => _confirmAndDownload(
                  context: context,
                  provider: provider,
                  settings: settings,
                  label: tr.offline_images_tab_all,
                  entries: _allEntries,
                ),
              )
            else if (_selectedTab == 1)
              Column(
                children: [
                  _buildDownloadRow(
                    title: tr.offline_images_pack_normal_title,
                    subtitle: tr.offline_images_pack_normal_sub
                        .replaceAll(
                          '{size}',
                          formatOfflineBytes(normalEstimate.estimatedMissingBytes),
                        )
                        .replaceAll('{missing}', '${normalEstimate.missingCount}')
                        .replaceAll('{local}', '${normalEstimate.alreadyLocalCount}'),
                    badge: tr.offline_images_badge_default,
                    buttonLabel: normalEstimate.isComplete
                        ? tr.offline_images_btn_complete
                        : tr.offline_images_btn_download,
                    enabled: !isBusy && normalEstimate.missingCount > 0,
                    onPressed: () => _confirmAndDownload(
                      context: context,
                      provider: provider,
                      settings: settings,
                      label: tr.offline_images_pack_normal_title,
                      entries: _normalEntries,
                    ),
                  ),
                  const Divider(height: 16),
                  _buildDownloadRow(
                    title: tr.offline_images_pack_shiny_title,
                    subtitle: tr.offline_images_pack_shiny_sub
                        .replaceAll(
                          '{size}',
                          formatOfflineBytes(shinyEstimate.estimatedMissingBytes),
                        )
                        .replaceAll('{missing}', '${shinyEstimate.missingCount}')
                        .replaceAll('{local}', '${shinyEstimate.alreadyLocalCount}'),
                    buttonLabel: shinyEstimate.isComplete
                        ? tr.offline_images_btn_complete
                        : tr.offline_images_btn_download,
                    enabled: !isBusy && shinyEstimate.missingCount > 0,
                    onPressed: () => _confirmAndDownload(
                      context: context,
                      provider: provider,
                      settings: settings,
                      label: tr.offline_images_pack_shiny_title,
                      entries: _shinyEntries,
                    ),
                  ),
                  const Divider(height: 16),
                  _buildDownloadRow(
                    title: tr.offline_images_pack_sprites_title,
                    subtitle: tr.offline_images_pack_sprites_sub
                        .replaceAll(
                          '{size}',
                          formatOfflineBytes(spriteEstimate.estimatedMissingBytes),
                        )
                        .replaceAll('{missing}', '${spriteEstimate.missingCount}'),
                    badge: tr.offline_images_badge_small,
                    buttonLabel: spriteEstimate.isComplete
                        ? tr.offline_images_btn_complete
                        : tr.offline_images_btn_download,
                    enabled: !isBusy && spriteEstimate.missingCount > 0,
                    onPressed: () => _confirmAndDownload(
                      context: context,
                      provider: provider,
                      settings: settings,
                      label: tr.offline_images_pack_sprites_title,
                      entries: _spriteEntries,
                    ),
                  ),
                ],
              )
            else
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    tr.offline_images_dex_dedup_hint,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.hintColor,
                    ),
                  ),
                  const SizedBox(height: 10),
                  if (userDexes.isEmpty)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      child: Text(tr.offline_images_dex_empty),
                    )
                  else
                    ...userDexes.map((dex) {
                      final entries = _getCachedDexEntries(dex);
                      final est = OfflineImageCatalog.estimateDownload(
                        entries,
                        OfflineImageStore.instance,
                        stats: provider.stats,
                      );
                      final isHighlighted = widget.initialDexId == dex.id;
                      return Container(
                        key: Key('offline_dex_row_${dex.id}'),
                        margin: const EdgeInsets.only(bottom: 8),
                        padding: isHighlighted
                            ? const EdgeInsets.all(10)
                            : const EdgeInsets.symmetric(vertical: 6),
                        decoration: isHighlighted
                            ? BoxDecoration(
                                color: theme.colorScheme.primary
                                    .withValues(alpha: 0.1),
                                borderRadius: BorderRadius.circular(10),
                                border: Border.all(
                                  color: theme.colorScheme.primary,
                                ),
                              )
                            : null,
                        child: _buildDownloadRow(
                          title: dex.title,
                          subtitle: est.isComplete
                              ? tr.offline_images_dex_row_complete
                                  .replaceAll('{total}', '${est.totalCount}')
                              : tr.offline_images_dex_row_sub
                                  .replaceAll('{total}', '${est.totalCount}')
                                  .replaceAll('{local}', '${est.alreadyLocalCount}')
                                  .replaceAll(
                                    '{size}',
                                    formatOfflineBytes(est.estimatedMissingBytes),
                                  )
                                  .replaceAll('{missing}', '${est.missingCount}'),
                          badge: isHighlighted
                              ? tr.offline_images_badge_selected
                              : (est.isComplete
                                  ? tr.offline_images_badge_complete
                                  : null),
                          buttonLabel: est.isComplete
                              ? tr.offline_images_btn_complete
                              : tr.offline_images_btn_download,
                          enabled: !isBusy && est.missingCount > 0,
                          onPressed: () => _confirmAndDownload(
                            context: context,
                            provider: provider,
                            settings: settings,
                            label: dex.title,
                            entries: entries,
                          ),
                        ),
                      );
                    }),
                ],
              ),
          ],
        ),
      ),
    );
  }

  Widget _tabButton(String label, int index, Key key) {
    final selected = _selectedTab == index;
    final theme = Theme.of(context);
    return Expanded(
      child: InkWell(
        key: key,
        borderRadius: BorderRadius.circular(10),
        onTap: () => setState(() => _selectedTab = index),
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 4),
          decoration: BoxDecoration(
            color: selected
                ? theme.colorScheme.primary.withValues(alpha: 0.14)
                : theme.colorScheme.surfaceContainerHighest,
            borderRadius: BorderRadius.circular(10),
          ),
          alignment: Alignment.center,
          child: Text(
            label,
            overflow: TextOverflow.ellipsis,
            maxLines: 1,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: selected
                  ? theme.colorScheme.primary
                  : theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildDownloadRow({
    required String title,
    required String subtitle,
    required String buttonLabel,
    required bool enabled,
    required VoidCallback onPressed,
    String? badge,
    bool primary = false,
  }) {
    final theme = Theme.of(context);
    return Wrap(
      alignment: WrapAlignment.spaceBetween,
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: 12,
      runSpacing: 8,
      children: [
        ConstrainedBox(
          constraints: const BoxConstraints(minWidth: 160, maxWidth: 460),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Wrap(
                spacing: 6,
                runSpacing: 4,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Text(
                    title,
                    style: const TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  if (badge != null)
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: theme.colorScheme.primary.withValues(alpha: 0.14),
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Text(
                        badge,
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: theme.colorScheme.primary,
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 2),
              Text(
                subtitle,
                style: theme.textTheme.bodySmall?.copyWith(color: theme.hintColor),
              ),
            ],
          ),
        ),
        if (primary)
          FilledButton(
            onPressed: enabled ? onPressed : null,
            child: Text(buttonLabel),
          )
        else
          FilledButton.tonal(
            onPressed: enabled ? onPressed : null,
            child: Text(buttonLabel),
          ),
      ],
    );
  }

  Widget _buildNetworkCard(
    BuildContext context,
    Translations tr,
    OfflineImageProvider provider,
    SettingsProvider settings,
  ) {
    return Card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
            child: Text(
              tr.offline_images_network_section,
              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
            ),
          ),
          SwitchListTile(
            key: const Key('offline_images_wifi_only_switch'),
            title: Text(tr.offline_images_wifi_only_title),
            subtitle: Text(tr.offline_images_wifi_only_sub),
            value: settings.wifiOnlyImageDownloads,
            onChanged: (val) async {
              await settings.setWifiOnlyImageDownloads(val);
              provider.notifyWifiOnlySettingChanged();
            },
          ),
          const Divider(height: 1),
          SwitchListTile(
            key: const Key('offline_images_offline_only_switch'),
            title: Text(tr.offline_images_offline_only_title),
            subtitle: Text(tr.offline_images_offline_only_sub),
            value: settings.offlineImagesOnly,
            onChanged: (val) => settings.setOfflineImagesOnly(val),
          ),
        ],
      ),
    );
  }

  Widget _buildCleanupCard(
    BuildContext context,
    Translations tr,
    OfflineImageProvider provider,
    OfflineStorageStats stats,
    List<UserDex> userDexes,
  ) {
    final theme = Theme.of(context);
    final isBusy = provider.isDeleting;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              tr.offline_images_cleanup_section,
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                OutlinedButton(
                  onPressed: isBusy || stats.shinyArtworkFiles == 0
                      ? null
                      : () => _confirmAndDelete(
                            context: context,
                            title: tr.offline_images_confirm_del_shiny_title,
                            description: tr.offline_images_confirm_del_shiny_desc,
                            bytesToFree: stats.shinyArtworkBytes,
                            action: () => provider.deleteCategory(
                              OfflineImageCategory.shinyArtwork,
                            ),
                          ),
                  child: Text(
                    tr.offline_images_delete_shiny_btn.replaceAll(
                      '{size}',
                      formatOfflineBytes(stats.shinyArtworkBytes),
                    ),
                  ),
                ),
                OutlinedButton(
                  key: const Key('offline_images_delete_unused_btn'),
                  onPressed: isBusy ||
                          _loadingCatalog ||
                          _allPokemon.isEmpty ||
                          stats.totalFiles == 0 ||
                          _unusedBytes == 0
                      ? null
                      : () {
                          final referenced =
                              OfflineImageCatalog.collectReferencedPaths(
                            userDexes,
                            _allPokemon,
                            _specialObtainables,
                          );
                          unawaited(
                            _confirmAndDelete(
                              context: context,
                              title: tr.offline_images_confirm_del_unused_title,
                              description:
                                  tr.offline_images_confirm_del_unused_desc,
                              bytesToFree: _unusedBytes,
                              action: () => provider.deleteUnused(referenced),
                            ),
                          );
                        },
                  child: Text(
                    tr.offline_images_delete_unused_btn.replaceAll(
                      '{size}',
                      formatOfflineBytes(_unusedBytes),
                    ),
                  ),
                ),
                FilledButton.tonal(
                  style: FilledButton.styleFrom(
                    backgroundColor:
                        theme.colorScheme.error.withValues(alpha: 0.14),
                    foregroundColor: theme.colorScheme.error,
                  ),
                  onPressed: isBusy || stats.totalFiles == 0
                      ? null
                      : () => _confirmAndDelete(
                            context: context,
                            title: tr.offline_images_confirm_del_all_title,
                            description: tr.offline_images_confirm_del_all_desc,
                            bytesToFree: stats.totalBytes,
                            action: provider.deleteAll,
                          ),
                  child: Text(
                    tr.offline_images_delete_all_btn.replaceAll(
                      '{size}',
                      formatOfflineBytes(stats.totalBytes),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
