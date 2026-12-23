import 'package:audioplayers/audioplayers.dart';

/// Abstraction for sound effects so unit/widget tests can inject a silent mock.
abstract class BozoSoundBackend {
  Future<void> startCupShakeLoop();
  Future<void> ensureCupShakePlaying();
  Future<void> stopCupShakeLoop();
  Future<void> playCupSlam();
  Future<void> playDiceReveal();
  Future<void> playPenWrite();
  Future<void> playPenCross();
  Future<void> playEmbaixoChime();
  Future<void> playVictory();
  Future<void> playDefeat();
  void setEnabled(bool enabled);
  Future<void> dispose();
}

/// Plays bundled custom MP3 & WAV sound effects using `audioplayers`.
///
/// Uses `AndroidAudioFocus.none` and iOS `mixWithOthers` + `playAndRecord` so
/// activating Android's `SpeechRecognizer` microphone for "Embaixo!" never
/// steals audio focus or cancels the looping `dice_shaking.mp3` audio.
class BozoSoundService implements BozoSoundBackend {
  BozoSoundService({this.enabled = true});

  bool enabled;
  bool _isShakeLoopPlaying = false;
  bool _contextConfigured = false;

  final AudioPlayer _shakePlayer = AudioPlayer();
  final AudioPlayer _sfxPlayer = AudioPlayer();

  static final AudioContext _micFriendlyAudioContext = AudioContext(
    android: const AudioContextAndroid(
      isSpeakerphoneOn: false,
      stayAwake: false,
      contentType: AndroidContentType.sonification,
      usageType: AndroidUsageType.game,
      audioFocus: AndroidAudioFocus.none,
    ),
    iOS: AudioContextIOS(
      category: AVAudioSessionCategory.playAndRecord,
      options: const {
        AVAudioSessionOptions.defaultToSpeaker,
        AVAudioSessionOptions.mixWithOthers,
      },
    ),
  );

  Future<void> _ensureAudioContext() async {
    if (_contextConfigured) return;
    _contextConfigured = true;
    try {
      await _shakePlayer.setAudioContext(_micFriendlyAudioContext);
      await _sfxPlayer.setAudioContext(_micFriendlyAudioContext);
    } catch (_) {}
  }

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
      await _ensureAudioContext();
      await _shakePlayer.setReleaseMode(ReleaseMode.loop);
      await _shakePlayer.setVolume(0.92);
      await _shakePlayer.play(AssetSource('audio/dice_shaking.mp3'));
    } catch (_) {
      _isShakeLoopPlaying = false;
    }
  }

  @override
  Future<void> ensureCupShakePlaying() async {
    if (!enabled || !_isShakeLoopPlaying) return;
    try {
      if (_shakePlayer.state != PlayerState.playing) {
        await _ensureAudioContext();
        await _shakePlayer.setReleaseMode(ReleaseMode.loop);
        await _shakePlayer.setVolume(0.92);
        await _shakePlayer.play(AssetSource('audio/dice_shaking.mp3'));
      }
    } catch (_) {}
  }

  @override
  Future<void> stopCupShakeLoop() async {
    if (!_isShakeLoopPlaying) return;
    _isShakeLoopPlaying = false;
    try {
      await _shakePlayer.stop();
    } catch (_) {}
  }

  Future<void> _playOneShot(String asset, {double volume = 0.88}) async {
    if (!enabled) return;
    try {
      await _ensureAudioContext();
      await _sfxPlayer.stop();
      await _sfxPlayer.setReleaseMode(ReleaseMode.stop);
      await _sfxPlayer.setVolume(volume);
      await _sfxPlayer.play(AssetSource(asset));
    } catch (_) {}
  }

  @override
  Future<void> playCupSlam() =>
      _playOneShot('audio/end_dice_shake.mp3', volume: 0.95);

  @override
  Future<void> playDiceReveal() =>
      _playOneShot('audio/cup_lift.mp3', volume: 0.90);

  @override
  Future<void> playPenWrite() =>
      _playOneShot('audio/pen_write.wav', volume: 0.55);

  @override
  Future<void> playPenCross() =>
      _playOneShot('audio/pen_cross.wav', volume: 0.55);

  @override
  Future<void> playEmbaixoChime() =>
      _playOneShot('audio/embaixo_chime.wav', volume: 0.72);

  @override
  Future<void> playVictory() =>
      _playOneShot('audio/game_win.mp3', volume: 0.92);

  @override
  Future<void> playDefeat() =>
      _playOneShot('audio/game_fail.mp3', volume: 0.92);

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
  Future<void> ensureCupShakePlaying() async {}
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
  Future<void> playDefeat() async {}
  @override
  void setEnabled(bool enabled) {}
  @override
  Future<void> dispose() async {}
}
