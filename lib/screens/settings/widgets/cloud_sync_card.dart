import 'package:material_ui/material_ui.dart';
import 'package:flutter/foundation.dart';
import 'package:provider/provider.dart';
import '../../../../i18n/strings.g.dart';
import '../../../../providers/settings_provider.dart';
import '../../../../providers/dex_provider.dart';
import '../../../../providers/shiny_hunt_provider.dart';
import '../../../../services/google_drive_sync_service.dart';
import '../../../../services/database_service.dart';
import '../../../../utils/notification_helper.dart';
import 'settings_helper.dart';

class CloudSyncCard extends StatefulWidget {
  const CloudSyncCard({super.key});

  @override
  State<CloudSyncCard> createState() => _CloudSyncCardState();
}

class _CloudSyncCardState extends State<CloudSyncCard> {
  late final TextEditingController _clientIdController;
  late final TextEditingController _clientSecretController;

  @override
  void initState() {
    super.initState();
    final settingsProvider = context.read<SettingsProvider>();
    _clientIdController = TextEditingController(
      text: settingsProvider.googleClientId,
    );
    _clientSecretController = TextEditingController(
      text: settingsProvider.googleClientSecret,
    );
  }

  void _scheduleControllerSync(
    TextEditingController controller,
    String value,
    String Function() latestValue,
  ) {
    if (controller.text == value) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final current = latestValue();
      if (controller.text != current) {
        controller.value = TextEditingValue(
          text: current,
          selection: TextSelection.collapsed(offset: current.length),
        );
      }
    });
  }

  @override
  void dispose() {
    _clientIdController.dispose();
    _clientSecretController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final settingsProvider = context.watch<SettingsProvider>();
    final dexProvider = context.watch<DexProvider>();
    _scheduleControllerSync(
      _clientIdController,
      settingsProvider.googleClientId,
      () => context.read<SettingsProvider>().googleClientId,
    );
    _scheduleControllerSync(
      _clientSecretController,
      settingsProvider.googleClientSecret,
      () => context.read<SettingsProvider>().googleClientSecret,
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Padding(
          padding: const EdgeInsets.only(bottom: 8.0, left: 8.0, right: 8.0),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(
                children: [
                  Icon(
                    Icons.cloud_sync,
                    size: 20,
                    color: Theme.of(context).colorScheme.primary,
                  ),
                  const SizedBox(width: 8),
                  Text(
                    t.cloud_sync,
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.bold,
                      color: Theme.of(context).colorScheme.primary,
                    ),
                  ),
                ],
              ),
              IconButton(
                icon: const Icon(Icons.help_outline),
                color: Theme.of(context).colorScheme.primary,
                tooltip: t.cloud_tut_title,
                onPressed: () => _showCloudSetupTutorial(context),
              ),
            ],
          ),
        ),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16.0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                TextField(
                  controller: _clientIdController,
                  decoration: InputDecoration(
                    labelText: t.google_client_id,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                    prefixIcon: const Icon(Icons.vpn_key),
                    filled: true,
                    fillColor: Theme.of(context)
                        .colorScheme
                        .surfaceContainerHighest
                        .withValues(alpha: 0.3),
                  ),
                  onChanged: (val) => settingsProvider.setGoogleClientId(val),
                ),
                const SizedBox(height: 12),
                if (!kIsWeb)
                  TextField(
                    controller: _clientSecretController,
                    decoration: InputDecoration(
                      labelText: t.google_client_secret,
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                      prefixIcon: const Icon(Icons.lock),
                      filled: true,
                      fillColor: Theme.of(context)
                          .colorScheme
                          .surfaceContainerHighest
                          .withValues(alpha: 0.3),
                    ),
                    obscureText: true,
                    onChanged: (val) =>
                        settingsProvider.setGoogleClientSecret(val),
                  ),
                if (!kIsWeb) const SizedBox(height: 16),
                const Divider(height: 32),
                Row(
                  children: [
                    Expanded(
                      child: ElevatedButton.icon(
                        style: ElevatedButton.styleFrom(
                          backgroundColor:
                              GoogleDriveSyncService.instance.isSignedIn
                              ? Colors.red.shade400
                              : Theme.of(context).colorScheme.primary,
                          foregroundColor: Colors.white,
                        ),
                        icon: Icon(
                          GoogleDriveSyncService.instance.isSignedIn
                              ? Icons.logout
                              : Icons.login,
                        ),
                        label: FittedBox(
                          child: Text(
                            GoogleDriveSyncService.instance.isSignedIn
                                ? t.logout_drive
                                : t.login_drive,
                          ),
                        ),
                        onPressed: () async {
                          if (GoogleDriveSyncService.instance.isSignedIn) {
                            await GoogleDriveSyncService.instance.signOut();
                          } else {
                            if (settingsProvider.googleClientId.isEmpty ||
                                (!kIsWeb &&
                                    settingsProvider
                                        .googleClientSecret
                                        .isEmpty)) {
                              NotificationHelper.showError(
                                "Bitte Anmeldedaten eintragen!",
                              );
                              return;
                            }
                            String result = await GoogleDriveSyncService
                                .instance
                                .signIn(
                                  settingsProvider.googleClientId,
                                  settingsProvider.googleClientSecret,
                                );
                            if (result == "OK") {
                              NotificationHelper.showSuccess(
                                "Login erfolgreich!",
                              );
                            } else {
                              NotificationHelper.showError(
                                "Login fehlgeschlagen: $result",
                              );
                            }
                          }
                          if (!mounted) return;
                          setState(() {});
                        },
                      ),
                    ),
                    const SizedBox(width: 16),
                    Expanded(
                      child: ElevatedButton.icon(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: Colors.green,
                          foregroundColor: Colors.white,
                        ),
                        icon: const Icon(Icons.sync),
                        label: FittedBox(
                          child: Text(t.sync_now),
                        ),
                        onPressed: () async {
                          if (!GoogleDriveSyncService.instance.isSignedIn) {
                            NotificationHelper.showWarning(
                              t.please_login_first,
                            );
                            return;
                          }
                          showDialog(
                            context: context,
                            barrierDismissible: false,
                            builder: (context) => const Center(
                              child: CircularProgressIndicator(),
                            ),
                          );
                          try {
                            final shinyHuntProvider =
                                context.read<ShinyHuntProvider>();
                            await shinyHuntProvider.flushPendingWrites();
                            final cloudData = await GoogleDriveSyncService
                                .instance
                                .downloadBackup();
                            if (cloudData != null) {
                              await dexProvider.mergeCloudData(cloudData);
                              await shinyHuntProvider.loadHunts();
                            }
                            await shinyHuntProvider.flushPendingWrites();
                            final Map<String, dynamic> exportData =
                                await DatabaseService.instance
                                    .exportCloudSyncData();
                            bool success = await GoogleDriveSyncService.instance
                                .uploadBackup(exportData);
                            if (context.mounted) {
                              Navigator.pop(context);
                              if (success) {
                                NotificationHelper.showSuccess(
                                  t.sync_success,
                                );
                              } else {
                                NotificationHelper.showError(
                                  "Upload fehlgeschlagen.",
                                );
                              }
                            }
                          } catch (e) {
                            if (context.mounted) {
                              Navigator.pop(context);
                              NotificationHelper.showError("Sync Fehler: $e");
                            }
                          }
                        },
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  void _showCloudSetupTutorial(BuildContext context) {
    showDialog(
      context: context,
      builder: (context) {
        return AlertDialog(
          title: Row(
            children: [
              const Icon(Icons.cloud_done, color: Colors.blue),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  t.cloud_tut_title,
                  style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ],
          ),
          content: SizedBox(
            width: double.maxFinite,
            child: SingleChildScrollView(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: Colors.blue.withValues(alpha: 0.1),
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(
                        color: Colors.blue.withValues(alpha: 0.3),
                      ),
                    ),
                    child: Text(
                      t.cloud_tut_intro,
                      style: const TextStyle(
                        fontSize: 13,
                        fontStyle: FontStyle.italic,
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  _buildTutorialStep(
                    context,
                    1,
                    t.cloud_tut_step1,
                    linkUrl: 'https://console.cloud.google.com',
                    linkText: '  console.cloud.google.com',
                  ),
                  _buildTutorialStep(
                    context,
                    2,
                    t.cloud_tut_step2,
                  ),
                  _buildTutorialStep(
                    context,
                    3,
                    t.cloud_tut_step3,
                  ),
                  _buildTutorialStep(
                    context,
                    4,
                    t.cloud_tut_step4,
                  ),
                  _buildTutorialStep(
                    context,
                    5,
                    kIsWeb
                        ? t.cloud_tut_step5_web
                        : t.cloud_tut_step5,
                    isImportant: true,
                  ),
                  _buildTutorialStep(
                    context,
                    6,
                    kIsWeb
                        ? t.cloud_tut_step6_web
                        : t.cloud_tut_step6,
                  ),
                  _buildTutorialStep(
                    context,
                    7,
                    t.cloud_tut_step7,
                  ),
                  _buildTutorialStep(
                    context,
                    8,
                    t.cloud_tut_step8,
                  ),
                  _buildTutorialStep(
                    context,
                    9,
                    t.cloud_tut_step9,
                  ),
                  _buildTutorialStep(
                    context,
                    10,
                    t.cloud_tut_step10,
                  ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: Text(t.close),
            ),
          ],
        );
      },
    );
  }

  Widget _buildTutorialStep(
    BuildContext context,
    int stepNumber,
    String text, {
    bool isImportant = false,
    String? linkUrl,
    String? linkText,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12.0),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          CircleAvatar(
            radius: 12,
            backgroundColor: isImportant
                ? Theme.of(context).colorScheme.error
                : Theme.of(context).colorScheme.primary,
            child: Text(
              stepNumber.toString(),
              style: const TextStyle(
                fontSize: 12,
                color: Colors.white,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  text,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: isImportant
                        ? FontWeight.bold
                        : FontWeight.normal,
                    color: isImportant
                        ? Theme.of(context).colorScheme.error
                        : null,
                  ),
                ),
                if (linkUrl != null && linkText != null) ...[
                  const SizedBox(height: 4),
                  InkWell(
                    onTap: () => SettingsHelper.launchURL(linkUrl),
                    child: Text(
                      linkText,
                      style: const TextStyle(
                        fontSize: 13,
                        color: Colors.blue,
                        decoration: TextDecoration.underline,
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}
