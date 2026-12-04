import 'dart:io';
import 'dart:typed_data';

import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';
import 'package:path_provider/path_provider.dart';

import 'ocr_adapter.dart';

OcrAdapter createOcrAdapterImpl() => _IoOcrAdapter();

class _IoOcrAdapter implements OcrAdapter {
  @override
  bool get isSupportedOnPlatform => Platform.isAndroid || Platform.isIOS;

  @override
  Future<OcrResult> extractTextFromBytes(
    Uint8List imageBytes, {
    String? filePath,
  }) async {
    if (!isSupportedOnPlatform) {
      return const OcrResult(
        ok: false,
        text: '',
        engineName: 'Desktop IO Fallback',
        errorMessage: 'On-device ML Kit OCR runs on Android/iOS. Paste or type text below.',
      );
    }

    File? tempFile;
    try {
      final String targetPath;
      if (filePath != null && File(filePath).existsSync()) {
        targetPath = filePath;
      } else {
        final dir = await getTemporaryDirectory();
        tempFile = File(
          '${dir.path}/ocr_${DateTime.now().microsecondsSinceEpoch}.jpg',
        );
        await tempFile.writeAsBytes(imageBytes, flush: true);
        targetPath = tempFile.path;
      }

      final recognizer = TextRecognizer(script: TextRecognitionScript.latin);
      try {
        final inputImage = InputImage.fromFilePath(targetPath);
        final recognized = await recognizer.processImage(inputImage);
        final txt = recognized.text.trim();
        if (txt.isEmpty) {
          return const OcrResult(
            ok: false,
            text: '',
            engineName: 'Google ML Kit (On-Device)',
            errorMessage: 'No clear text detected (blurry or low-contrast scan). Please edit manually.',
          );
        }
        return OcrResult(
          ok: true,
          text: txt,
          engineName: 'Google ML Kit (On-Device)',
        );
      } finally {
        await recognizer.close();
      }
    } catch (e) {
      return OcrResult(
        ok: false,
        text: '',
        engineName: 'Google ML Kit (On-Device)',
        errorMessage: 'OCR failed ($e). Use manual text input.',
      );
    } finally {
      if (tempFile != null && tempFile.existsSync()) {
        await tempFile.delete();
      }
    }
  }
}
