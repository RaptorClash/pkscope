import '../../models/dex_view_models.dart';
import '../../models/user_dex.dart';
import '../../providers/dex_provider.dart';
import '../../utils/dex_logic_helper.dart';
import '../shiny_lock_service.dart';
import 'catch_list_models.dart';
import 'catch_list_parser.dart';

/// Matches parsed catch-list records against a target Dex, builds Dry-Run
/// previews, and executes atomic imports via [DexProvider.batchUpdatePokemonStatus].
class CatchListImportService {
  const CatchListImportService._();

  static String _normalizeName(String input) {
    return input
        .toLowerCase()
        .replaceAll('é', 'e')
        .replaceAll('è', 'e')
        .replaceAll('ê', 'e')
        .replaceAll('à', 'a')
        .replaceAll('â', 'a')
        .replaceAll('ä', 'ae')
        .replaceAll('ö', 'oe')
        .replaceAll('ü', 'ue')
        .replaceAll('ß', 'ss')
        .replaceAll('♀', '-f')
        .replaceAll('♂', '-m')
        .replaceAll(RegExp(r'[^a-z0-9\-]'), '')
        .trim();
  }

  static bool _matchesForm(DexDisplayEntry entry, String? formHint) {
    final uid = entry.uniqueId.split('__').first.toLowerCase();
    final formName = (entry.resolvedForm?.name ?? '').toLowerCase();
    final suffix = entry.displaySuffix.toLowerCase();

    if (formHint == null || formHint.isEmpty) {
      return formName.isEmpty ||
          DexLogicHelper.canonicalBaseFormNames.contains(formName) ||
          !uid.contains('_');
    }

    final h = formHint.toLowerCase();
    if (uid == '${entry.pokemon.id}_$h' || uid.endsWith('_$h')) return true;
    if (formName == h || formName.contains(h)) return true;
    if (suffix.contains(h)) return true;
    if (h == 'female' && (uid.endsWith('_f') || formName == 'f')) return true;
    if (h == 'male' && (uid.endsWith('_m') || formName == 'm')) return true;
    return false;
  }

  /// Builds a non-destructive Dry-Run preview for [rawInput] against [dexEntries].
  static CatchListPreview buildPreview(
    String rawInput,
    UserDex dex,
    List<DexDisplayEntry> dexEntries,
    CatchListImportMode mode,
  ) {
    final parsed = CatchListParser.parse(rawInput);
    final validEntries = dexEntries
        .where((e) => e.uniqueId.isNotEmpty && !e.isPlaceholder)
        .toList();

    final byUniqueId = <String, DexDisplayEntry>{};
    final byDexNumber = <int, List<DexDisplayEntry>>{};
    final byNormalizedName = <String, List<DexDisplayEntry>>{};

    for (final entry in validEntries) {
      byUniqueId[entry.uniqueId.toLowerCase()] = entry;
      byDexNumber.putIfAbsent(entry.pokemon.id, () => []).add(entry);
      for (final name in entry.pokemon.names.values) {
        final norm = _normalizeName(name);
        if (norm.isNotEmpty) {
          byNormalizedName.putIfAbsent(norm, () => []).add(entry);
        }
      }
      final normDe = _normalizeName(entry.pokemon.nameDe);
      final normEn = _normalizeName(entry.pokemon.nameEn);
      if (normDe.isNotEmpty) {
        byNormalizedName.putIfAbsent(normDe, () => []).add(entry);
      }
      if (normEn.isNotEmpty) {
        byNormalizedName.putIfAbsent(normEn, () => []).add(entry);
      }
    }

    DexDisplayEntry? matchEntry(ParsedCatchRecord record) {
      if (record.uniqueId != null && record.uniqueId!.isNotEmpty) {
        final exact = byUniqueId[record.uniqueId!.toLowerCase()];
        if (exact != null) return exact;
      }

      List<DexDisplayEntry> candidates = const [];
      if (record.dexNumber != null) {
        candidates = byDexNumber[record.dexNumber!] ?? const [];
      }
      if (candidates.isEmpty && record.name != null && record.name!.isNotEmpty) {
        final norm = _normalizeName(record.name!);
        candidates = byNormalizedName[norm] ?? const [];
      }
      if (candidates.isEmpty) return null;

      if (record.formHint != null && record.formHint!.isNotEmpty) {
        for (final c in candidates) {
          if (_matchesForm(c, record.formHint)) return c;
        }
        return null;
      }

      for (final c in candidates) {
        if (_matchesForm(c, null)) return c;
      }
      return candidates.first;
    }

    final statusIndex = DexStatusIndex.fromDex(dex);
    final newlyMatched = <DexDisplayEntry>[];
    final alreadyCaught = <DexDisplayEntry>[];
    final skippedShinyLocked = <DexDisplayEntry>[];
    final unmatchedLines = <String>[];
    final matchedRecords = <String, ParsedCatchRecord>{};
    final importedCaughtIds = <String>{};
    final seenMatchedIds = <String>{};

    for (final record in parsed.records) {
      if (!record.isCaught) continue;

      final matched = matchEntry(record);
      if (matched == null) {
        if (record.rawLine.trim().isNotEmpty) {
          unmatchedLines.add(record.rawLine.trim());
        }
        continue;
      }

      if (!seenMatchedIds.add(matched.uniqueId)) continue;
      importedCaughtIds.add(matched.uniqueId);
      matchedRecords[matched.uniqueId] = record;

      final isCurrentlyCaught = DexLogicHelper.isPokemonCaught(
        dex,
        matched.uniqueId,
        statusIndex: statusIndex,
      );
      final isLocked = (dex.isShinyDex || record.isShiny) &&
          ShinyLockService.isUniqueIdBlockingShinyLock(
            matched.uniqueId,
            dexRegion: dex.region,
          );

      if (isLocked && !isCurrentlyCaught) {
        skippedShinyLocked.add(matched);
      } else if (isCurrentlyCaught) {
        alreadyCaught.add(matched);
      } else {
        newlyMatched.add(matched);
      }
    }

    final toUncheckInOverwrite = <DexDisplayEntry>[];
    if (mode == CatchListImportMode.overwrite) {
      for (final entry in validEntries) {
        final isCurrentlyCaught = DexLogicHelper.isPokemonCaught(
          dex,
          entry.uniqueId,
          statusIndex: statusIndex,
        );
        if (isCurrentlyCaught && !importedCaughtIds.contains(entry.uniqueId)) {
          toUncheckInOverwrite.add(entry);
        }
      }
    }

    return CatchListPreview(
      detectedFormat: parsed.format,
      newlyMatched: newlyMatched,
      alreadyCaught: alreadyCaught,
      toUncheckInOverwrite: toUncheckInOverwrite,
      skippedShinyLocked: skippedShinyLocked,
      unmatchedLines: unmatchedLines,
      matchedRecordsByUniqueId: matchedRecords,
    );
  }

  /// Applies [preview] atomically to [dex] via [provider.batchUpdatePokemonStatus].
  static Future<BatchUpdateResult> applyImport(
    DexProvider provider,
    UserDex dex,
    CatchListPreview preview,
    CatchListImportMode mode,
  ) async {
    final beforeCaught = List<String>.from(dex.caughtIds);
    final beforeShiny = List<String>.from(dex.shinyIds);
    final beforeAlpha = List<String>.from(dex.alphaIds);

    int totalChanged = 0;
    int totalSkippedLocked = 0;

    final toCatchIds = preview.newlyMatched.map((e) => e.uniqueId).toList();
    if (toCatchIds.isNotEmpty) {
      final catchRes = await provider.batchUpdatePokemonStatus(
        dex.id,
        toCatchIds,
        isCaught: true,
      );
      totalChanged += catchRes.changedCount;
      totalSkippedLocked += catchRes.skippedShinyLockedCount;
    }

    final shinyIds = preview.matchedRecordsByUniqueId.entries
        .where((e) => e.value.isShiny)
        .map((e) => e.key)
        .toList();
    if (shinyIds.isNotEmpty) {
      final shinyRes = await provider.batchUpdatePokemonStatus(
        dex.id,
        shinyIds,
        isShiny: true,
      );
      totalChanged += shinyRes.changedCount;
      totalSkippedLocked += shinyRes.skippedShinyLockedCount;
    }

    final alphaIds = preview.matchedRecordsByUniqueId.entries
        .where((e) => e.value.isAlpha)
        .map((e) => e.key)
        .toList();
    if (alphaIds.isNotEmpty) {
      final alphaRes = await provider.batchUpdatePokemonStatus(
        dex.id,
        alphaIds,
        isAlpha: true,
      );
      totalChanged += alphaRes.changedCount;
    }

    if (mode == CatchListImportMode.overwrite &&
        preview.toUncheckInOverwrite.isNotEmpty) {
      final uncheckRes = await provider.batchUpdatePokemonStatus(
        dex.id,
        preview.toUncheckInOverwrite.map((e) => e.uniqueId),
        isCaught: false,
      );
      totalChanged += uncheckRes.changedCount;
    }

    return BatchUpdateResult(
      changedCount: totalChanged,
      skippedShinyLockedCount: totalSkippedLocked,
      snapshot: BatchStatusSnapshot(
        dexId: dex.id,
        previousCaughtIds: beforeCaught,
        previousShinyIds: beforeShiny,
        previousAlphaIds: beforeAlpha,
      ),
    );
  }
}
