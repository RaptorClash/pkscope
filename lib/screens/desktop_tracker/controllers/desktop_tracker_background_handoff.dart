import 'dart:async';

import '../../../providers/dex_provider.dart';
import '../../../services/desktop_tracker/desktop_tracker_service.dart';
import '../../../services/mobile_scanner/camera_frame_pump.dart';
import '../../../services/scanner_core/models/scanner_event.dart';
import '../../../utils/dex_logic_helper.dart';
import 'desktop_tracker_dex_controller.dart';

/// Encapsulates background session keep-alive checks, camera auto-counter
/// handoff, and [DesktopTrackerService] handler wiring executed on screen
/// dispose.
class DesktopTrackerBackgroundHandoff {
  const DesktopTrackerBackgroundHandoff._();

  /// Returns `true` when tracking should stay alive after [DesktopTrackerScreen]
  /// is disposed.
  static bool shouldKeepAlive({
    required bool keepTrackingInBackground,
    required bool isCameraSourceSelected,
    required bool autoCounterUsingThisCoordinator,
    required bool isServiceTrackingActive,
    required bool isScanningActive,
    required bool hasUserToggledScan,
    required bool hasCustomScreenRegion,
    required bool showFloatingHud,
  }) {
    return keepTrackingInBackground &&
        (!isCameraSourceSelected || autoCounterUsingThisCoordinator) &&
        (isServiceTrackingActive ||
            isScanningActive ||
            hasUserToggledScan ||
            hasCustomScreenRegion ||
            showFloatingHud ||
            autoCounterUsingThisCoordinator);
  }

  /// Configures background pause/resume and camera cleanup callbacks when a
  /// webcam source stays alive for an active Shiny-Hunt auto-counter.
  static void configureCameraAutoCounterHandoff({
    required DesktopTrackerService service,
    required CameraFramePump? Function() getCameraFramePump,
    required Future<void> Function() stopAndDisposeSource,
    required void Function() disposeWebcamController,
  }) {
    service.setBackgroundPauseHandler((paused) async {
      final pump = getCameraFramePump();
      if (pump == null) return;
      if (paused) {
        await pump.pause();
      } else {
        await pump.resume();
      }
    });
    service.setBackgroundCleanup(() async {
      await stopAndDisposeSource();
      disposeWebcamController();
    });
  }

  /// Wires background Dex catch/unmark/auto-catch callbacks and attaches the
  /// background Dex listener on [service].
  static void configureServiceHandlers({
    required DesktopTrackerService service,
    required DexProvider? dexProvider,
    required String? fallbackDexId,
    required bool autoMarkCaught,
  }) {
    service.configureBackgroundHandlers(
      isCaughtChecker: (pid) {
        if (dexProvider == null) return false;
        final targetDex = DesktopTrackerDexController.resolveTargetDex(
          dexProvider,
          service.activeDexId ?? fallbackDexId,
        );
        return targetDex != null &&
            DexLogicHelper.isPokemonCaught(targetDex, pid.toString());
      },
      isEventCaughtChecker: (ev) {
        if (dexProvider == null || ev.pokemonId == null) return false;
        final targetDex = DesktopTrackerDexController.resolveTargetDex(
          dexProvider,
          service.activeDexId ?? fallbackDexId,
        );
        if (targetDex == null) return false;
        final poke = dexProvider.allPokemon
            .where((p) => p.id == ev.pokemonId)
            .firstOrNull;
        return DesktopTrackerDexController.isEventCaughtInDex(
          targetDex,
          poke,
          ev,
        );
      },
      onMarkCaught: (ev) async {
        if (dexProvider == null || ev.pokemonId == null) return;
        final targetDex = DesktopTrackerDexController.resolveTargetDex(
          dexProvider,
          service.activeDexId ?? fallbackDexId,
        );
        if (targetDex == null) return;
        final poke = dexProvider.allPokemon
            .where((p) => p.id == ev.pokemonId)
            .firstOrNull;
        final targetId =
            DesktopTrackerDexController.resolveNextCatchTargetUniqueId(
          targetDex: targetDex,
          pokemon: poke,
          pokemonId: ev.pokemonId!,
          formName: ev.formName,
          isShiny: ev.isShiny,
          isAlpha: ev.isAlpha,
        );
        await DesktopTrackerDexController.persistCaughtStatus(
          dexProvider,
          targetDex,
          ev.pokemonId!,
          targetUniqueId: targetId,
          isShiny: ev.isShiny,
          isAlpha: ev.isAlpha,
        );
      },
      onUnmarkCaught: (ev) async {
        if (dexProvider == null || ev.pokemonId == null) return;
        final targetDex = DesktopTrackerDexController.resolveTargetDex(
          dexProvider,
          service.activeDexId ?? fallbackDexId,
        );
        if (targetDex == null) return;
        final poke = dexProvider.allPokemon
            .where((p) => p.id == ev.pokemonId)
            .firstOrNull;
        final targets = DesktopTrackerDexController.resolveUncaughtTargets(
          targetDex: targetDex,
          pokemon: poke,
          pokemonId: ev.pokemonId!,
          formName: ev.formName,
        );
        await DesktopTrackerDexController.persistUncaughtStatus(
          dexProvider,
          targetDex,
          ev.pokemonId!,
          targetUniqueId: targets.targetUniqueId,
          targetUniqueIds: targets.targetUniqueIds,
          skipSaveIfUnchanged: true,
        );
      },
      onBackgroundAutoCatch: autoMarkCaught
          ? (ev) async {
              if (dexProvider == null ||
                  !ev.type.isAcquisitionEvent ||
                  ev.pokemonId == null) {
                return;
              }
              final targetDex = DesktopTrackerDexController.resolveTargetDex(
                dexProvider,
                service.activeDexId ?? fallbackDexId,
              );
              if (targetDex == null) return;
              final poke = dexProvider.allPokemon
                  .where((p) => p.id == ev.pokemonId)
                  .firstOrNull;
              final targetId =
                  DesktopTrackerDexController.resolveNextCatchTargetUniqueId(
                targetDex: targetDex,
                pokemon: poke,
                pokemonId: ev.pokemonId!,
                formName: ev.formName,
                isShiny: ev.isShiny,
                isAlpha: ev.isAlpha,
              );
              await DesktopTrackerDexController.persistCaughtStatus(
                dexProvider,
                targetDex,
                ev.pokemonId!,
                targetUniqueId: targetId,
                isShiny: ev.isShiny,
                isAlpha: ev.isAlpha,
              );
            }
          : null,
    );
    service.attachBackgroundDexListener(dexProvider);
  }
}
