import 'package:material_ui/material_ui.dart';

import '../../../i18n/strings.g.dart';
import '../../../models/user_dex.dart';
import '../../../providers/dex_provider.dart';
import '../../../theme/pkscope_theme_builder.dart';
import '../../../utils/dex_logic_helper.dart';
import '../../../utils/notification_helper.dart';

/// Embedded configuration section inside `EditDexDialog` for managing
/// per-Dex directional/bidirectional auto-sync links and one-time backfill.
class DexSyncLinksSection extends StatefulWidget {
  final UserDex dex;
  final DexProvider provider;
  final List<DexSyncLink> links;
  final Set<String> bidirectionalTargetIds;
  final ValueChanged<List<DexSyncLink>> onLinksChanged;
  final ValueChanged<Set<String>> onBidirectionalChanged;

  const DexSyncLinksSection({
    super.key,
    required this.dex,
    required this.provider,
    required this.links,
    required this.bidirectionalTargetIds,
    required this.onLinksChanged,
    required this.onBidirectionalChanged,
  });

  @override
  State<DexSyncLinksSection> createState() => _DexSyncLinksSectionState();
}

class _DexSyncLinksSectionState extends State<DexSyncLinksSection> {
  bool _isBackfilling = false;

  List<UserDex> _safeUserDexes() {
    try {
      return widget.provider.userDexes;
    } catch (_) {
      return const [];
    }
  }

  Map<String, String> _buildFolderTitleByDexId() {
    final result = <String, String>{};
    try {
      final folderById = <String, String>{
        for (final f in widget.provider.folders) f.id: f.title,
      };
      for (final entry in widget.provider.structure.entries) {
        final folderTitle = folderById[entry.key];
        if (folderTitle == null || folderTitle.isEmpty) continue;
        for (final childId in entry.value) {
          if (!childId.startsWith('folder_')) {
            result[childId] = folderTitle;
          }
        }
      }
    } catch (_) {}
    return result;
  }

  Future<void> _showAddLinkDialog(BuildContext context) async {
    final existingTargets = widget.links.map((l) => l.targetDexId).toSet();
    final available = _safeUserDexes()
        .where((d) => d.id != widget.dex.id && !existingTargets.contains(d.id))
        .toList();

    if (available.isEmpty) {
      NotificationHelper.showWarning(t.dex_sync_links_no_targets);
      return;
    }

    final folderByDexId = _buildFolderTitleByDexId();
    final selected = await showDialog<UserDex>(
      context: context,
      builder: (ctx) => _DexLinkPickerDialog(
        candidates: available,
        provider: widget.provider,
        folderTitleByDexId: folderByDexId,
      ),
    );

    if (selected != null) {
      widget.onLinksChanged([
        ...widget.links,
        DexSyncLink(targetDexId: selected.id),
      ]);
    }
  }

  Future<void> _runBackfill(BuildContext context) async {
    if (_isBackfilling) return;
    setState(() => _isBackfilling = true);
    try {
      // Persist current pending links first so newly added links can backfill immediately.
      await widget.provider.updateDexSyncLinks(
        widget.dex.id,
        widget.links,
        bidirectionalTargetIds: widget.bidirectionalTargetIds,
      );
      final count = await widget.provider.backfillSyncLinks(widget.dex.id);
      if (!context.mounted) return;
      if (count > 0) {
        NotificationHelper.showSuccess(
          t.dex_sync_backfill_done(count: count),
        );
      } else {
        NotificationHelper.showInfo(t.dex_sync_backfill_none);
      }
    } finally {
      if (mounted) {
        setState(() => _isBackfilling = false);
      }
    }
  }

  void _updateLink(int index, DexSyncLink updated) {
    final next = List<DexSyncLink>.from(widget.links);
    next[index] = updated;
    widget.onLinksChanged(next);
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final sem = PkScopeSemanticColors.of(context);
    final allDexes = _safeUserDexes();
    final dexById = <String, UserDex>{for (final d in allDexes) d.id: d};
    final incomingOneWay = allDexes
        .where(
          (d) =>
              d.id != widget.dex.id &&
              d.syncLinks.any((l) => l.targetDexId == widget.dex.id) &&
              !widget.bidirectionalTargetIds.contains(d.id),
        )
        .toList();

    return ExpansionTile(
      leading: const Icon(Icons.link),
      title: Row(
        children: [
          Flexible(
            child: Text(
              t.dex_sync_links_title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
          if (widget.links.isNotEmpty) ...[
            const SizedBox(width: 8),
            Container(
              key: const Key('dex_sync_links_count_badge'),
              padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
              decoration: BoxDecoration(
                color: cs.primaryContainer,
                borderRadius: BorderRadius.circular(999),
              ),
              child: Text(
                '${widget.links.length}',
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.bold,
                  color: cs.onPrimaryContainer,
                ),
              ),
            ),
          ],
        ],
      ),
      childrenPadding: const EdgeInsets.fromLTRB(4, 0, 4, 12),
      children: [
        Align(
          alignment: Alignment.centerLeft,
          child: Text(
            t.dex_sync_links_subtitle,
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
              color: cs.onSurfaceVariant,
            ),
          ),
        ),
        if (incomingOneWay.isNotEmpty) ...[
          const SizedBox(height: 10),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
            decoration: BoxDecoration(
              color: cs.secondaryContainer.withValues(alpha: 0.45),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(
                color: cs.outlineVariant.withValues(alpha: 0.45),
              ),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(
                  Icons.call_received,
                  size: 16,
                  color: cs.onSecondaryContainer,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    '${t.dex_sync_incoming_label} ${incomingOneWay.map((d) => d.title).join(', ')}',
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: cs.onSecondaryContainer,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
        const SizedBox(height: 10),
        if (widget.links.isEmpty)
          Align(
            alignment: Alignment.centerLeft,
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: Text(
                t.dex_sync_links_empty,
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  fontStyle: FontStyle.italic,
                  color: cs.onSurfaceVariant,
                ),
              ),
            ),
          )
        else
          for (int i = 0; i < widget.links.length; i++)
            Builder(
              builder: (context) {
                final link = widget.links[i];
                final target = dexById[link.targetDexId];
                final targetTitle = target?.title ?? link.targetDexId;
                final String? targetRegion = target != null
                    ? (t['region_${target.region}'] ?? target.region)
                    : null;
                final isBidirectional =
                    widget.bidirectionalTargetIds.contains(link.targetDexId);

                return Container(
                  margin: const EdgeInsets.only(bottom: 10),
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: cs.surfaceContainerHighest.withValues(alpha: 0.35),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: cs.outlineVariant.withValues(alpha: 0.5),
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Icon(
                            target?.isShinyDex == true
                                ? Icons.auto_awesome
                                : Icons.catching_pokemon,
                            size: 18,
                            color: target?.isShinyDex == true
                                ? sem.shiny
                                : cs.primary,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  targetTitle,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                                if (targetRegion != null)
                                  Text(
                                    targetRegion,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: Theme.of(context)
                                        .textTheme
                                        .bodySmall
                                        ?.copyWith(color: cs.onSurfaceVariant),
                                  ),
                              ],
                            ),
                          ),
                          IconButton(
                            icon: const Icon(Icons.close, size: 18),
                            tooltip: t.dex_sync_links_remove,
                            visualDensity: VisualDensity.compact,
                            onPressed: () {
                              final nextLinks =
                                  List<DexSyncLink>.from(widget.links)
                                    ..removeAt(i);
                              final nextBidir = Set<String>.from(
                                widget.bidirectionalTargetIds,
                              )..remove(link.targetDexId);
                              widget.onLinksChanged(nextLinks);
                              widget.onBidirectionalChanged(nextBidir);
                            },
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      DropdownButtonFormField<bool>(
                        key: Key('dex_sync_dir_${link.targetDexId}'),
                        initialValue: isBidirectional,
                        isDense: true,
                        isExpanded: true,
                        decoration: const InputDecoration(
                          border: OutlineInputBorder(),
                          contentPadding: EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 8,
                          ),
                        ),
                        items: [
                          DropdownMenuItem(
                            value: false,
                            child: Text(
                              t.dex_sync_dir_outgoing,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          DropdownMenuItem(
                            value: true,
                            child: Text(
                              t.dex_sync_dir_bidirectional,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ],
                        onChanged: (val) {
                          final next = Set<String>.from(
                            widget.bidirectionalTargetIds,
                          );
                          if (val == true) {
                            next.add(link.targetDexId);
                          } else {
                            next.remove(link.targetDexId);
                          }
                          widget.onBidirectionalChanged(next);
                        },
                      ),
                      if (target?.isShinyDex == true) ...[
                        const SizedBox(height: 6),
                        Row(
                          children: [
                            Icon(Icons.info_outline, size: 14, color: sem.shiny),
                            const SizedBox(width: 6),
                            Expanded(
                              child: Text(
                                t.dex_sync_shiny_guard_hint,
                                style: Theme.of(context)
                                    .textTheme
                                    .bodySmall
                                    ?.copyWith(color: sem.shiny),
                              ),
                            ),
                          ],
                        ),
                      ],
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 6,
                        runSpacing: 4,
                        children: [
                          FilterChip(
                            label: Text(
                              t.dex_sync_opt_caught,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                            selected: link.syncCaught,
                            visualDensity: VisualDensity.compact,
                            onSelected: (v) =>
                                _updateLink(i, link.copyWith(syncCaught: v)),
                          ),
                          FilterChip(
                            label: Text(
                              t.dex_sync_opt_shiny,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                            selected: link.syncShiny,
                            visualDensity: VisualDensity.compact,
                            onSelected: (v) =>
                                _updateLink(i, link.copyWith(syncShiny: v)),
                          ),
                          FilterChip(
                            label: Text(
                              t.dex_sync_opt_alpha,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                            selected: link.syncAlpha,
                            visualDensity: VisualDensity.compact,
                            onSelected: (v) =>
                                _updateLink(i, link.copyWith(syncAlpha: v)),
                          ),
                          FilterChip(
                            label: Text(
                              t.dex_sync_opt_unmark,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                            selected: link.syncUnmark,
                            visualDensity: VisualDensity.compact,
                            onSelected: (v) =>
                                _updateLink(i, link.copyWith(syncUnmark: v)),
                          ),
                          FilterChip(
                            label: Text(
                              t.dex_sync_opt_form_fallback,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                            ),
                            selected: link.matchBaseSpeciesForForms,
                            visualDensity: VisualDensity.compact,
                            onSelected: (v) => _updateLink(
                              i,
                              link.copyWith(matchBaseSpeciesForForms: v),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                );
              },
            ),
        const SizedBox(height: 6),
        Wrap(
          spacing: 8,
          runSpacing: 6,
          children: [
            FilledButton.tonalIcon(
              key: const Key('dex_sync_add_link_btn'),
              icon: const Icon(Icons.add_link, size: 18),
              label: Text(
                t.dex_sync_links_add,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
              onPressed: () => _showAddLinkDialog(context),
            ),
            if (widget.links.isNotEmpty)
              OutlinedButton.icon(
                key: const Key('dex_sync_backfill_btn'),
                icon: _isBackfilling
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.sync, size: 18),
                label: Text(
                  t.dex_sync_backfill_btn,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
                onPressed: _isBackfilling ? null : () => _runBackfill(context),
              ),
          ],
        ),
      ],
    );
  }
}

class _DexLinkPickerDialog extends StatefulWidget {
  final List<UserDex> candidates;
  final DexProvider provider;
  final Map<String, String> folderTitleByDexId;

  const _DexLinkPickerDialog({
    required this.candidates,
    required this.provider,
    required this.folderTitleByDexId,
  });

  @override
  State<_DexLinkPickerDialog> createState() => _DexLinkPickerDialogState();
}

class _DexLinkPickerDialogState extends State<_DexLinkPickerDialog> {
  final TextEditingController _searchController = TextEditingController();
  String _query = '';

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  int _safeCaughtCount(UserDex dex) {
    try {
      return widget.provider.getCaughtCount(dex);
    } catch (_) {
      return DexLogicHelper.getCaughtCount(dex);
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final sem = PkScopeSemanticColors.of(context);
    final q = _query.trim().toLowerCase();

    final filtered = widget.candidates.where((target) {
      if (q.isEmpty) return true;
      final regionName = (t['region_${target.region}'] ?? target.region);
      final folderTitle = widget.folderTitleByDexId[target.id] ?? '';
      return target.title.toLowerCase().contains(q) ||
          regionName.toLowerCase().contains(q) ||
          target.region.toLowerCase().contains(q) ||
          folderTitle.toLowerCase().contains(q);
    }).toList();

    return AlertDialog(
      title: Text(t.dex_sync_links_add),
      content: SizedBox(
        width: 420,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxHeight: 380),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                key: const Key('dex_sync_picker_search'),
                controller: _searchController,
                onChanged: (value) => setState(() => _query = value),
                decoration: InputDecoration(
                  hintText: t.dex_sync_picker_search_hint,
                  isDense: true,
                  prefixIcon: const Icon(Icons.search, size: 20),
                  suffixIcon: _query.isNotEmpty
                      ? IconButton(
                          key: const Key('dex_sync_picker_clear_btn'),
                          icon: const Icon(Icons.close, size: 18),
                          tooltip: t.search_clear_tooltip,
                          onPressed: () {
                            _searchController.clear();
                            setState(() => _query = '');
                          },
                        )
                      : null,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
              ),
              const SizedBox(height: 12),
              if (filtered.isEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 28),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.search_off,
                        size: 36,
                        color: cs.onSurfaceVariant,
                      ),
                      const SizedBox(height: 8),
                      Text(
                        t.dex_sync_picker_no_matches,
                        textAlign: TextAlign.center,
                        style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                          color: cs.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                )
              else
                Flexible(
                  child: ListView.separated(
                    shrinkWrap: true,
                    itemCount: filtered.length,
                    separatorBuilder: (_, _) => const Divider(height: 1),
                    itemBuilder: (ctx, index) {
                      final target = filtered[index];
                      final regionName =
                          t['region_${target.region}'] ?? target.region;
                      final folderName = widget.folderTitleByDexId[target.id];
                      final caught = _safeCaughtCount(target);
                      final subtitleParts = <String>[
                        regionName,
                        if (folderName != null && folderName.isNotEmpty)
                          folderName,
                        '${t.caught}: $caught',
                      ];

                      return ListTile(
                        dense: true,
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 2,
                        ),
                        leading: CircleAvatar(
                          radius: 17,
                          backgroundColor: (target.isShinyDex
                                  ? sem.shiny
                                  : cs.primary)
                              .withValues(alpha: 0.16),
                          child: Icon(
                            target.isShinyDex
                                ? Icons.auto_awesome
                                : Icons.catching_pokemon,
                            size: 18,
                            color: target.isShinyDex ? sem.shiny : cs.primary,
                          ),
                        ),
                        title: Text(
                          target.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontWeight: FontWeight.w600),
                        ),
                        subtitle: Text(
                          subtitleParts.join(' • '),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        onTap: () => Navigator.pop(ctx, target),
                      );
                    },
                  ),
                ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(t.cancel),
        ),
      ],
    );
  }
}
