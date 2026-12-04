import 'dart:js_interop';
import 'dart:typed_data';

import 'ocr_adapter.dart';

@JS('deadlinesnapRunWebOcr')
external JSPromise<JSString>? _runWebOcr(JSUint8Array bytes);

OcrAdapter createOcrAdapterImpl() => _WebOcrAdapter();

class _WebOcrAdapter implements OcrAdapter {
  @override
  bool get isSupportedOnPlatform => true;

  @override
  Future<OcrResult> extractTextFromBytes(
    Uint8List imageBytes, {
    String? filePath,
  }) async {
    try {
      final promise = _runWebOcr(imageBytes.toJS);
      if (promise == null) {
        return const OcrResult(
          ok: false,
          text: '',
          engineName: 'Web OCR Worker (Offline Fallback)',
          errorMessage: 'Local web OCR worker is not initialized yet. Type or paste extracted text manually.',
        );
      }
      final resultJs = await promise.toDart;
      final txt = resultJs.toDart.trim();
      if (txt.isEmpty) {
        return const OcrResult(
          ok: false,
          text: '',
          engineName: 'Tesseract WASM Worker',
          errorMessage: 'No legible text found. Please enter text manually.',
        );
      }
      return OcrResult(
        ok: true,
        text: txt,
        engineName: 'Tesseract WASM Worker (Local)',
      );
    } catch (e) {
      return OcrResult(
        ok: false,
        text: '',
        engineName: 'Web OCR Worker',
        errorMessage:
            'Web OCR unavailable offline or unsupported in this browser ($e). Enter text manually.',
      );
    }
  }
}
