import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../i18n/strings.g.dart';
import '../../../models/dex_view_models.dart';
import '../../../models/user_dex.dart';
import '../../../providers/dex_provider.dart';
import '../../../utils/region_game_helper.dart';
import '../../../widgets/universal_poke_image.dart';

/// Compact expandable card on `PokemonInfoPage` for editing optional per-entry
/// collector metadata: Poké Ball, catch date, origin game, and custom notes.
///
/// Always editable (even when the Pokémon is not marked caught), matching the
/// lifecycle of languages, ribbons, and tera types.
class CollectorMetadataCard extends StatefulWidget {
  final DexDisplayEntry entry;
  final String dexId;

  const CollectorMetadataCard({
    super.key,
    required this.entry,
    required this.dexId,
  });

  @override
  State<CollectorMetadataCard> createState() => _CollectorMetadataCardState();
}

class _CollectorMetadataCardState extends State<CollectorMetadataCard> {
  static const Duration _noteDebounceDuration = Duration(milliseconds: 400);

  late TextEditingController _notesController;
  late FocusNode _notesFocusNode;
  Timer? _noteDebounce;
  String? _pendingNote;
  bool _hasPendingNote = false;
  DexProvider? _providerRef;
  String _lastEntryId = '';
  String _lastDexId = '';

  @override
  void initState() {
    super.initState();
    _notesController = TextEditingController();
    _notesFocusNode = FocusNode()..addListener(_handleNoteFocusChange);
    _lastEntryId = widget.entry.uniqueId;
    _lastDexId = widget.dexId;
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _providerRef = Provider.of<DexProvider>(context, listen: false);
    final meta = _readCurrentMetadata(_providerRef!);
    if (!_notesFocusNode.hasFocus && !_hasPendingNote) {
      _syncControllerText(meta.notes ?? '');
    }
  }

  @override
  void didUpdateWidget(covariant CollectorMetadataCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.entry.uniqueId != widget.entry.uniqueId ||
        oldWidget.dexId != widget.dexId) {
      _flushPendingNoteFor(oldWidget.dexId, oldWidget.entry.uniqueId);
      _lastDexId = widget.dexId;
      _lastEntryId = widget.entry.uniqueId;
      final meta = _providerRef != null
          ? _readCurrentMetadata(_providerRef!)
          : const PokemonEntryMetadata.empty();
      _syncControllerText(meta.notes ?? '');
    }
  }

  @override
  void dispose() {
    _noteDebounce?.cancel();
    _flushPendingNoteFor(_lastDexId, _lastEntryId);
    _notesFocusNode.removeListener(_handleNoteFocusChange);
    _notesFocusNode.dispose();
    _notesController.dispose();
    super.dispose();
  }

  void _syncControllerText(String nextText) {
    if (_notesController.text != nextText) {
      _notesController.text = nextText;
      _notesController.selection = TextSelection.collapsed(
        offset: nextText.length,
      );
    }
  }

  PokemonEntryMetadata _readCurrentMetadata(
    DexProvider provider, {
    String? dexId,
    String? uniqueId,
  }) {
    final targetDexId = dexId ?? widget.dexId;
    final targetUniqueId = uniqueId ?? widget.entry.uniqueId;
    final dex = provider.userDexes.firstWhere(
      (d) => d.id == targetDexId,
      orElse: () => UserDex.fallback(targetDexId),
    );
    return dex.entryMetadata[targetUniqueId] ?? const PokemonEntryMetadata.empty();
  }

  void _handleNoteFocusChange() {
    if (!_notesFocusNode.hasFocus) {
      _flushPendingNoteFor(widget.dexId, widget.entry.uniqueId);
    }
  }

  void _onNoteChanged(String value) {
    _pendingNote = value;
    _hasPendingNote = true;
    _noteDebounce?.cancel();
    _noteDebounce = Timer(_noteDebounceDuration, () {
      _flushPendingNoteFor(widget.dexId, widget.entry.uniqueId);
    });
  }

  void _flushPendingNoteFor(String dexId, String uniqueId) {
    if (!_hasPendingNote || _providerRef == null) return;
    _noteDebounce?.cancel();
    final note = _pendingNote;
    _hasPendingNote = false;
    _pendingNote = null;

    final current = _readCurrentMetadata(
      _providerRef!,
      dexId: dexId,
      uniqueId: uniqueId,
    );
    final normalized = (note ?? '').trim();
    final next = normalized.isEmpty
        ? current.copyWith(clearNotes: true)
        : current.copyWith(notes: normalized);
    if (next != current) {
      _providerRef!.updatePokemonMetadata(dexId, uniqueId, next);
    }
  }

  Future<void> _updateMetadata(
    DexProvider provider,
    PokemonEntryMetadata next,
  ) async {
    _noteDebounce?.cancel();
    _hasPendingNote = false;
    _pendingNote = null;
    await provider.updatePokemonMetadata(
      widget.dexId,
      widget.entry.uniqueId,
      next,
    );
  }

  static String _formatIsoDate(DateTime date) {
    final y = date.year.toString().padLeft(4, '0');
    final m = date.month.toString().padLeft(2, '0');
    final d = date.day.toString().padLeft(2, '0');
    return '$y-$m-$d';
  }

  static String _translateBall(String key) {
    final i18nKey = 'ball_$key';
    final translated = t[i18nKey];
    if (translated is String && translated != i18nKey && translated.isNotEmpty) {
      return translated;
    }
    return key
        .split('_')
        .map((s) => s.isNotEmpty ? s[0].toUpperCase() + s.substring(1) : '')
        .join(' ');
  }

  Future<void> _showBallPicker(
    BuildContext context,
    DexProvider provider,
    PokemonEntryMetadata current,
  ) async {
    final ballEntries = provider.ballUrls.entries.toList()
      ..sort((a, b) => _translateBall(a.key).compareTo(_translateBall(b.key)));
    String query = '';

    final selected = await showModalBottomSheet<String?>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (sheetContext) {
        return StatefulBuilder(
          builder: (ctx, setSheetState) {
            final filtered = query.trim().isEmpty
                ? ballEntries
                : ballEntries.where((e) {
                    final label = _translateBall(e.key).toLowerCase();
                    final q = query.trim().toLowerCase();
                    return label.contains(q) || e.key.toLowerCase().contains(q);
                  }).toList();

            return Padding(
              padding: EdgeInsets.only(
                bottom: MediaQuery.of(ctx).viewInsets.bottom,
              ),
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  maxHeight: MediaQuery.of(ctx).size.height * 0.72,
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
                      child: Row(
                        children: [
                          Expanded(
                            child: Text(
                              t.collector_metadata_ball_select,
                              style: Theme.of(ctx).textTheme.titleMedium
                                  ?.copyWith(fontWeight: FontWeight.bold),
                            ),
                          ),
                          IconButton(
                            onPressed: () => Navigator.of(ctx).pop(current.ball),
                            icon: const Icon(Icons.close),
                          ),
                        ],
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 4,
                      ),
                      child: TextField(
                        decoration: InputDecoration(
                          prefixIcon: const Icon(Icons.search),
                          hintText: t.collector_metadata_ball_search,
                          isDense: true,
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(10),
                          ),
                        ),
                        onChanged: (v) => setSheetState(() => query = v),
                      ),
                    ),
                    Flexible(
                      child: ListView(
                        shrinkWrap: true,
                        padding: const EdgeInsets.all(12),
                        children: [
                          ListTile(
                            leading: const Icon(Icons.block, size: 22),
                            title: Text(t.collector_metadata_ball_none),
                            trailing: current.ball == null
                                ? const Icon(Icons.check, color: Colors.green)
                                : null,
                            onTap: () => Navigator.of(ctx).pop(''),
                          ),
                          const Divider(height: 8),
                          ...filtered.map((ball) {
                            final isSelected = current.ball == ball.key;
                            final hasUrl = ball.value.trim().isNotEmpty;
                            return ListTile(
                              leading: hasUrl
                                  ? UniversalPokeImage(
                                      imageUrl: ball.value,
                                      width: 24,
                                      height: 24,
                                      errorIconSize: 20,
                                    )
                                  : const Icon(Icons.catching_pokemon, size: 22),
                              title: Text(_translateBall(ball.key)),
                              trailing: isSelected
                                  ? const Icon(Icons.check, color: Colors.green)
                                  : null,
                              onTap: () => Navigator.of(ctx).pop(ball.key),
                            );
                          }),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );

    if (selected == null || !mounted) return;
    final next = selected.isEmpty
        ? current.copyWith(clearBall: true)
        : current.copyWith(ball: selected);
    await _updateMetadata(provider, next);
  }

  Future<void> _showGamePicker(
    BuildContext context,
    DexProvider provider,
    PokemonEntryMetadata current,
  ) async {
    String query = '';
    const games = RegionGameHelper.collectorOriginGames;

    final selected = await showModalBottomSheet<String?>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (sheetContext) {
        return StatefulBuilder(
          builder: (ctx, setSheetState) {
            final trimmed = query.trim();
            final qLower = trimmed.toLowerCase();
            final filtered = trimmed.isEmpty
                ? games
                : games.where((key) {
                    final label = RegionGameHelper.getTranslatedGameName(key)
                        .toLowerCase();
                    return label.contains(qLower) || key.toLowerCase().contains(qLower);
                  }).toList();
            final hasExactMatch = trimmed.isNotEmpty &&
                games.any(
                  (key) =>
                      RegionGameHelper.getTranslatedGameName(key).toLowerCase() ==
                          qLower ||
                      key.toLowerCase() == qLower,
                );

            return Padding(
              padding: EdgeInsets.only(
                bottom: MediaQuery.of(ctx).viewInsets.bottom,
              ),
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  maxHeight: MediaQuery.of(ctx).size.height * 0.72,
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
                      child: Row(
                        children: [
                          Expanded(
                            child: Text(
                              t.collector_metadata_origin_game_select,
                              style: Theme.of(ctx).textTheme.titleMedium
                                  ?.copyWith(fontWeight: FontWeight.bold),
                            ),
                          ),
                          IconButton(
                            onPressed: () =>
                                Navigator.of(ctx).pop(current.originGame),
                            icon: const Icon(Icons.close),
                          ),
                        ],
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 4,
                      ),
                      child: TextField(
                        key: const Key('collector_metadata_game_search'),
                        decoration: InputDecoration(
                          prefixIcon: const Icon(Icons.search),
                          hintText: t.collector_metadata_origin_game_search,
                          isDense: true,
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(10),
                          ),
                        ),
                        onChanged: (v) => setSheetState(() => query = v),
                      ),
                    ),
                    Flexible(
                      child: ListView(
                        shrinkWrap: true,
                        padding: const EdgeInsets.all(12),
                        children: [
                          if (trimmed.isNotEmpty && !hasExactMatch) ...[
                            ListTile(
                              key: const Key(
                                'collector_metadata_game_custom_option',
                              ),
                              leading: const Icon(Icons.add_circle_outline),
                              title: Text(
                                t.collector_metadata_origin_game_custom
                                    .replaceAll('{value}', trimmed),
                              ),
                              onTap: () => Navigator.of(ctx).pop(trimmed),
                            ),
                            const Divider(height: 8),
                          ],
                          ListTile(
                            leading: const Icon(Icons.block, size: 20),
                            title: Text(t.collector_metadata_origin_game_none),
                            trailing: current.originGame == null
                                ? const Icon(Icons.check, color: Colors.green)
                                : null,
                            onTap: () => Navigator.of(ctx).pop(''),
                          ),
                          const Divider(height: 8),
                          ...filtered.map((gameKey) {
                            final label =
                                RegionGameHelper.getTranslatedGameName(gameKey);
                            final isSelected = current.originGame == gameKey;
                            return ListTile(
                              leading: const Icon(
                                Icons.sports_esports_outlined,
                                size: 20,
                              ),
                              title: Text(label),
                              trailing: isSelected
                                  ? const Icon(Icons.check, color: Colors.green)
                                  : null,
                              onTap: () => Navigator.of(ctx).pop(gameKey),
                            );
                          }),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );

    if (selected == null || !mounted) return;
    final next = selected.isEmpty
        ? current.copyWith(clearOriginGame: true)
        : current.copyWith(originGame: selected);
    await _updateMetadata(provider, next);
  }

  Future<void> _pickDate(
    BuildContext context,
    DexProvider provider,
    PokemonEntryMetadata current,
  ) async {
    final initial = current.caughtDate != null
        ? DateTime.tryParse(current.caughtDate!) ?? DateTime.now()
        : DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: DateTime(1996, 1, 1),
      lastDate: DateTime(2100, 12, 31),
    );
    if (picked == null || !mounted) return;
    await _updateMetadata(
      provider,
      current.copyWith(caughtDate: _formatIsoDate(picked)),
    );
  }

  Widget _buildPreviewChip(
    BuildContext context, {
    required Widget icon,
    required String label,
  }) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHighest.withValues(alpha: 0.6),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: Theme.of(context).dividerColor.withValues(alpha: 0.25),
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          icon,
          const SizedBox(width: 4),
          Flexible(
            child: Text(
              label,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.labelSmall,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildPickerField(
    BuildContext context, {
    required Key fieldKey,
    required String label,
    required String? valueText,
    required Widget leadingIcon,
    required VoidCallback onTap,
  }) {
    final scheme = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: Theme.of(context).textTheme.labelSmall?.copyWith(
            color: scheme.onSurfaceVariant,
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: 6),
        InkWell(
          key: fieldKey,
          borderRadius: BorderRadius.circular(10),
          onTap: onTap,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
            decoration: BoxDecoration(
              color: scheme.surfaceContainerHighest.withValues(alpha: 0.35),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(
                color: Theme.of(context).dividerColor.withValues(alpha: 0.35),
              ),
            ),
            child: Row(
              children: [
                leadingIcon,
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    valueText ?? t.collector_metadata_origin_game_select,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 13,
                      color: valueText != null
                          ? scheme.onSurface
                          : scheme.onSurfaceVariant,
                    ),
                  ),
                ),
                const Icon(Icons.arrow_drop_down, size: 18),
              ],
            ),
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<DexProvider>();
    final meta = _readCurrentMetadata(provider);

    if (!_notesFocusNode.hasFocus && !_hasPendingNote) {
      final dbNote = meta.notes ?? '';
      if (_notesController.text != dbNote) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted && !_notesFocusNode.hasFocus && !_hasPendingNote) {
            _syncControllerText(meta.notes ?? '');
          }
        });
      }
    }

    final ballKey = meta.ball;
    final ballUrl = ballKey != null ? provider.ballUrls[ballKey] : null;
    final ballLabel = ballKey != null ? _translateBall(ballKey) : null;
    final gameLabel = meta.originGame != null
        ? RegionGameHelper.getTranslatedGameName(meta.originGame!)
        : null;

    final ballIcon = (ballUrl != null && ballUrl.trim().isNotEmpty)
        ? UniversalPokeImage(
            imageUrl: ballUrl,
            width: 18,
            height: 18,
            errorIconSize: 16,
          )
        : const Icon(Icons.catching_pokemon, size: 16);

    return Card(
      margin: const EdgeInsets.only(top: 12, bottom: 8),
      elevation: 2,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      child: ExpansionTile(
        leading: Icon(
          Icons.inventory_2_outlined,
          color: meta.isNotEmpty
              ? Theme.of(context).colorScheme.primary
              : Colors.grey,
        ),
        title: Text(
          t.collector_metadata_title,
          style: const TextStyle(fontWeight: FontWeight.bold),
        ),
        subtitle: Padding(
          padding: const EdgeInsets.only(top: 4),
          child: meta.isEmpty
              ? Text(
                  t.collector_metadata_empty_hint,
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
                )
              : Wrap(
                  spacing: 6,
                  runSpacing: 4,
                  children: [
                    if (ballLabel != null)
                      _buildPreviewChip(
                        context,
                        icon: ballIcon,
                        label: ballLabel,
                      ),
                    if (gameLabel != null)
                      _buildPreviewChip(
                        context,
                        icon: const Icon(Icons.sports_esports_outlined, size: 14),
                        label: gameLabel,
                      ),
                    if (meta.caughtDate != null)
                      _buildPreviewChip(
                        context,
                        icon: const Icon(Icons.calendar_today_outlined, size: 13),
                        label: meta.caughtDate!,
                      ),
                    if (meta.notes != null)
                      _buildPreviewChip(
                        context,
                        icon: const Icon(Icons.sticky_note_2_outlined, size: 14),
                        label: t.collector_metadata_note_badge,
                      ),
                  ],
                ),
        ),
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
            child: LayoutBuilder(
              builder: (context, constraints) {
                final isCompact = constraints.maxWidth < 360;
                final ballPicker = _buildPickerField(
                  context,
                  fieldKey: const Key('collector_metadata_ball_picker'),
                  label: t.collector_metadata_ball,
                  valueText: ballLabel ?? t.collector_metadata_ball_none,
                  leadingIcon: ballIcon,
                  onTap: () => _showBallPicker(context, provider, meta),
                );
                final gamePicker = _buildPickerField(
                  context,
                  fieldKey: const Key('collector_metadata_game_picker'),
                  label: t.collector_metadata_origin_game,
                  valueText: gameLabel ?? t.collector_metadata_origin_game_none,
                  leadingIcon: const Icon(
                    Icons.sports_esports_outlined,
                    size: 16,
                  ),
                  onTap: () => _showGamePicker(context, provider, meta),
                );

                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (isCompact) ...[
                      ballPicker,
                      const SizedBox(height: 12),
                      gamePicker,
                    ] else
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(child: ballPicker),
                          const SizedBox(width: 10),
                          Expanded(child: gamePicker),
                        ],
                      ),
                    const SizedBox(height: 12),
                    Text(
                      t.collector_metadata_caught_date,
                      style: Theme.of(context).textTheme.labelSmall?.copyWith(
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        OutlinedButton.icon(
                          key: const Key('collector_metadata_date_picker'),
                          onPressed: () => _pickDate(context, provider, meta),
                          icon: const Icon(
                            Icons.calendar_today_outlined,
                            size: 16,
                          ),
                          label: Text(
                            meta.caughtDate ??
                                t.collector_metadata_caught_date_select,
                          ),
                        ),
                        TextButton(
                          key: const Key('collector_metadata_date_today'),
                          onPressed: () => _updateMetadata(
                            provider,
                            meta.copyWith(
                              caughtDate: _formatIsoDate(DateTime.now()),
                            ),
                          ),
                          child: Text(t.collector_metadata_today),
                        ),
                        if (meta.caughtDate != null)
                          IconButton(
                            key: const Key('collector_metadata_date_clear'),
                            icon: const Icon(Icons.close, size: 18),
                            tooltip: t.collector_metadata_reset,
                            onPressed: () => _updateMetadata(
                              provider,
                              meta.copyWith(clearCaughtDate: true),
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Text(
                      t.collector_metadata_notes,
                      style: Theme.of(context).textTheme.labelSmall?.copyWith(
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 6),
                    TextField(
                      key: const Key('collector_metadata_notes_field'),
                      controller: _notesController,
                      focusNode: _notesFocusNode,
                      minLines: 2,
                      maxLines: 4,
                      decoration: InputDecoration(
                        hintText: t.collector_metadata_notes_hint,
                        isDense: true,
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(10),
                        ),
                      ),
                      onChanged: _onNoteChanged,
                    ),
                    if (meta.isNotEmpty) ...[
                      const SizedBox(height: 10),
                      Align(
                        alignment: Alignment.centerRight,
                        child: TextButton.icon(
                          key: const Key('collector_metadata_reset_button'),
                          onPressed: () {
                            _syncControllerText('');
                            _updateMetadata(
                              provider,
                              const PokemonEntryMetadata.empty(),
                            );
                          },
                          icon: const Icon(Icons.delete_outline, size: 18),
                          label: Text(t.collector_metadata_reset),
                        ),
                      ),
                    ],
                  ],
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}
