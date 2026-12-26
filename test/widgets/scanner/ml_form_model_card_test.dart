import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pkscope/i18n/strings.g.dart';
import 'package:pkscope/services/scanner_core/ml/ml_form_inference_backend.dart';
import 'package:pkscope/services/scanner_core/ml/ml_form_manifest.dart';
import 'package:pkscope/services/scanner_core/ml/ml_form_model_manager.dart';
import 'package:pkscope/services/scanner_core/models/scanner_settings.dart';
import 'package:pkscope/widgets/scanner/ml_form_model_card.dart';

class _NoopBackend implements MlFormInferenceBackend {
  @override
  bool isSupported = true;
  @override
  bool isLoaded = false;

  @override
  Future<void> loadModel(String modelPath, MlFormManifest manifest) async {
    isLoaded = true;
  }

  @override
  Future<Float32List?> runInference(
    Float32List inputTensor,
    List<int> shape,
  ) async =>
      null;

  @override
  Future<void> dispose() async {
    isLoaded = false;
  }
}

MlFormManifest _sampleManifest({String version = '2026.12.1'}) =>
    MlFormManifest(
      schemaVersion: 1,
      modelVersion: version,
      mode: MlModelMode.embedding,
      displayName: 'MobileNetV3-Small',
      modelFile: 'form_mobilenetv3_small.onnx',
      modelSha256:
          '0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef',
      modelBytes: 3200000,
      embeddingsFile: 'form_embeddings.bin',
      embeddingsSha256:
          'fedcba9876543210fedcba9876543210fedcba9876543210fedcba9876543210',
      embeddingsBytes: 2000000,
      embeddingDim: 576,
    );

Widget _wrap({
  required MlFormModelManager manager,
  required ScannerSettings settings,
  required ValueChanged<ScannerSettings> onChanged,
  Future<String?> Function()? onPickLocalZip,
  Future<Uint8List?> Function()? onPickLocalZipBytes,
  Size viewport = const Size(390, 844),
  Brightness brightness = Brightness.dark,
}) {
  return TranslationProvider(
    child: MaterialApp(
      theme: ThemeData(brightness: brightness, useMaterial3: true),
      home: MediaQuery(
        data: MediaQueryData(size: viewport),
        child: Scaffold(
          body: SingleChildScrollView(
            padding: const EdgeInsets.all(12),
            child: MlFormModelCard(
              modelManager: manager,
              settings: settings,
              onSettingsChanged: onChanged,
              onPickLocalZip: onPickLocalZip,
              onPickLocalZipBytes: onPickLocalZipBytes,
            ),
          ),
        ),
      ),
    ),
  );
}

void main() {
  setUp(() {
    LocaleSettings.setLocale(AppLocale.de);
  });

  tearDown(() {
    LocaleSettings.setLocale(AppLocale.en);
  });

  group('MlFormModelCard', () {
    testWidgets('renders notInstalled state with download & import actions',
        (tester) async {
      final manager = MlFormModelManager(backend: _NoopBackend());
      await tester.pumpWidget(
        _wrap(
          manager: manager,
          settings: const ScannerSettings(),
          onChanged: (_) {},
        ),
      );

      expect(find.byKey(const Key('ml_form_model_card')), findsOneWidget);
      expect(find.byKey(const Key('btn_ml_form_download')), findsOneWidget);
      expect(find.byKey(const Key('btn_ml_form_import_zip')), findsOneWidget);
      expect(find.text('0 MB'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('renders downloading progress state cleanly', (tester) async {
      final manager = MlFormModelManager(backend: _NoopBackend());
      manager.status.value = const MlModelStatus(
        state: MlModelLifecycleState.downloading,
        progress: 0.64,
      );

      await tester.pumpWidget(
        _wrap(
          manager: manager,
          settings: const ScannerSettings(),
          onChanged: (_) {},
        ),
      );

      expect(find.byType(LinearProgressIndicator), findsOneWidget);
      expect(find.textContaining('64'), findsWidgets);
      expect(tester.takeException(), isNull);
    });

    testWidgets('renders ready state, update banner, and updates settings',
        (tester) async {
      final manager = MlFormModelManager(backend: _NoopBackend());
      manager.status.value = MlModelStatus(
        state: MlModelLifecycleState.ready,
        progress: 1.0,
        installedManifest: _sampleManifest(version: '2026.12.1'),
        availableUpdate: _sampleManifest(version: '2026.12.2'),
      );

      ScannerSettings current = const ScannerSettings(
        enableMlFormDetection: true,
        preferMlOverColor: false,
        mlFormConfidenceThreshold: 0.72,
      );

      await tester.pumpWidget(
        StatefulBuilder(
          builder: (context, setState) {
            return _wrap(
              manager: manager,
              settings: current,
              onChanged: (next) => setState(() => current = next),
            );
          },
        ),
      );

      expect(find.byKey(const Key('banner_ml_form_update')), findsOneWidget);
      expect(find.byKey(const Key('switch_ml_form_enabled')), findsOneWidget);
      expect(find.byKey(const Key('chip_ml_priority_prefer')), findsOneWidget);
      expect(find.byKey(const Key('slider_ml_confidence')), findsOneWidget);

      await tester.tap(find.byKey(const Key('chip_ml_priority_prefer')));
      await tester.pump();
      expect(current.preferMlOverColor, isTrue);

      await tester.tap(find.byKey(const Key('switch_ml_form_enabled')));
      await tester.pump();
      expect(current.enableMlFormDetection, isFalse);
      expect(tester.takeException(), isNull);
    });

    testWidgets('renders unsupported Web state and error state cleanly',
        (tester) async {
      final manager = MlFormModelManager(backend: _NoopBackend());
      manager.status.value = const MlModelStatus(
        state: MlModelLifecycleState.unsupported,
      );
      await tester.pumpWidget(
        _wrap(
          manager: manager,
          settings: const ScannerSettings(),
          onChanged: (_) {},
        ),
      );
      expect(find.text('Web'), findsOneWidget);
      expect(find.byKey(const Key('btn_ml_form_download')), findsNothing);

      manager.status.value = const MlModelStatus(
        state: MlModelLifecycleState.error,
        errorMessage: 'Network timeout',
      );
      await tester.pump();
      expect(find.textContaining('Network timeout'), findsOneWidget);
      expect(find.byKey(const Key('btn_ml_form_download')), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('no RenderFlex overflow on 320x480 portrait & 480x320 landscape',
        (tester) async {
      final manager = MlFormModelManager(backend: _NoopBackend());
      manager.status.value = MlModelStatus(
        state: MlModelLifecycleState.ready,
        progress: 1.0,
        installedManifest: _sampleManifest(),
        availableUpdate: _sampleManifest(version: '2026.12.9'),
      );

      for (final size in const [Size(320, 480), Size(480, 320)]) {
        await tester.binding.setSurfaceSize(size);
        await tester.pumpWidget(
          _wrap(
            manager: manager,
            settings: const ScannerSettings(enableMlFormDetection: true),
            onChanged: (_) {},
            viewport: size,
          ),
        );
        await tester.pump();
        expect(
          tester.takeException(),
          isNull,
          reason: 'Overflow detected at viewport $size',
        );
      }
      await tester.binding.setSurfaceSize(null);
    });

    testWidgets('switches copy dynamically on DE <-> EN runtime locale change',
        (tester) async {
      final manager = MlFormModelManager(backend: _NoopBackend());
      await tester.pumpWidget(
        _wrap(
          manager: manager,
          settings: const ScannerSettings(),
          onChanged: (_) {},
        ),
      );
      expect(find.text('ML-Form-Erkennung (Optional)'), findsOneWidget);

      LocaleSettings.setLocale(AppLocale.en);
      await tester.pump();
      expect(find.text('ML Form Detection (Optional)'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('shows dismissible error banner in ready state', (tester) async {
      final manager = MlFormModelManager(backend: _NoopBackend());
      manager.status.value = MlModelStatus(
        state: MlModelLifecycleState.ready,
        progress: 1.0,
        installedManifest: _sampleManifest(version: '2026.12.1'),
        errorMessage: 'SHA-256 mismatch',
      );

      await tester.pumpWidget(
        _wrap(
          manager: manager,
          settings: const ScannerSettings(enableMlFormDetection: true),
          onChanged: (_) {},
        ),
      );

      expect(find.byKey(const Key('banner_ml_form_error')), findsOneWidget);
      expect(find.textContaining('SHA-256 mismatch'), findsOneWidget);

      await tester.tap(find.byKey(const Key('btn_ml_form_dismiss_error')));
      await tester.pump();
      expect(find.byKey(const Key('banner_ml_form_error')), findsNothing);
      expect(manager.status.value.errorMessage, isNull);
      expect(tester.takeException(), isNull);
    });

    testWidgets('opens version switcher dialog with active/cached badges and switches',
        (tester) async {
      final v2 = _sampleManifest(version: '2026.12.2');
      final v1 = _sampleManifest(version: '2026.12.1');
      final manager = _FakeVersionManager(
        initialStatus: MlModelStatus(
          state: MlModelLifecycleState.ready,
          progress: 1.0,
          installedManifest: v2,
          installedVersions: [v2, v1],
          remoteVersions: [v2, v1],
        ),
      );

      await tester.pumpWidget(
        _wrap(
          manager: manager,
          settings: const ScannerSettings(enableMlFormDetection: true),
          onChanged: (_) {},
        ),
      );

      expect(find.byKey(const Key('btn_ml_form_versions')), findsOneWidget);
      await tester.tap(find.byKey(const Key('btn_ml_form_versions')));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('dialog_ml_form_versions')), findsOneWidget);
      expect(find.textContaining('2026.12.2'), findsWidgets);
      expect(find.textContaining('2026.12.1'), findsWidgets);
      expect(find.text('Aktiv'), findsOneWidget);
      expect(find.text('Lokal'), findsWidgets);

      final switchBtnV2 = find.byKey(const Key('btn_ml_version_switch_2026.12.2'));
      final switchBtnV1 = find.byKey(const Key('btn_ml_version_switch_2026.12.1'));
      expect(tester.widget<FilledButton>(switchBtnV2).onPressed, isNull);
      expect(tester.widget<FilledButton>(switchBtnV1).onPressed, isNotNull);

      await tester.tap(switchBtnV1);
      await tester.pumpAndSettle();

      expect(manager.switchedToVersion, '2026.12.1');
      expect(find.byKey(const Key('dialog_ml_form_versions')), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('no RenderFlex overflow on narrow screens with error banner and versions button',
        (tester) async {
      final v2 = _sampleManifest(version: '2026.12.2');
      final v1 = _sampleManifest(version: '2026.12.1');
      final manager = _FakeVersionManager(
        initialStatus: MlModelStatus(
          state: MlModelLifecycleState.ready,
          progress: 1.0,
          installedManifest: v2,
          installedVersions: [v2, v1],
          errorMessage: 'A very long error message that must wrap cleanly without overflowing',
        ),
      );

      for (final size in const [Size(320, 480), Size(480, 320)]) {
        await tester.binding.setSurfaceSize(size);
        await tester.pumpWidget(
          _wrap(
            manager: manager,
            settings: const ScannerSettings(enableMlFormDetection: true),
            onChanged: (_) {},
            viewport: size,
          ),
        );
        await tester.pump();
        expect(
          tester.takeException(),
          isNull,
          reason: 'Overflow detected at viewport $size',
        );
      }
      await tester.binding.setSurfaceSize(null);
    });

    testWidgets('imports local ZIP via byte-based picker (Android SAF safe)',
        (tester) async {
      final manager = _FakeVersionManager(
        initialStatus: const MlModelStatus(
          state: MlModelLifecycleState.notInstalled,
        ),
      );
      final sampleBytes = Uint8List.fromList([1, 2, 3]);

      await tester.pumpWidget(
        _wrap(
          manager: manager,
          settings: const ScannerSettings(),
          onChanged: (_) {},
          onPickLocalZipBytes: () async => sampleBytes,
        ),
      );

      await tester.tap(find.byKey(const Key('btn_ml_form_import_zip')));
      await tester.pumpAndSettle();

      expect(manager.importedBytes, sampleBytes);
      expect(tester.takeException(), isNull);
    });
  });
}

class _FakeVersionManager extends MlFormModelManager {
  String? switchedToVersion;
  Uint8List? importedBytes;

  _FakeVersionManager({required MlModelStatus initialStatus})
      : super(backend: _NoopBackend()) {
    status.value = initialStatus;
  }

  @override
  Future<void> importFromZipBytes(Uint8List zipBytes) async {
    importedBytes = zipBytes;
  }

  @override
  Future<List<MlFormManifest>> fetchAvailableVersions() async {
    return status.value.availableVersions;
  }

  @override
  Future<void> switchToVersion(MlFormManifest targetManifest) async {
    switchedToVersion = targetManifest.modelVersion;
    status.value = status.value.copyWith(
      state: MlModelLifecycleState.ready,
      installedManifest: targetManifest,
    );
  }
}
