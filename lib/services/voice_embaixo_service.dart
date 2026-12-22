import 'package:flutter/foundation.dart';
import 'package:speech_to_text/speech_to_text.dart';

import '../engine/bozo_rules.dart';

/// Abstraction for "Embaixo!" voice detection so tests can simulate spoken words.
abstract class VoiceEmbaixoBackend {
  bool get isListening;
  bool get isAvailable;
  String? get lastHeardWords;

  Future<bool> startListening({
    required bool strictMatch,
    required void Function(String heardWords) onEmbaixoHeard,
    void Function(String partialWords)? onPartialWords,
    void Function(bool listening)? onListeningChanged,
  });

  Future<void> stopListening();
  Future<void> dispose();
}

/// Uses `speech_to_text` in Portuguese (`pt_BR`) to listen for "Embaixo!"
/// while the player is shaking the cup or before lifting it.
class VoiceEmbaixoService implements VoiceEmbaixoBackend {
  final SpeechToText _speech = SpeechToText();

  bool _initialized = false;
  bool _available = false;
  bool _listening = false;
  bool _triggeredThisSession = false;
  String? _lastHeardWords;

  @override
  bool get isListening => _listening;

  @override
  bool get isAvailable => _available;

  @override
  String? get lastHeardWords => _lastHeardWords;

  Future<bool> _ensureInitialized(
    void Function(bool listening)? onListeningChanged,
  ) async {
    if (_initialized) return _available;
    _initialized = true;
    try {
      _available = await _speech.initialize(
        onStatus: (status) {
          final active = status == 'listening';
          _listening = active;
          onListeningChanged?.call(active);
        },
        onError: (error) {
          _listening = false;
          onListeningChanged?.call(false);
          debugPrint('VoiceEmbaixoService error: ${error.errorMsg}');
        },
      );
    } catch (e) {
      _available = false;
      debugPrint('VoiceEmbaixoService init failed: $e');
    }
    return _available;
  }

  @override
  Future<bool> startListening({
    required bool strictMatch,
    required void Function(String heardWords) onEmbaixoHeard,
    void Function(String partialWords)? onPartialWords,
    void Function(bool listening)? onListeningChanged,
  }) async {
    _triggeredThisSession = false;
    _lastHeardWords = null;

    final ok = await _ensureInitialized(onListeningChanged);
    if (!ok) return false;

    try {
      if (_speech.isListening) {
        await _speech.stop();
      }
      _listening = true;
      onListeningChanged?.call(true);

      await _speech.listen(
        listenOptions: SpeechListenOptions(
          localeId: 'pt_BR',
          listenMode: ListenMode.dictation,
          partialResults: true,
          cancelOnError: false,
          listenFor: const Duration(seconds: 12),
          pauseFor: const Duration(seconds: 4),
        ),
        onResult: (result) {
          final words = result.recognizedWords.trim();
          if (words.isEmpty) return;
          _lastHeardWords = words;
          onPartialWords?.call(words);

          if (!_triggeredThisSession &&
              BozoRules.matchesEmbaixoPhrase(words, strict: strictMatch)) {
            _triggeredThisSession = true;
            onEmbaixoHeard(words);
          }
        },
      );
      return true;
    } catch (e) {
      _listening = false;
      onListeningChanged?.call(false);
      debugPrint('VoiceEmbaixoService listen failed: $e');
      return false;
    }
  }

  @override
  Future<void> stopListening() async {
    if (!_listening && !_speech.isListening) return;
    _listening = false;
    try {
      await _speech.stop();
    } catch (_) {}
  }

  @override
  Future<void> dispose() async {
    await stopListening();
  }
}

/// No-op voice backend for automated widget tests.
class NoopVoiceEmbaixoBackend implements VoiceEmbaixoBackend {
  @override
  bool get isListening => false;

  @override
  bool get isAvailable => false;

  @override
  String? get lastHeardWords => null;

  @override
  Future<bool> startListening({
    required bool strictMatch,
    required void Function(String heardWords) onEmbaixoHeard,
    void Function(String partialWords)? onPartialWords,
    void Function(bool listening)? onListeningChanged,
  }) async =>
      false;

  @override
  Future<void> stopListening() async {}

  @override
  Future<void> dispose() async {}
}
