import 'dart:typed_data';

import 'ocr_adapter_stub.dart'
    if (dart.library.io) 'ocr_adapter_io.dart'
    if (dart.library.js_interop) 'ocr_adapter_web.dart';

class OcrResult {
  const OcrResult({
    required this.ok,
    required this.text,
    required this.engineName,
    this.errorMessage,
  });

  final bool ok;
  final String text;
  final String engineName;
  final String? errorMessage;
}

abstract class OcrAdapter {
  bool get isSupportedOnPlatform;
  Future<OcrResult> extractTextFromBytes(
    Uint8List imageBytes, {
    String? filePath,
  });
}

OcrAdapter createPlatformOcrAdapter() => createOcrAdapterImpl();
