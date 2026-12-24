import 'dart:async';
import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/foundation.dart';
import 'package:universal_io/io.dart';

/// Abstraction over platform connectivity checks for deterministic testing.
abstract class NetworkConnectivityMonitor {
  Future<bool> isOnWifiOrEthernet();
  Stream<bool> get onWifiOrEthernetChanged;
  void dispose();
}

/// Default `connectivity_plus` implementation.
///
/// Desktop platforms (Windows/Linux/macOS) treat Ethernet and Wi-Fi as unmetered.
class ConnectivityPlusMonitor implements NetworkConnectivityMonitor {
  final Connectivity _connectivity;
  final StreamController<bool> _controller = StreamController<bool>.broadcast();
  StreamSubscription<List<ConnectivityResult>>? _sub;

  ConnectivityPlusMonitor({Connectivity? connectivity})
      : _connectivity = connectivity ?? Connectivity() {
    if (!kIsWeb) {
      _sub = _connectivity.onConnectivityChanged.listen(
        (results) => _controller.add(_hasUnmetered(results)),
        onError: (_) {},
      );
    }
  }

  static bool _hasUnmetered(List<ConnectivityResult> results) {
    if (results.contains(ConnectivityResult.wifi) ||
        results.contains(ConnectivityResult.ethernet)) {
      return true;
    }
    if (!kIsWeb && (Platform.isWindows || Platform.isLinux || Platform.isMacOS)) {
      // Desktop machines without explicit cellular interfaces are considered unmetered.
      return !results.contains(ConnectivityResult.mobile);
    }
    return false;
  }

  @override
  Future<bool> isOnWifiOrEthernet() async {
    if (kIsWeb) return true;
    try {
      final results = await _connectivity.checkConnectivity();
      return _hasUnmetered(results);
    } catch (_) {
      return true;
    }
  }

  @override
  Stream<bool> get onWifiOrEthernetChanged => _controller.stream;

  @override
  void dispose() {
    _sub?.cancel();
    _controller.close();
  }
}
