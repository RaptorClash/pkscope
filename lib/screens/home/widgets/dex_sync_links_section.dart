import 'package:material_ui/material_ui.dart';

import '../../../i18n/strings.g.dart';
import '../../../models/user_dex.dart';
import '../../../providers/dex_provider.dart';
import '../../../theme/pkscope_theme_builder.dart';
import '../../../utils/notification_helper.dart';

/// Embedded configuration section inside `EditDexDialog` for managing
/// per-Dex directional/bidirectional auto-sync links and one-time backfill.
class DexSyncLinksSection extends StatelessWidget {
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

  Future<void> _showAddLinkDialog(BuildContext context) async {
    final existingTargets = links.map((l) => l.targetDexId).toSet();
    final available = provider.userDexes
        .where((d) => d.id != dex.id && !existingTargets.contains(d.id))
        .toList();

    if (available.isEmpty) {
      NotificationHelper.showWarning(t.dex_sync_links_no_targets);
      return;
    }

    final selected = await showDialog<UserDex>(
      context: context,
      builder: (ctx) => SimpleDialog(
        title: Text(t.dex_sync_links_add),
        children: [
          for (final target in available)
            SimpleDialogOption(
              onPressed: () => Navigator.pop(ctx, target),
              child: Row(
                children: [
                  Icon(
                    target.isShinyDex ? Icons.auto_awesome : Icons.catching_pokemon,
                    size: 18,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      target.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );

    if (selected != null) {
      onLinksChanged([...links, DexSyncLink(targetDexId: selected.id)]);
    }
  }

  Future<void> _runBackfill(BuildContext context) async {
    // Persist current pending links first so newly added links can backfill immediately.
    await provider.updateDexSyncLinks(
      dex.id,
      links,
      bidirectionalTargetIds: bidirectionalTargetIds,
    );
    final count = await provider.backfillSyncLinks(dex.id);
    if (!context.mounted) return;
    if (count > 0) {
      NotificationHelper.showSuccess(
        t.dex_sync_backfill_done(count: count),
      );
    } else {
      NotificationHelper.showInfo(t.dex_sync_backfill_none);
    }
  }

  void _updateLink(int index, DexSyncLink updated) {
    final next = List<DexSyncLink>.from(links);
    next[index] = updated;
    onLinksChanged(next);
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final sem = PkScopeSemanticColors.of(context);
    List<UserDex> allDexes = const [];
    try {
      allDexes = provider.userDexes;
    } catch (_) {
      allDexes = const [];
    }
    final dexById = <String, UserDex>{for (final d in allDexes) d.id: d};

    return ExpansionTile(
      leading: const Icon(Icons.link),
      title: Text(t.dex_sync_links_title),
      childrenPadding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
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
        const SizedBox(height: 10),
        if (links.isEmpty)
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
          for (int i = 0; i < links.length; i++)
            Builder(
              builder: (context) {
                final link = links[i];
                final target = dexById[link.targetDexId];
                final targetTitle = target?.title ?? link.targetDexId;
                final isBidirectional =
                    bidirectionalTargetIds.contains(link.targetDexId);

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
                          Icon(Icons.link, size: 16, color: cs.primary),
                          const SizedBox(width: 6),
                          Expanded(
                            child: Text(
                              targetTitle,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(fontWeight: FontWeight.bold),
                            ),
                          ),
                          IconButton(
                            icon: const Icon(Icons.close, size: 18),
                            tooltip: t.dex_sync_links_remove,
                            visualDensity: VisualDensity.compact,
                            onPressed: () {
                              final nextLinks = List<DexSyncLink>.from(links)
                                ..removeAt(i);
                              final nextBidir = Set<String>.from(bidirectionalTargetIds)
                                ..remove(link.targetDexId);
                              onLinksChanged(nextLinks);
                              onBidirectionalChanged(nextBidir);
                            },
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      DropdownButtonFormField<bool>(
                        key: Key('dex_sync_dir_${link.targetDexId}'),
                        initialValue: isBidirectional,
                        isDense: true,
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
                            child: Text(t.dex_sync_dir_outgoing),
                          ),
                          DropdownMenuItem(
                            value: true,
                            child: Text(t.dex_sync_dir_bidirectional),
                          ),
                        ],
                        onChanged: (val) {
                          final next = Set<String>.from(bidirectionalTargetIds);
                          if (val == true) {
                            next.add(link.targetDexId);
                          } else {
                            next.remove(link.targetDexId);
                          }
                          onBidirectionalChanged(next);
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
                                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                                  color: sem.shiny,
                                ),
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
                            label: Text(t.dex_sync_opt_caught),
                            selected: link.syncCaught,
                            visualDensity: VisualDensity.compact,
                            onSelected: (v) =>
                                _updateLink(i, link.copyWith(syncCaught: v)),
                          ),
                          FilterChip(
                            label: Text(t.dex_sync_opt_shiny),
                            selected: link.syncShiny,
                            visualDensity: VisualDensity.compact,
                            onSelected: (v) =>
                                _updateLink(i, link.copyWith(syncShiny: v)),
                          ),
                          FilterChip(
                            label: Text(t.dex_sync_opt_alpha),
                            selected: link.syncAlpha,
                            visualDensity: VisualDensity.compact,
                            onSelected: (v) =>
                                _updateLink(i, link.copyWith(syncAlpha: v)),
                          ),
                          FilterChip(
                            label: Text(t.dex_sync_opt_unmark),
                            selected: link.syncUnmark,
                            visualDensity: VisualDensity.compact,
                            onSelected: (v) =>
                                _updateLink(i, link.copyWith(syncUnmark: v)),
                          ),
                          FilterChip(
                            label: Text(t.dex_sync_opt_form_fallback),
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
              label: Text(t.dex_sync_links_add),
              onPressed: () => _showAddLinkDialog(context),
            ),
            if (links.isNotEmpty)
              OutlinedButton.icon(
                key: const Key('dex_sync_backfill_btn'),
                icon: const Icon(Icons.sync, size: 18),
                label: Text(t.dex_sync_backfill_btn),
                onPressed: () => _runBackfill(context),
              ),
          ],
        ),
      ],
    );
  }
}
