import 'package:file_selector/file_selector.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:material_ui/material_ui.dart';
import 'package:pkscope_core/models.dart'
    show EventDistribution, EventInstance, EventProofMediaRef;
import 'package:universal_io/io.dart';
import 'package:uuid/uuid.dart';
import '../../i18n/strings.g.dart';
import '../../services/proof_media_storage_service.dart';

/// Bottom sheet for managing multiple collector [EventInstance] copies and their proof media.
class EventInstancesSheet extends StatefulWidget {
  final String dexId;
  final EventDistribution event;
  final List<EventInstance> initialInstances;
  final ProofMediaStorageService storageService;
  final Future<void> Function(EventInstance instance) onSaveInstance;
  final Future<void> Function(String instanceId) onDeleteInstance;
  final Future<bool> Function(EventProofMediaRef ref)? onDownloadRemoteProof;
  final bool isWebOverride;

  const EventInstancesSheet({
    super.key,
    required this.dexId,
    required this.event,
    required this.initialInstances,
    required this.storageService,
    required this.onSaveInstance,
    required this.onDeleteInstance,
    this.onDownloadRemoteProof,
    this.isWebOverride = false,
  });

  @override
  State<EventInstancesSheet> createState() => _EventInstancesSheetState();
}

class _EventInstancesSheetState extends State<EventInstancesSheet> {
  late List<EventInstance> _instances;

  bool get _isWeb => kIsWeb || widget.isWebOverride;

  @override
  void initState() {
    super.initState();
    _instances = List.of(widget.initialInstances);
  }

  Future<void> _addOrEditInstance([EventInstance? existing]) async {
    final defaultLang = const <String, String>{
          'de': 'GER',
          'en': 'ENG',
          'fr': 'FRE',
          'es': 'SPA',
          'it': 'ITA',
          'ja': 'JPN',
          'ko': 'KOR',
          'zh': 'CHS',
        }[LocaleSettings.currentLocale.languageCode] ??
        'ENG';
    final saved = await showDialog<EventInstance>(
      context: context,
      builder: (_) => _EventInstanceEditorDialog(
        dexId: widget.dexId,
        eventId: widget.event.eventId,
        existing: existing,
        defaultLanguage: defaultLang,
        tagLabel: _tagLabel,
      ),
    );

    if (saved != null) {
      await widget.onSaveInstance(saved);
      if (mounted) {
        setState(() {
          final idx = _instances.indexWhere((i) => i.id == saved.id);
          if (idx >= 0) {
            _instances[idx] = saved;
          } else {
            _instances.add(saved);
          }
        });
      }
    }
  }

  Future<void> _attachMedia(EventInstance instance) async {
    if (_isWeb) return;
    final file = await openFile();
    if (file == null) return;
    final ref = await widget.storageService.saveProofFile(
      instanceId: instance.id,
      sourceFilePath: file.path,
    );
    final updated = instance.copyWith(
      mediaRefs: [...instance.mediaRefs, ref],
      updatedAt: DateTime.now().toUtc().millisecondsSinceEpoch,
    );
    await widget.onSaveInstance(updated);
    if (mounted) {
      setState(() {
        final idx = _instances.indexWhere((i) => i.id == updated.id);
        if (idx >= 0) _instances[idx] = updated;
      });
    }
  }

  Future<void> _deleteInstance(EventInstance instance) async {
    if (!_isWeb) {
      await widget.storageService.deleteInstanceMedia(instance.id);
    }
    await widget.onDeleteInstance(instance.id);
    if (mounted) {
      setState(() {
        _instances.removeWhere((i) => i.id == instance.id);
      });
    }
  }

  String _tagLabel(String tag) => switch (tag) {
    'self_redeemed' => t.event_proof_self_redeemed,
    'wondercard_proof' => t.event_proof_wondercard,
    'video_proof' => t.event_proof_video,
    'a_button_proof' => t.event_proof_a_button,
    'traded' => t.event_proof_traded,
    _ => tag,
  };

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    t.event_detail_instances,
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
                ElevatedButton.icon(
                  onPressed: () => _addOrEditInstance(),
                  icon: const Icon(Icons.add),
                  label: Text(t.event_instances_add),
                ),
              ],
            ),
            const SizedBox(height: 10),
            if (_instances.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 24),
                child: Text(
                  t.event_instances_empty,
                  textAlign: TextAlign.center,
                ),
              )
            else
              Flexible(
                child: ListView.builder(
                  shrinkWrap: true,
                  itemCount: _instances.length,
                  itemBuilder: (context, idx) {
                    final inst = _instances[idx];
                    return Card(
                      child: Padding(
                        padding: const EdgeInsets.all(10),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    '${inst.language.isEmpty ? '—' : inst.language} · ${inst.redeemDate} ${inst.nature.isNotEmpty ? '· ${inst.nature}' : ''}',
                                    style: const TextStyle(fontWeight: FontWeight.bold),
                                  ),
                                ),
                                IconButton(
                                  icon: const Icon(Icons.edit, size: 18),
                                  onPressed: () => _addOrEditInstance(inst),
                                ),
                                IconButton(
                                  icon: const Icon(Icons.delete_outline, size: 18),
                                  onPressed: () => _deleteInstance(inst),
                                ),
                              ],
                            ),
                            if (inst.proofTypes.isNotEmpty)
                              Wrap(
                                spacing: 4,
                                runSpacing: 4,
                                children: inst.proofTypes
                                    .map((tag) => Chip(
                                          label: Text(_tagLabel(tag)),
                                          visualDensity: VisualDensity.compact,
                                        ))
                                    .toList(),
                              ),
                            if (inst.notes.isNotEmpty)
                              Padding(
                                padding: const EdgeInsets.only(top: 4),
                                child: Text(inst.notes),
                              ),
                            if (inst.mediaRefs.isNotEmpty) ...[
                              const SizedBox(height: 6),
                              Wrap(
                                spacing: 8,
                                runSpacing: 8,
                                children: inst.mediaRefs
                                    .map((ref) => _buildMediaTile(ref))
                                    .toList(),
                              ),
                            ],
                            if (!_isWeb) ...[
                              const SizedBox(height: 6),
                              TextButton.icon(
                                onPressed: () => _attachMedia(inst),
                                icon: const Icon(Icons.attach_file, size: 18),
                                label: Text(t.event_instances_attach_media),
                              ),
                            ],
                          ],
                        ),
                      ),
                    );
                  },
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildMediaTile(EventProofMediaRef ref) {
    if (_isWeb) {
      return Chip(
        avatar: const Icon(Icons.cloud_outlined, size: 16),
        label: Text(t.event_instances_cloud_only),
      );
    }
    return FutureBuilder<File>(
      future: widget.storageService.resolveLocalFileAsync(ref.relativePath),
      builder: (context, snap) {
        final file = snap.data;
        final exists = file != null && file.existsSync();
        if (!exists) {
          return ActionChip(
            avatar: const Icon(Icons.cloud_download, size: 16),
            label: Text(t.event_instances_cloud_only),
            onPressed: widget.onDownloadRemoteProof == null
                ? null
                : () async {
                    final ok = await widget.onDownloadRemoteProof!(ref);
                    if (ok && mounted) setState(() {});
                  },
          );
        }
        if (ref.isImage) {
          return ClipRRect(
            borderRadius: BorderRadius.circular(8),
            child: Image.file(file, width: 64, height: 64, fit: BoxFit.cover),
          );
        }
        return ActionChip(
          avatar: const Icon(Icons.play_circle_outline, size: 16),
          label: Text('${ref.fileName} (${(ref.sizeBytes / (1024 * 1024)).toStringAsFixed(1)} MB)'),
          onPressed: () => widget.storageService.openWithSystemPlayer(ref.relativePath),
        );
      },
    );
  }
}

class _EventInstanceEditorDialog extends StatefulWidget {
  final String dexId;
  final String eventId;
  final EventInstance? existing;
  final String defaultLanguage;
  final String Function(String tag) tagLabel;

  const _EventInstanceEditorDialog({
    required this.dexId,
    required this.eventId,
    required this.existing,
    required this.defaultLanguage,
    required this.tagLabel,
  });

  @override
  State<_EventInstanceEditorDialog> createState() =>
      _EventInstanceEditorDialogState();
}

class _EventInstanceEditorDialogState
    extends State<_EventInstanceEditorDialog> {
  late final TextEditingController _langCtrl;
  late final TextEditingController _dateCtrl;
  late final TextEditingController _natureCtrl;
  late final TextEditingController _notesCtrl;
  late final Set<String> _selectedTags;

  @override
  void initState() {
    super.initState();
    final existing = widget.existing;
    _langCtrl = TextEditingController(
      text: existing?.language ?? widget.defaultLanguage,
    );
    _dateCtrl = TextEditingController(
      text: existing?.redeemDate ??
          DateTime.now().toIso8601String().split('T').first,
    );
    _natureCtrl = TextEditingController(text: existing?.nature ?? '');
    _notesCtrl = TextEditingController(text: existing?.notes ?? '');
    _selectedTags = Set<String>.from(existing?.proofTypes ?? const []);
  }

  @override
  void dispose() {
    _langCtrl.dispose();
    _dateCtrl.dispose();
    _natureCtrl.dispose();
    _notesCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final existing = widget.existing;
    return AlertDialog(
      title: Text(t.event_instances_add),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TextField(
              controller: _langCtrl,
              decoration: InputDecoration(
                labelText: '${t.language} (GER/ENG/JPN/...)',
              ),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: _dateCtrl,
              decoration: const InputDecoration(
                labelText: 'YYYY-MM-DD',
              ),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: _natureCtrl,
              decoration: InputDecoration(labelText: t.event_detail_nature),
            ),
            const SizedBox(height: 8),
            Text(t.event_instances_proof_tags),
            const SizedBox(height: 4),
            Wrap(
              spacing: 6,
              runSpacing: 4,
              children: EventInstance.allProofTypes
                  .map(
                    (tag) => FilterChip(
                      label: Text(widget.tagLabel(tag)),
                      selected: _selectedTags.contains(tag),
                      onSelected: (v) => setState(() {
                        if (v) {
                          _selectedTags.add(tag);
                        } else {
                          _selectedTags.remove(tag);
                        }
                      }),
                    ),
                  )
                  .toList(),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: _notesCtrl,
              maxLines: 3,
              decoration: InputDecoration(labelText: t.event_instances_notes),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(t.cancel),
        ),
        ElevatedButton(
          onPressed: () {
            final now = DateTime.now().toUtc().millisecondsSinceEpoch;
            Navigator.pop(
              context,
              EventInstance(
                id: existing?.id ?? const Uuid().v4(),
                dexId: widget.dexId,
                eventId: widget.eventId,
                language: _langCtrl.text.trim(),
                redeemDate: _dateCtrl.text.trim(),
                nature: _natureCtrl.text.trim(),
                ivs: existing?.ivs ?? const {},
                proofTypes: _selectedTags.toList(),
                notes: _notesCtrl.text.trim(),
                mediaRefs: existing?.mediaRefs ?? const [],
                createdAt: existing?.createdAt ?? now,
                updatedAt: now,
              ),
            );
          },
          child: Text(t.save),
        ),
      ],
    );
  }
}
