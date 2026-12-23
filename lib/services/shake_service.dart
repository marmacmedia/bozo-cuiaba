import 'dart:async';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:sensors_plus/sensors_plus.dart';

/// Listens to the phone's accelerometer so the player can:
/// 1. Physically shake the device like a Bozó cup (`onShakeStart` / `onShakeEnd`),
///    gated by [canShake] (which enforces the 10s post-slam cooldown against
///    accidental shakes).
/// 2. Flick/lift the device upward when the cup is slammed on the table (`onLiftGesture`).
///
/// Safely no-ops on platforms without accelerometer sensors.
class PhoneShakeDetector {
  StreamSubscription<UserAccelerometerEvent>? _subscription;
  Timer? _stopTimer;
  bool _isShaking = false;
  DateTime _lastPeak = DateTime.fromMillisecondsSinceEpoch(0);
  DateTime _lastShakeEndedAt = DateTime.fromMillisecondsSinceEpoch(0);
  DateTime _lastLiftAt = DateTime.fromMillisecondsSinceEpoch(0);

  static const double _shakeThreshold = 13.5; // m/s² net acceleration
  static const double _liftVerticalThreshold = 8.2; // m/s² upward/forward lift flick

  void start({
    required bool Function() canShake,
    required VoidCallback onShakeStart,
    required VoidCallback onShakeEnd,
    required bool Function() canLiftCup,
    required VoidCallback onLiftGesture,
  }) {
    stop();
    if (kIsWeb) return;

    try {
      _subscription = userAccelerometerEventStream().listen(
        (event) {
          final now = DateTime.now();
          final magnitude =
              sqrt(event.x * event.x + event.y * event.y + event.z * event.z);

          // 1. When cup is upside-down on the table, detect a clean upward lift flick
          //    after a short cooldown following the shake/slam so it never misfires.
          if (!_isShaking && canLiftCup()) {
            final sinceShakeEnd = now.difference(_lastShakeEndedAt);
            final sinceLastLift = now.difference(_lastLiftAt);
            final isUpwardLift =
                event.y >= _liftVerticalThreshold || event.z >= _liftVerticalThreshold;
            if (isUpwardLift &&
                sinceShakeEnd > const Duration(milliseconds: 750) &&
                sinceLastLift > const Duration(milliseconds: 900)) {
              _lastLiftAt = now;
              onLiftGesture();
              return;
            }
          }

          // 2. Vigorous shaking gesture to rattle the cup (respecting 10s post-slam guard!)
          if (magnitude >= _shakeThreshold) {
            if (!_isShaking) {
              if (!canShake()) return;
              if (now.difference(_lastPeak) > const Duration(milliseconds: 220)) {
                _isShaking = true;
                onShakeStart();
              }
            }
            if (_isShaking) {
              _lastPeak = now;
              _stopTimer?.cancel();
              _stopTimer = Timer(const Duration(milliseconds: 520), () {
                if (_isShaking) {
                  _isShaking = false;
                  _lastShakeEndedAt = DateTime.now();
                  onShakeEnd();
                }
              });
            }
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
