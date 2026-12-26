import 'package:material_ui/material_ui.dart';
import 'package:pkscope_core/models.dart' show EventDistribution;
import 'package:provider/provider.dart';
import '../../models/dex_view_models.dart';
import '../../models/user_dex.dart';
import '../../providers/dex_provider.dart';
import '../../providers/settings_provider.dart';
import '../../services/google_drive_sync_service.dart';
import '../../services/proof_media_storage_service.dart';
import 'event_detail_sheet.dart';
import 'event_instances_sheet.dart';

/// Shared helper to open [EventDetailSheet] (and nested [EventInstancesSheet])
/// for an `event_*` [DexDisplayEntry] inside normal or regional Dex views.
class EventDetailLauncher {
  /// Returns `true` if [entry] matched an [EventDistribution] and the sheet was opened.
  static bool tryOpenForEntry({
    required BuildContext context,
    required DexDisplayEntry entry,
    required UserDex liveDex,
    required DexProvider provider,
  }) {
    final eventId = entry.eventId ??
        (entry.uniqueId.startsWith('event_') ? entry.uniqueId.substring(6) : null);
    if (eventId == null || eventId.isEmpty) return false;

    EventDistribution? matched;
    for (final ev in provider.eventDistributions) {
      if (ev.eventId == eventId) {
        matched = ev;
        break;
      }
    }
    if (matched == null) return false;
    final ev = matched;

    bool showGalleryLinks = true;
    String langCode = 'en';
    try {
      final settings = context.read<SettingsProvider>();
      showGalleryLinks = settings.showEventsGalleryLinks;
      langCode = settings.currentLanguage;
    } catch (_) {}

    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (_) => EventDetailSheet(
        event: ev,
        pokemon: entry.pokemon,
        isCaught: liveDex.caughtIds.contains(ev.dexUniqueId),
        caughtLanguages: liveDex.caughtLanguages[ev.dexUniqueId] ?? const [],
        instances: provider
            .getEventInstancesForDex(liveDex.id)
            .where((i) => i.eventId == ev.eventId && !i.isDeleted)
            .toList(),
        showEventsGalleryLinks: showGalleryLinks,
        languageCode: langCode,
        onToggleCaught: () {
          final uid = ev.dexUniqueId;
          final next = List<String>.from(liveDex.caughtIds);
          final nowCaught = !next.contains(uid);
          if (nowCaught) {
            next.add(uid);
          } else {
            next.remove(uid);
          }
          liveDex.caughtIds = next;
          provider.db.savePokemonStatus(liveDex.id, uid, isCaught: nowCaught);
          provider.triggerAutoUpload();
          provider.saveUserDexAndSync(liveDex);
          Navigator.pop(context);
        },
        onToggleLanguage: (lang) {
          final uid = ev.dexUniqueId;
          final current = List<String>.from(liveDex.caughtLanguages[uid] ?? const []);
          if (current.contains(lang)) {
            current.remove(lang);
          } else {
            current.add(lang);
          }
          liveDex.caughtLanguages[uid] = current;
          provider.db.savePokemonStatus(liveDex.id, uid, languages: current);
          provider.saveUserDexAndSync(liveDex);
        },
        onOpenInstances: () {
          Navigator.pop(context);
          final storageService = ProofMediaStorageService();
          showModalBottomSheet<void>(
            context: context,
            isScrollControlled: true,
            builder: (_) => EventInstancesSheet(
              dexId: liveDex.id,
              event: ev,
              initialInstances: provider
                  .getEventInstancesForDex(liveDex.id)
                  .where((i) => i.eventId == ev.eventId)
                  .toList(),
              storageService: storageService,
              onSaveInstance: provider.saveEventInstanceAndSync,
              onDeleteInstance: (instanceId) =>
                  provider.deleteEventInstanceAndSync(liveDex.id, instanceId),
              onDownloadRemoteProof: (ref) =>
                  GoogleDriveSyncService.instance.downloadProofMediaLazy(
                mediaRef: ref,
                storageService: storageService,
              ),
            ),
          );
        },
      ),
    );
    return true;
  }
}
