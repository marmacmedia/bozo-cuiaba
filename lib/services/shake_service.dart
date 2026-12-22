import 'dart:async';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:sensors_plus/sensors_plus.dart';

/// Listens to the phone's accelerometer to let the player physically shake
/// the device like a Bozó cup. Safely no-ops on platforms without sensors.
class PhoneShakeDetector {
  StreamSubscription<UserAccelerometerEvent>? _subscription;
  Timer? _stopTimer;
  bool _isShaking = false;
  DateTime _lastPeak = DateTime.fromMillisecondsSinceEpoch(0);

  static const double _shakeThreshold = 13.5; // m/s² net acceleration

  void start({
    required VoidCallback onShakeStart,
    required VoidCallback onShakeEnd,
  }) {
    stop();
    if (kIsWeb) return; // Accelerometer requires explicit iOS Safari prompt on web

    try {
      _subscription = userAccelerometerEventStream().listen(
        (event) {
          final magnitude =
              sqrt(event.x * event.x + event.y * event.y + event.z * event.z);
          if (magnitude >= _shakeThreshold) {
            final now = DateTime.now();
            if (!_isShaking &&
                now.difference(_lastPeak) > const Duration(milliseconds: 220)) {
              _isShaking = true;
              onShakeStart();
            }
            _lastPeak = now;
            _stopTimer?.cancel();
            _stopTimer = Timer(const Duration(milliseconds: 520), () {
              if (_isShaking) {
                _isShaking = false;
                onShakeEnd();
              }
            });
          }
        },
        onError: (_) {
          // Silently ignore on emulators/desktop without accelerometer
        },
      );
    } catch (_) {}
  }

  void stop() {
    _stopTimer?.cancel();
    _stopTimer = null;
    _subscription?.cancel();
    _subscription = null;
    _isShaking = false;
  }
}
