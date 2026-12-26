import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import '../../../i18n/strings.g.dart';
import '../../../providers/dex_provider.dart';
import '../../../providers/settings_provider.dart';

/// Settings card controlling Event Dex archive links, live feed updates, and proof video Wi-Fi policy.
class EventDexSettingsCard extends StatelessWidget {
  const EventDexSettingsCard({super.key});

  @override
  Widget build(BuildContext context) {
    final settings = context.watch<SettingsProvider>();
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(Icons.event_available, size: 20),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    t.event_dex_title,
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ],
            ),
            const Divider(),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(t.event_settings_gallery_links),
              value: settings.showEventsGalleryLinks,
              onChanged: settings.setShowEventsGalleryLinks,
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(t.event_settings_auto_feed),
              value: settings.autoRefreshEventFeed,
              onChanged: settings.setAutoRefreshEventFeed,
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(t.event_settings_proof_wifi_only),
              value: settings.syncProofVideosWifiOnly,
              onChanged: settings.setSyncProofVideosWifiOnly,
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                OutlinedButton.icon(
                  onPressed: () async {
                    await context.read<DexProvider>().refreshEventFeed();
                  },
                  icon: const Icon(Icons.sync, size: 18),
                  label: Text(t.event_feed_refresh),
                ),
                TextButton.icon(
                  onPressed: () async {
                    await context.read<DexProvider>().resetEventFeedOverlay();
                  },
                  icon: const Icon(Icons.restart_alt, size: 18),
                  label: Text(t.event_feed_reset),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
