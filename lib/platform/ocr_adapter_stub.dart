import 'dart:typed_data';

import 'ocr_adapter.dart';

OcrAdapter createOcrAdapterImpl() => _StubOcrAdapter();

class _StubOcrAdapter implements OcrAdapter {
  @override
  bool get isSupportedOnPlatform => false;

  @override
  Future<OcrResult> extractTextFromBytes(
    Uint8List imageBytes, {
    String? filePath,
  }) async => const OcrResult(
    ok: false,
    text: '',
    engineName: 'Unsupported',
    errorMessage: 'OCR unavailable on this target; enter text manually.',
  );
}
