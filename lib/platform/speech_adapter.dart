import 'package:flutter_tts/flutter_tts.dart';
import 'package:speech_to_text/speech_to_text.dart';

/// Consent-gated Speech-to-Text (#6) and Text-to-Speech (#8) adapter
/// with clean Stop control and manual typing fallback.
class SpeechAdapter {
  final SpeechToText _stt = SpeechToText();
  final FlutterTts _tts = FlutterTts();

  bool _sttInitialized = false;
  bool get isListening => _stt.isListening;

  Future<bool> initSpeech() async {
    if (_sttInitialized) return true;
    try {
      _sttInitialized = await _stt.initialize();
      return _sttInitialized;
    } catch (_) {
      return false;
    }
  }

  Future<void> startListening({
    required void Function(String text, bool finalResult) onResult,
  }) async {
    final ready = await initSpeech();
    if (!ready) {
      throw StateError(
        'Speech recognition unavailable on this device/browser. Use typing fallback.',
      );
    }
    await _stt.listen(
      onResult: (res) => onResult(res.recognizedWords, res.finalResult),
      listenOptions: SpeechListenOptions(listenMode: ListenMode.confirmation),
    );
  }

  Future<void> stopListening() async {
    try {
      await _stt.stop();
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
