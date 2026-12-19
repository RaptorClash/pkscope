import 'package:material_ui/material_ui.dart';
import '../../../i18n/strings.g.dart';
import '../../../models/pokemon.dart';
import '../../../services/scanner_core/models/scanner_event.dart';
import '../../../services/scanner_core/models/scanner_event_presentation.dart';
import '../../../services/scanner_core/models/scanner_form_sprite_helper.dart';

/// Opens the event correction modal for a detected scanner event.
Future<void> showMobileEventCorrectionDialog({
  required BuildContext context,
  required ScannerEvent event,
  required List<Pokemon> allPokemon,
  required void Function(ScannerEvent updatedEvent) onEventUpdated,
}) async {
  var query = event.matchedName;
  var isShiny = event.isShiny;
  var isAlpha = event.isAlpha;
  var selectedType = event.type;
  String? formDraft = event.formName;
  int? formImageIdDraft = event.formImageId;
  final lang = LocaleSettings.currentLocale == AppLocale.de ? 'de' : 'en';

  await showDialog(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (context, setDlg) {
        final currentPoke = event.pokemonId != null
            ? allPokemon.where((p) => p.id == event.pokemonId).firstOrNull
            : null;
        final formOpts = currentPoke != null
            ? ScannerFormSpriteHelper.availableFormsFor(
                currentPoke,
                languageCode: lang,
                isShiny: isShiny,
              )
            : const <ScannerFormOption>[];
        final candidates = allPokemon
            .where(
              (p) =>
                  p.nameDe.toLowerCase().contains(query.toLowerCase()) ||
                  p.nameEn.toLowerCase().contains(query.toLowerCase()) ||
                  p.id.toString() == query.trim(),
            )
            .take(8)
            .toList();

        return AlertDialog(
          title: const Text('Ereignis korrigieren', style: TextStyle(fontSize: 16)),
          content: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 340),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: ScannerEventPresentation.editableTypes.map((type) {
                      final meta = ScannerEventPresentation.of(type);
                      final isSelected = selectedType == type;
                      return ChoiceChip(
                        avatar: Icon(meta.icon, size: 14, color: meta.color),
                        label: Text(
                          ScannerEventPresentation.chipLabel(type),
                          style: const TextStyle(fontSize: 11),
                        ),
                        selected: isSelected,
                        onSelected: (_) => setDlg(() => selectedType = type),
                      );
                    }).toList(),
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    children: [
                      FilterChip(
                        label: const Text('✨ Shiny'),
                        selected: isShiny,
                        onSelected: (v) => setDlg(() => isShiny = v),
                      ),
                      FilterChip(
                        label: const Text('🔥 Alpha'),
                        selected: isAlpha,
                        onSelected: (v) => setDlg(() => isAlpha = v),
                      ),
                    ],
                  ),
                  if (formOpts.length > 1 && currentPoke != null) ...[
                    const SizedBox(height: 8),
                    Text(
                      t.scanner_form_label.toUpperCase(),
                      style: const TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.bold,
                        color: Colors.purpleAccent,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: formOpts.map((opt) {
                        final cur = formDraft ??
                            (opt.isGenderVariant
                                ? 'male'
                                : (currentPoke.forms.isNotEmpty
                                    ? currentPoke.forms.first.name
                                    : 'normal'));
                        return ChoiceChip(
                          key: Key('mobile_correction_form_${opt.formName}'),
                          label: Text(
                            opt.label,
                            style: const TextStyle(fontSize: 11),
                          ),
                          selected: cur == opt.formName,
                          onSelected: (_) => setDlg(() {
                            formDraft = opt.formName;
                            formImageIdDraft = opt.imageId;
                          }),
                        );
                      }).toList(),
                    ),
                  ],
                  const SizedBox(height: 8),
                  TextField(
                    decoration: const InputDecoration(
                      labelText: 'Pokémon suchen',
                      isDense: true,
                      border: OutlineInputBorder(),
                    ),
                    onChanged: (v) => setDlg(() => query = v),
                  ),
                  const SizedBox(height: 8),
                  ...candidates.map(
                    (p) => ListTile(
                      dense: true,
                      title: Text('${p.nameDe} (#${p.id})'),
                      onTap: () {
                        final sameSpecies = p.id == event.pokemonId;
                        final updated = event.copyWith(
                          pokemonId: p.id,
                          matchedName: p.nameDe,
                          type: selectedType,
                          isShiny: isShiny,
                          isAlpha: isAlpha,
                          formName: sameSpecies ? formDraft : null,
                          formImageId: sameSpecies ? formImageIdDraft : null,
                          formDetectionSource: sameSpecies && formDraft != null
                              ? FormDetectionSource.manual
                              : event.formDetectionSource,
                          clearForm: !sameSpecies,
                        );
                        onEventUpdated(updated);
                        Navigator.of(ctx).pop();
                      },
                    ),
                  ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: const Text('Schließen'),
            ),
            if (currentPoke != null)
              FilledButton(
                key: const Key('btn_mobile_correction_apply'),
                onPressed: () {
                  final updated = event.copyWith(
                    type: selectedType,
                    isShiny: isShiny,
                    isAlpha: isAlpha,
                    formName: formDraft,
                    formImageId: formImageIdDraft,
                    formDetectionSource: FormDetectionSource.manual,
                    clearForm: formDraft == null,
                  );
                  onEventUpdated(updated);
                  Navigator.of(ctx).pop();
                },
                child: const Text('Speichern'),
              ),
          ],
        );
      },
    ),
  );
}

/// Shows an informational dialog explaining ignored starter/team Pokémon filtering.
void showMobileStarterFilterDialog(BuildContext context) {
  showDialog(
    context: context,
    builder: (ctx) => AlertDialog(
      title: const Text('Team- & Starter-Schutz'),
      content: const Text(
        'Ignorierte Pokémon (z. B. dein eigenes Starter-Pokémon aus "Los, Pikachu!") werden bei Kampfeintritten übersprungen, bis du sie hier wieder entfernst.',
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(ctx).pop(),
          child: const Text('OK'),
        ),
      ],
    ),
  );
}
