import 'package:audioplayers/audioplayers.dart';

/// Abstraction for sound effects so unit/widget tests can inject a silent mock.
abstract class BozoSoundBackend {
  Future<void> startCupShakeLoop();
  Future<void> stopCupShakeLoop();
  Future<void> playCupSlam();
  Future<void> playDiceReveal();
  Future<void> playPenWrite();
  Future<void> playPenCross();
  Future<void> playEmbaixoChime();
  Future<void> playVictory();
  void setEnabled(bool enabled);
  Future<void> dispose();
}

/// Plays bundled acoustic WAV files using `audioplayers`.
class BozoSoundService implements BozoSoundBackend {
  BozoSoundService({this.enabled = true});

  bool enabled;
  bool _isShakeLoopPlaying = false;

  final AudioPlayer _shakePlayer = AudioPlayer();
  final AudioPlayer _sfxPlayer = AudioPlayer();

  @override
  void setEnabled(bool enabled) {
    this.enabled = enabled;
    if (!enabled) {
      stopCupShakeLoop();
    }
  }

  @override
  Future<void> startCupShakeLoop() async {
    if (!enabled || _isShakeLoopPlaying) return;
    _isShakeLoopPlaying = true;
    try {
      await _shakePlayer.setReleaseMode(ReleaseMode.loop);
      await _shakePlayer.setVolume(0.9);
      await _shakePlayer.play(AssetSource('audio/cup_shake.wav'));
    } catch (_) {
      _isShakeLoopPlaying = false;
    }
  }

  @override
  Future<void> stopCupShakeLoop() async {
    if (!_isShakeLoopPlaying) return;
    _isShakeLoopPlaying = false;
    try {
      await _shakePlayer.stop();
    } catch (_) {}
  }

  Future<void> _playOneShot(String asset, {double volume = 0.85}) async {
    if (!enabled) return;
    try {
      await _sfxPlayer.stop();
      await _sfxPlayer.setReleaseMode(ReleaseMode.stop);
      await _sfxPlayer.setVolume(volume);
      await _sfxPlayer.play(AssetSource(asset));
    } catch (_) {}
  }

  @override
  Future<void> playCupSlam() => _playOneShot('audio/cup_slam.wav', volume: 0.95);

  @override
  Future<void> playDiceReveal() =>
      _playOneShot('audio/dice_reveal.wav', volume: 0.85);

  @override
  Future<void> playPenWrite() =>
      _playOneShot('audio/pen_write.wav', volume: 0.75);

  @override
  Future<void> playPenCross() =>
      _playOneShot('audio/pen_cross.wav', volume: 0.75);

  @override
  Future<void> playEmbaixoChime() =>
      _playOneShot('audio/embaixo_chime.wav', volume: 0.9);

  @override
  Future<void> playVictory() => _playOneShot('audio/victory.wav', volume: 0.9);

  @override
  Future<void> dispose() async {
    try {
      await _shakePlayer.dispose();
      await _sfxPlayer.dispose();
    } catch (_) {}
  }
}

/// Silent no-op sound implementation for automated tests.
class SilentSoundBackend implements BozoSoundBackend {
  @override
  Future<void> startCupShakeLoop() async {}
  @override
  Future<void> stopCupShakeLoop() async {}
  @override
  Future<void> playCupSlam() async {}
  @override
  Future<void> playDiceReveal() async {}
  @override
  Future<void> playPenWrite() async {}
  @override
  Future<void> playPenCross() async {}
  @override
  Future<void> playEmbaixoChime() async {}
  @override
  Future<void> playVictory() async {}
  @override
  void setEnabled(bool enabled) {}
  @override
  Future<void> dispose() async {}
}
