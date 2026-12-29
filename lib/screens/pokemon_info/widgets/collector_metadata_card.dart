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
  static const int _totalMetadataFields = 4;
  static final DateTime _minCatchDate = DateTime(1996, 1, 1);
  static final DateTime _maxCatchDate = DateTime(2100, 12, 31);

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
      _flushPendingNoteFor(
        oldWidget.dexId,
        oldWidget.entry.uniqueId,
        defer: true,
      );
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
    _flushPendingNoteFor(_lastDexId, _lastEntryId, defer: true);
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

  PokemonEntryMetadata _mergePendingNote(PokemonEntryMetadata base) {
    if (!_hasPendingNote) return base;
    final normalized = (_pendingNote ?? '').trim();
    return normalized.isEmpty
        ? base.copyWith(clearNotes: true)
        : base.copyWith(notes: normalized);
  }

  static int _countFilledFields(PokemonEntryMetadata meta) {
    var count = 0;
    if (meta.ball != null) count++;
    if (meta.originGame != null) count++;
    if (meta.caughtDate != null) count++;
    if (meta.notes != null) count++;
    return count;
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

  void _flushPendingNoteFor(
    String dexId,
    String uniqueId, {
    bool defer = false,
  }) {
    final provider = _providerRef;
    if (!_hasPendingNote || provider == null) return;
    _noteDebounce?.cancel();
    final current = _readCurrentMetadata(
      provider,
      dexId: dexId,
      uniqueId: uniqueId,
    );
    final next = _mergePendingNote(current);
    _hasPendingNote = false;
    _pendingNote = null;

    if (next == current) return;
    if (defer) {
      Future.microtask(() => provider.updatePokemonMetadata(dexId, uniqueId, next));
    } else {
      provider.updatePokemonMetadata(dexId, uniqueId, next);
    }
  }

  Future<void> _updateMetadata(
    DexProvider provider,
    PokemonEntryMetadata next, {
    bool preservePendingNote = true,
  }) async {
    _noteDebounce?.cancel();
    final merged = preservePendingNote ? _mergePendingNote(next) : next;
    _hasPendingNote = false;
    _pendingNote = null;
    await provider.updatePokemonMetadata(
      widget.dexId,
      widget.entry.uniqueId,
      merged,
    );
  }

  static String _formatIsoDate(DateTime date) {
    final y = date.year.toString().padLeft(4, '0');
    final m = date.month.toString().padLeft(2, '0');
    final d = date.day.toString().padLeft(2, '0');
    return '$y-$m-$d';
  }

  static DateTime _clampDate(DateTime value) {
    if (value.isBefore(_minCatchDate)) return _minCatchDate;
    if (value.isAfter(_maxCatchDate)) return _maxCatchDate;
    return value;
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

  Widget _buildSheetHeader(BuildContext ctx, String title) {
    final scheme = Theme.of(ctx).colorScheme;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        const SizedBox(height: 10),
        Container(
          width: 36,
          height: 4,
          decoration: BoxDecoration(
            color: scheme.outlineVariant,
            borderRadius: BorderRadius.circular(2),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 12, 8, 6),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  title,
                  style: Theme.of(ctx).textTheme.titleMedium
                      ?.copyWith(fontWeight: FontWeight.bold),
                ),
              ),
              IconButton(
                onPressed: () => Navigator.of(ctx).pop(),
                icon: const Icon(Icons.close),
              ),
            ],
          ),
        ),
      ],
    );
  }

  InputDecoration _buildSearchDecoration(BuildContext ctx, String hintText) {
    final scheme = Theme.of(ctx).colorScheme;
    return InputDecoration(
      prefixIcon: const Icon(Icons.search, size: 20),
      hintText: hintText,
      isDense: true,
      filled: true,
      fillColor: scheme.surfaceContainerHighest.withValues(alpha: 0.45),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide.none,
      ),
      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
    );
  }

  Widget _buildSheetTile(
    BuildContext ctx, {
    Key? tileKey,
    required Widget leading,
    required String title,
    required bool isSelected,
    required VoidCallback onTap,
  }) {
    final scheme = Theme.of(ctx).colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: ListTile(
        key: tileKey,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        tileColor: isSelected
            ? scheme.primaryContainer.withValues(alpha: 0.35)
            : null,
        leading: leading,
        title: Text(
          title,
          style: TextStyle(
            fontWeight: isSelected ? FontWeight.w600 : FontWeight.normal,
          ),
        ),
        trailing: isSelected
            ? Icon(Icons.check_rounded, color: scheme.primary)
            : null,
        onTap: onTap,
      ),
    );
  }

  Future<void> _showBallPicker(
    BuildContext context,
    DexProvider provider,
  ) async {
    _flushPendingNoteFor(widget.dexId, widget.entry.uniqueId);
    final initialMeta = _readCurrentMetadata(provider);
    final ballEntries = provider.ballUrls.entries.toList()
      ..sort((a, b) => _translateBall(a.key).compareTo(_translateBall(b.key)));
    String query = '';

    final selected = await showModalBottomSheet<String?>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (sheetContext) {
        return StatefulBuilder(
          builder: (ctx, setSheetState) {
            final trimmedQuery = query.trim().toLowerCase();
            final filtered = trimmedQuery.isEmpty
                ? ballEntries
                : ballEntries.where((e) {
                    final label = _translateBall(e.key).toLowerCase();
                    return label.contains(trimmedQuery) ||
                        e.key.toLowerCase().contains(trimmedQuery);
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
                    _buildSheetHeader(ctx, t.collector_metadata_ball_select),
                    Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 4,
                      ),
                      child: TextField(
                        decoration: _buildSearchDecoration(
                          ctx,
                          t.collector_metadata_ball_search,
                        ),
                        onChanged: (v) => setSheetState(() => query = v),
                      ),
                    ),
                    Flexible(
                      child: ListView(
                        shrinkWrap: true,
                        padding: const EdgeInsets.fromLTRB(12, 8, 12, 16),
                        children: [
                          _buildSheetTile(
                            ctx,
                            leading: const Icon(Icons.block, size: 22),
                            title: t.collector_metadata_ball_none,
                            isSelected: initialMeta.ball == null,
                            onTap: () => Navigator.of(ctx).pop(''),
                          ),
                          const Divider(height: 12),
                          ...filtered.map((ball) {
                            final hasUrl = ball.value.trim().isNotEmpty;
                            return _buildSheetTile(
                              ctx,
                              leading: hasUrl
                                  ? UniversalPokeImage(
                                      imageUrl: ball.value,
                                      width: 24,
                                      height: 24,
                                      errorIconSize: 20,
                                    )
                                  : const Icon(Icons.catching_pokemon, size: 22),
                              title: _translateBall(ball.key),
                              isSelected: initialMeta.ball == ball.key,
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
    final latest = _readCurrentMetadata(provider);
    final next = selected.isEmpty
        ? latest.copyWith(clearBall: true)
        : latest.copyWith(ball: selected);
    await _updateMetadata(provider, next);
  }

  Future<void> _showGamePicker(
    BuildContext context,
    DexProvider provider,
  ) async {
    _flushPendingNoteFor(widget.dexId, widget.entry.uniqueId);
    final initialMeta = _readCurrentMetadata(provider);
    String query = '';
    const games = RegionGameHelper.collectorOriginGames;

    final selected = await showModalBottomSheet<String?>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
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
            final existingCustomGame = initialMeta.originGame != null &&
                    !games.contains(initialMeta.originGame)
                ? initialMeta.originGame
                : null;
            final showExistingCustom = existingCustomGame != null &&
                (trimmed.isEmpty ||
                    existingCustomGame.toLowerCase().contains(qLower));
            final hasExactMatch = trimmed.isNotEmpty &&
                (games.any(
                      (key) =>
                          RegionGameHelper.getTranslatedGameName(key)
                                  .toLowerCase() ==
                              qLower ||
                          key.toLowerCase() == qLower,
                    ) ||
                    (existingCustomGame != null &&
                        existingCustomGame.toLowerCase() == qLower));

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
                    _buildSheetHeader(
                      ctx,
                      t.collector_metadata_origin_game_select,
                    ),
                    Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 4,
                      ),
                      child: TextField(
                        key: const Key('collector_metadata_game_search'),
                        decoration: _buildSearchDecoration(
                          ctx,
                          t.collector_metadata_origin_game_search,
                        ),
                        onChanged: (v) => setSheetState(() => query = v),
                      ),
                    ),
                    Flexible(
                      child: ListView(
                        shrinkWrap: true,
                        padding: const EdgeInsets.fromLTRB(12, 8, 12, 16),
                        children: [
                          if (trimmed.isNotEmpty && !hasExactMatch) ...[
                            _buildSheetTile(
                              ctx,
                              tileKey: const Key(
                                'collector_metadata_game_custom_option',
                              ),
                              leading: const Icon(Icons.add_circle_outline),
                              title: t.collector_metadata_origin_game_custom
                                  .replaceAll('{value}', trimmed),
                              isSelected: false,
                              onTap: () => Navigator.of(ctx).pop(trimmed),
                            ),
                            const Divider(height: 12),
                          ],
                          _buildSheetTile(
                            ctx,
                            leading: const Icon(Icons.block, size: 20),
                            title: t.collector_metadata_origin_game_none,
                            isSelected: initialMeta.originGame == null,
                            onTap: () => Navigator.of(ctx).pop(''),
                          ),
                          const Divider(height: 12),
                          if (showExistingCustom) ...[
                            _buildSheetTile(
                              ctx,
                              tileKey: const Key(
                                'collector_metadata_game_current_custom',
                              ),
                              leading: const Icon(
                                Icons.edit_note_outlined,
                                size: 20,
                              ),
                              title: existingCustomGame,
                              isSelected: true,
                              onTap: () =>
                                  Navigator.of(ctx).pop(existingCustomGame),
                            ),
                            const Divider(height: 12),
                          ],
                          ...filtered.map((gameKey) {
                            final label =
                                RegionGameHelper.getTranslatedGameName(gameKey);
                            return _buildSheetTile(
                              ctx,
                              leading: const Icon(
                                Icons.sports_esports_outlined,
                                size: 20,
                              ),
                              title: label,
                              isSelected: initialMeta.originGame == gameKey,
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
    final latest = _readCurrentMetadata(provider);
    final next = selected.isEmpty
        ? latest.copyWith(clearOriginGame: true)
        : latest.copyWith(originGame: selected);
    await _updateMetadata(provider, next);
  }

  Future<void> _pickDate(
    BuildContext context,
    DexProvider provider,
  ) async {
    _flushPendingNoteFor(widget.dexId, widget.entry.uniqueId);
    final initialMeta = _readCurrentMetadata(provider);
    final parsed = initialMeta.caughtDate != null
        ? DateTime.tryParse(initialMeta.caughtDate!) ?? DateTime.now()
        : DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: _clampDate(parsed),
      firstDate: _minCatchDate,
      lastDate: _maxCatchDate,
    );
    if (picked == null || !mounted) return;
    final latest = _readCurrentMetadata(provider);
    await _updateMetadata(
      provider,
      latest.copyWith(caughtDate: _formatIsoDate(picked)),
    );
  }

  Widget _buildSectionLabel(BuildContext context, String label) {
    return Text(
      label,
      style: Theme.of(context).textTheme.labelSmall?.copyWith(
        color: Theme.of(context).colorScheme.onSurfaceVariant,
        fontWeight: FontWeight.w600,
        letterSpacing: 0.2,
      ),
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
        color: scheme.secondaryContainer.withValues(alpha: 0.55),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: scheme.outlineVariant.withValues(alpha: 0.45),
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          IconTheme(
            data: IconThemeData(
              size: 13,
              color: scheme.onSecondaryContainer,
            ),
            child: icon,
          ),
          const SizedBox(width: 4),
          Flexible(
            child: Text(
              label,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.labelSmall?.copyWith(
                color: scheme.onSecondaryContainer,
                fontWeight: FontWeight.w500,
              ),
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
    required String placeholder,
    required Widget leadingIcon,
    required VoidCallback onTap,
  }) {
    final scheme = Theme.of(context).colorScheme;
    final hasValue = valueText != null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _buildSectionLabel(context, label),
        const SizedBox(height: 6),
        Material(
          color: hasValue
              ? scheme.primaryContainer.withValues(alpha: 0.18)
              : scheme.surfaceContainerHighest.withValues(alpha: 0.35),
          borderRadius: BorderRadius.circular(12),
          child: InkWell(
            key: fieldKey,
            borderRadius: BorderRadius.circular(12),
            onTap: onTap,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: hasValue
                      ? scheme.primary.withValues(alpha: 0.35)
                      : scheme.outlineVariant.withValues(alpha: 0.45),
                ),
              ),
              child: Row(
                children: [
                  leadingIcon,
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      valueText ?? placeholder,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: hasValue
                            ? FontWeight.w600
                            : FontWeight.normal,
                        color: hasValue
                            ? scheme.onSurface
                            : scheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                  Icon(
                    Icons.keyboard_arrow_down_rounded,
                    size: 18,
                    color: scheme.onSurfaceVariant,
                  ),
                ],
              ),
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
    final scheme = Theme.of(context).colorScheme;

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

    final filledCount = _countFilledFields(meta);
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
        : Icon(
            Icons.catching_pokemon,
            size: 16,
            color: ballLabel != null ? scheme.primary : scheme.onSurfaceVariant,
          );

    return Card(
      margin: const EdgeInsets.only(top: 12, bottom: 8),
      elevation: 2,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(
          color: scheme.outlineVariant.withValues(alpha: 0.4),
        ),
      ),
      child: Theme(
        data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
        child: ExpansionTile(
          tilePadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
          childrenPadding: EdgeInsets.zero,
          leading: Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              color: meta.isNotEmpty
                  ? scheme.primaryContainer
                  : scheme.surfaceContainerHighest,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(
              Icons.inventory_2_outlined,
              size: 20,
              color: meta.isNotEmpty
                  ? scheme.primary
                  : scheme.onSurfaceVariant,
            ),
          ),
          title: Row(
            children: [
              Expanded(
                child: Text(
                  t.collector_metadata_title,
                  style: const TextStyle(fontWeight: FontWeight.bold),
                ),
              ),
              if (meta.isNotEmpty)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    color: scheme.primaryContainer.withValues(alpha: 0.7),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(
                    '$filledCount / $_totalMetadataFields',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.bold,
                      color: scheme.onPrimaryContainer,
                    ),
                  ),
                ),
            ],
          ),
          subtitle: Padding(
            padding: const EdgeInsets.only(top: 4),
            child: meta.isEmpty
                ? Text(
                    t.collector_metadata_empty_hint,
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: scheme.onSurfaceVariant,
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
                          icon: const Icon(
                            Icons.sports_esports_outlined,
                            size: 13,
                          ),
                          label: gameLabel,
                        ),
                      if (meta.caughtDate != null)
                        _buildPreviewChip(
                          context,
                          icon: const Icon(
                            Icons.calendar_today_outlined,
                            size: 12,
                          ),
                          label: meta.caughtDate!,
                        ),
                      if (meta.notes != null)
                        _buildPreviewChip(
                          context,
                          icon: const Icon(
                            Icons.sticky_note_2_outlined,
                            size: 13,
                          ),
                          label: t.collector_metadata_note_badge,
                        ),
                    ],
                  ),
          ),
          children: [
            Divider(
              height: 1,
              color: scheme.outlineVariant.withValues(alpha: 0.35),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final isCompact = constraints.maxWidth < 360;
                  final ballPicker = _buildPickerField(
                    context,
                    fieldKey: const Key('collector_metadata_ball_picker'),
                    label: t.collector_metadata_ball,
                    valueText: ballLabel,
                    placeholder: t.collector_metadata_ball_none,
                    leadingIcon: ballIcon,
                    onTap: () => _showBallPicker(context, provider),
                  );
                  final gamePicker = _buildPickerField(
                    context,
                    fieldKey: const Key('collector_metadata_game_picker'),
                    label: t.collector_metadata_origin_game,
                    valueText: gameLabel,
                    placeholder: t.collector_metadata_origin_game_none,
                    leadingIcon: Icon(
                      Icons.sports_esports_outlined,
                      size: 16,
                      color: gameLabel != null
                          ? scheme.primary
                          : scheme.onSurfaceVariant,
                    ),
                    onTap: () => _showGamePicker(context, provider),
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
                      const SizedBox(height: 14),
                      _buildSectionLabel(
                        context,
                        t.collector_metadata_caught_date,
                      ),
                      const SizedBox(height: 6),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          OutlinedButton.icon(
                            key: const Key('collector_metadata_date_picker'),
                            style: OutlinedButton.styleFrom(
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(10),
                              ),
                              side: BorderSide(
                                color: meta.caughtDate != null
                                    ? scheme.primary.withValues(alpha: 0.45)
                                    : scheme.outlineVariant,
                              ),
                              backgroundColor: meta.caughtDate != null
                                  ? scheme.primaryContainer
                                        .withValues(alpha: 0.16)
                                  : null,
                            ),
                            onPressed: () => _pickDate(context, provider),
                            icon: const Icon(
                              Icons.calendar_today_outlined,
                              size: 16,
                            ),
                            label: Text(
                              meta.caughtDate ??
                                  t.collector_metadata_caught_date_select,
                            ),
                          ),
                          FilledButton.tonal(
                            key: const Key('collector_metadata_date_today'),
                            style: FilledButton.styleFrom(
                              visualDensity: VisualDensity.compact,
                              padding: const EdgeInsets.symmetric(
                                horizontal: 14,
                                vertical: 8,
                              ),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(10),
                              ),
                            ),
                            onPressed: () => _updateMetadata(
                              provider,
                              meta.copyWith(
                                caughtDate: _formatIsoDate(DateTime.now()),
                              ),
                            ),
                            child: Text(t.collector_metadata_today),
                          ),
                          if (meta.caughtDate != null)
                            IconButton.filledTonal(
                              key: const Key('collector_metadata_date_clear'),
                              style: IconButton.styleFrom(
                                visualDensity: VisualDensity.compact,
                                backgroundColor: scheme.surfaceContainerHighest,
                              ),
                              icon: const Icon(Icons.close, size: 16),
                              tooltip: t.collector_metadata_reset,
                              onPressed: () => _updateMetadata(
                                provider,
                                meta.copyWith(clearCaughtDate: true),
                              ),
                            ),
                        ],
                      ),
                      const SizedBox(height: 14),
                      _buildSectionLabel(context, t.collector_metadata_notes),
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
                          filled: true,
                          fillColor: scheme.surfaceContainerHighest
                              .withValues(alpha: 0.3),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(12),
                            borderSide: BorderSide(
                              color: scheme.outlineVariant
                                  .withValues(alpha: 0.5),
                            ),
                          ),
                          enabledBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(12),
                            borderSide: BorderSide(
                              color: scheme.outlineVariant
                                  .withValues(alpha: 0.5),
                            ),
                          ),
                          focusedBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(12),
                            borderSide: BorderSide(
                              color: scheme.primary,
                              width: 1.5,
                            ),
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
                            style: TextButton.styleFrom(
                              foregroundColor: scheme.error,
                              visualDensity: VisualDensity.compact,
                            ),
                            onPressed: () {
                              _syncControllerText('');
                              _updateMetadata(
                                provider,
                                const PokemonEntryMetadata.empty(),
                                preservePendingNote: false,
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
      ),
    );
  }
}
