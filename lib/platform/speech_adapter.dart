import 'package:flutter_tts/flutter_tts.dart';
import 'package:speech_to_text/speech_to_text.dart';

/// Consent-gated Speech-to-Text (#6) and Text-to-Speech (#8) adapter
/// with live status/error reporting, Stop control, and manual typing fallback.
class SpeechAdapter {
  final SpeechToText _stt = SpeechToText();
  final FlutterTts _tts = FlutterTts();

  bool _sttInitialized = false;
  void Function(String status)? _onStatus;
  void Function(String friendlyError, String rawError)? _onError;

  bool get isListening => _stt.isListening;

  static String formatFriendlyError(String rawError) {
    final lower = rawError.toLowerCase();
    if (lower.contains('not-allowed') ||
        lower.contains('service-not-allowed') ||
        lower.contains('permission')) {
      return 'Microphone permission is blocked. Allow mic access in your browser/device settings and retry.';
    }
    if (lower.contains('no-speech') || lower.contains('donenoresult')) {
      return 'No speech detected. Speak clearly closer to the mic and try again.';
    }
    if (lower.contains('audio-capture')) {
      return 'No working microphone detected on this device.';
    }
    if (lower.contains('network')) {
      return 'Speech service requires an active connection on this browser/OS. You can type below anytime.';
    }
    if (lower.contains('not supported') || lower.contains('speech_not_supported')) {
      return 'Web Speech recognition is not supported in this browser. Try Chrome/Edge or Android app, or type below.';
    }
    return 'Speech input issue ($rawError). You can retry or type below.';
  }

  Future<bool> initSpeech() async {
    if (_sttInitialized) return true;
    try {
      _sttInitialized = await _stt.initialize(
        onStatus: (status) => _onStatus?.call(status),
        onError: (err) {
          final raw = err.errorMsg;
          _onError?.call(formatFriendlyError(raw), raw);
        },
      );
      return _sttInitialized;
    } catch (_) {
      return false;
    }
  }

  Future<void> startListening({
    required void Function(String text, bool finalResult) onResult,
    void Function(String status)? onStatus,
    void Function(String friendlyError, String rawError)? onError,
    void Function(double level)? onSoundLevelChange,
    String? localeId,
  }) async {
    _onStatus = onStatus;
    _onError = onError;

    final ready = await initSpeech();
    if (!ready) {
      final msg = formatFriendlyError('speech_not_supported');
      _onError?.call(msg, 'speech_not_supported');
      throw StateError(msg);
    }

    await _stt.listen(
      onResult: (res) => onResult(res.recognizedWords, res.finalResult),
      onSoundLevelChange: onSoundLevelChange,
      listenOptions: SpeechListenOptions(
        listenMode: ListenMode.dictation,
        partialResults: true,
        cancelOnError: false,
        autoPunctuation: true,
        localeId: localeId,
        pauseFor: const Duration(seconds: 4),
        listenFor: const Duration(seconds: 60),
      ),
    );
  }

  Future<void> stopListening() async {
    try {
      await _stt.stop();
    } catch (_) {}
  }

  Future<void> cancelListening() async {
    try {
      await _stt.cancel();
    } catch (_) {}
  }

  Future<void> speak(String text) async {
    try {
      await _tts.setLanguage('en-US');
      await _tts.speak(text);
    } catch (_) {}
  }

  Future<void> stopSpeaking() async {
    try {
      await _tts.stop();
    } catch (_) {}
  }
}
