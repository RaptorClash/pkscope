import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pkscope_core/models.dart' show EventDistribution, EventInstance;
import 'package:qr_flutter/qr_flutter.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../i18n/strings.g.dart';
import '../../models/pokemon.dart';
import 'event_label_helper.dart';

/// Visual Pokémon report card bottom sheet for an [EventDistribution].
///
/// Strictly enforces that `projectpokemon/EventsGallery` GitHub/download links
/// are displayed ONLY when `event.isExpired()` is true AND [showEventsGalleryLinks]
/// is enabled in Settings.
class EventDetailSheet extends StatefulWidget {
  static const List<String> trackingLanguages = [
    'GER',
    'ENG',
    'JPN',
    'KOR',
    'FRE',
    'ITA',
    'SPA',
    'CHS',
    'CHT',
  ];

  final EventDistribution event;
  final Pokemon? pokemon;
  final bool isCaught;
  final List<String> caughtLanguages;
  final List<EventInstance> instances;
  final bool showEventsGalleryLinks;
  final String languageCode;
  final VoidCallback onToggleCaught;
  final ValueChanged<String> onToggleLanguage;
  final VoidCallback onOpenInstances;

  const EventDetailSheet({
    super.key,
    required this.event,
    required this.pokemon,
    required this.isCaught,
    required this.caughtLanguages,
    required this.instances,
    required this.showEventsGalleryLinks,
    required this.languageCode,
    required this.onToggleCaught,
    required this.onToggleLanguage,
    required this.onOpenInstances,
  });

  @override
  State<EventDetailSheet> createState() => _EventDetailSheetState();
}

class _EventDetailSheetState extends State<EventDetailSheet> {
  late Set<String> _caughtLanguages;

  @override
  void initState() {
    super.initState();
    _caughtLanguages = Set<String>.from(widget.caughtLanguages);
  }

  @override
  void didUpdateWidget(covariant EventDetailSheet oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.caughtLanguages != widget.caughtLanguages) {
      _caughtLanguages = Set<String>.from(widget.caughtLanguages);
    }
  }

  EventDistribution get event => widget.event;
  Pokemon? get pokemon => widget.pokemon;
  bool get isCaught => widget.isCaught;
  List<EventInstance> get instances => widget.instances;
  bool get showEventsGalleryLinks => widget.showEventsGalleryLinks;
  String get languageCode => widget.languageCode;
  VoidCallback get onToggleCaught => widget.onToggleCaught;
  VoidCallback get onOpenInstances => widget.onOpenInstances;

  void _handleToggleLanguage(String lang) {
    setState(() {
      if (_caughtLanguages.contains(lang)) {
        _caughtLanguages.remove(lang);
      } else {
        _caughtLanguages.add(lang);
      }
    });
    widget.onToggleLanguage(lang);
  }

  Color _lifecycleColor(String status) => switch (status) {
    'active' => Colors.green,
    'upcoming' => Colors.blue,
    'permanent' => Colors.deepPurple,
    _ => Colors.grey,
  };

  String _lifecycleLabel(String status) => EventLabelHelper.lifecycleLabel(status);

  String _shinyLabel(String shinyType) => EventLabelHelper.shinyLabel(shinyType);

  String _languageLockNote() {
    if (event.hasFixedLanguageLock) {
      return '${t.event_lang_lock_fixed}: ${event.fixedLanguageCode}';
    }
    if (event.languageLock == 'CONSOLE_REGION') {
      return t.event_lang_lock_console;
    }
    return t.event_lang_lock_any;
  }

  Future<void> _openUrl(String? rawUrl) async {
    if (rawUrl == null || rawUrl.isEmpty) return;
    final uri = Uri.tryParse(rawUrl);
    if (uri == null || uri.scheme != 'https') return;
    await launchUrl(uri, mode: LaunchMode.externalApplication);
  }

  @override
  Widget build(BuildContext context) {
    final status = event.effectiveLifecycleStatus();
    final isExpired = event.isExpired();
    final githubUrl = event.eventsGalleryGithubUrl;
    final rawUrl = event.eventsGalleryRawUrl;
    final canShowGalleryLinks =
        isExpired && showEventsGalleryLinks && (githubUrl != null || rawUrl != null);

    final moves = event.parseMoves();
    final relearnMoves = event.parseRelearnMoves();
    final ribbons = event.parseRibbons();
    final ivs = event.parseIvs();
    final redeemText = event.localizedRedeemInstructions(languageCode);

    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        event.localizedTitle(languageCode),
                        style: Theme.of(context).textTheme.titleLarge?.copyWith(
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        '#${event.pokemonId} ${pokemon?.getName(languageCode) ?? ''} · Gen ${event.generation} · ${event.regionCode}',
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                IconButton.filled(
                  onPressed: onToggleCaught,
                  icon: Icon(isCaught ? Icons.check : Icons.add),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                Chip(
                  label: Text(_lifecycleLabel(status)),
                  backgroundColor: _lifecycleColor(status).withValues(alpha: 0.18),
                  side: BorderSide(color: _lifecycleColor(status)),
                  visualDensity: VisualDensity.compact,
                ),
                Chip(
                  label: Text(_shinyLabel(event.shinyType)),
                  backgroundColor: event.shinyType == 'guaranteed_shiny'
                      ? Colors.amber.withValues(alpha: 0.22)
                      : null,
                  visualDensity: VisualDensity.compact,
                ),
                if (event.pokeball.isNotEmpty)
                  Chip(
                    avatar: const Icon(Icons.catching_pokemon, size: 16),
                    label: Text(event.pokeball),
                    visualDensity: VisualDensity.compact,
                  ),
                if (event.level > 0)
                  Chip(
                    label: Text('${t.event_detail_level} ${event.level}'),
                    visualDensity: VisualDensity.compact,
                  ),
              ],
            ),
            const SizedBox(height: 12),
            Card(
              margin: EdgeInsets.zero,
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Wrap(
                  spacing: 16,
                  runSpacing: 8,
                  children: [
                    if (event.otName.isNotEmpty)
                      _metaItem(t.event_detail_ot, event.otName),
                    if (event.trainerId.isNotEmpty)
                      _metaItem(t.event_detail_tid, event.trainerId),
                    if (event.nature.isNotEmpty)
                      _metaItem(t.event_detail_nature, event.nature),
                    if (event.ability.isNotEmpty)
                      _metaItem(t.event_detail_ability, event.ability),
                    if (event.heldItem.isNotEmpty)
                      _metaItem(t.event_detail_item, event.heldItem),
                    if (event.teraType.isNotEmpty)
                      _metaItem(t.event_detail_tera, event.teraType),
                    if (event.startDate.isNotEmpty || event.endDate.isNotEmpty)
                      _metaItem(
                        t.event_dex_filter_lifecycle,
                        '${event.startDate} → ${event.endDate.isEmpty ? '∞' : event.endDate}',
                      ),
                  ],
                ),
              ),
            ),
            if (ivs.isNotEmpty) ...[
              const SizedBox(height: 10),
              Text(t.event_detail_ivs, style: Theme.of(context).textTheme.labelLarge),
              const SizedBox(height: 4),
              Text(
                ivs.containsKey('min_31')
                    ? '≥ ${ivs['min_31']}×31 IVs'
                    : ivs.entries.map((e) => '${e.key.toUpperCase()}: ${e.value}').join(' · '),
              ),
            ],
            if (moves.isNotEmpty) ...[
              const SizedBox(height: 10),
              Text(t.event_detail_moves, style: Theme.of(context).textTheme.labelLarge),
              const SizedBox(height: 4),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: moves
                    .map((m) => Chip(label: Text(m), visualDensity: VisualDensity.compact))
                    .toList(),
              ),
            ],
            if (relearnMoves.isNotEmpty) ...[
              const SizedBox(height: 8),
              Text(t.event_detail_relearn_moves, style: Theme.of(context).textTheme.labelLarge),
              const SizedBox(height: 4),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: relearnMoves
                    .map((m) => Chip(label: Text(m), visualDensity: VisualDensity.compact))
                    .toList(),
              ),
            ],
            if (ribbons.isNotEmpty) ...[
              const SizedBox(height: 10),
              Text(t.event_detail_ribbons, style: Theme.of(context).textTheme.labelLarge),
              const SizedBox(height: 4),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: ribbons
                    .map(
                      (r) => Chip(
                        avatar: const Icon(Icons.military_tech, size: 16),
                        label: Text(r),
                        visualDensity: VisualDensity.compact,
                      ),
                    )
                    .toList(),
              ),
            ],
            const SizedBox(height: 12),
            Text(
              _languageLockNote(),
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 6),
            Wrap(
              spacing: 6,
              runSpacing: 4,
              children: EventDetailSheet.trackingLanguages
                  .map(
                    (lang) => FilterChip(
                      label: Text(lang),
                      selected: _caughtLanguages.contains(lang),
                      onSelected: (_) => _handleToggleLanguage(lang),
                      visualDensity: VisualDensity.compact,
                    ),
                  )
                  .toList(),
            ),
            if (redeemText.isNotEmpty) ...[
              const SizedBox(height: 12),
              Text(t.event_detail_redeem, style: Theme.of(context).textTheme.labelLarge),
              const SizedBox(height: 4),
              Text(redeemText),
            ],
            if (event.serialCode.isNotEmpty) ...[
              const SizedBox(height: 10),
              ListTile(
                dense: true,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                  side: BorderSide(color: Theme.of(context).dividerColor),
                ),
                leading: const Icon(Icons.confirmation_number_outlined),
                title: Text(t.event_detail_serial_code),
                subtitle: SelectableText(
                  event.serialCode,
                  style: const TextStyle(fontWeight: FontWeight.bold),
                ),
                trailing: IconButton(
                  icon: const Icon(Icons.copy),
                  onPressed: () async {
                    await Clipboard.setData(ClipboardData(text: event.serialCode));
                    if (context.mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(content: Text(t.event_detail_code_copied)),
                      );
                    }
                  },
                ),
              ),
            ],
            if (event.isQrCodeEvent) ...[
              const SizedBox(height: 12),
              Text(t.event_detail_qr_title, style: Theme.of(context).textTheme.labelLarge),
              const SizedBox(height: 8),
              Center(
                child: Container(
                  padding: const EdgeInsets.all(8),
                  color: Colors.white,
                  child: QrImageView(
                    data: event.qrCodePayload,
                    version: QrVersions.auto,
                    size: 160,
                  ),
                ),
              ),
            ],
            if (canShowGalleryLinks) ...[
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  if (githubUrl != null)
                    OutlinedButton.icon(
                      key: const Key('events_gallery_github_btn'),
                      onPressed: () => _openUrl(githubUrl),
                      icon: const Icon(Icons.open_in_new),
                      label: Text(t.event_detail_gallery_github),
                    ),
                  if (rawUrl != null)
                    ElevatedButton.icon(
                      key: const Key('events_gallery_download_btn'),
                      onPressed: () => _openUrl(rawUrl),
                      icon: const Icon(Icons.download),
                      label: Text(t.event_detail_gallery_download),
                    ),
                ],
              ),
            ] else if (!isExpired) ...[
              const SizedBox(height: 8),
              Text(
                t.event_detail_gallery_expired_only,
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ],
            const SizedBox(height: 14),
            OutlinedButton.icon(
              key: const Key('event_open_instances_btn'),
              onPressed: onOpenInstances,
              icon: const Icon(Icons.collections_bookmark_outlined),
              label: Text('${t.event_detail_instances} (${instances.length})'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _metaItem(String label, String value) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(label, style: const TextStyle(fontSize: 11, color: Colors.grey)),
        Text(value, style: const TextStyle(fontWeight: FontWeight.w600)),
      ],
    );
  }
}
