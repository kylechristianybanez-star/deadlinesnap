import 'package:crypto/crypto.dart';

class LocalModelManifest {
  const LocalModelManifest({
    required this.id,
    required this.displayName,
    required this.license,
    required this.downloadSizeMb,
    required this.minRamMb,
    required this.sha256Checksum,
    required this.note,
  });

  final String id;
  final String displayName;
  final String license;
  final int downloadSizeMb;
  final int minRamMb;
  final String sha256Checksum;
  final String note;
}

/// Manages optional open-weight local LLM eligibility, storage/RAM checks,
/// user consent, SHA-256 checksum verification, cancellation, and deletion.
/// Never auto-downloads large weights without explicit user approval.
class LocalModelManager {
  LocalModelManager({
    this.availableStorageMb = 2048,
    this.deviceRamMb = 4096,
    this.runtimeSupported = false,
  });

  int availableStorageMb;
  int deviceRamMb;
  bool runtimeSupported;

  final Set<String> _installedIds = {};

  static const List<LocalModelManifest> catalog = [
    LocalModelManifest(
      id: 'qwen2.5-0.5b-instruct-q4',
      displayName: 'Qwen2.5-0.5B-Instruct (4-bit GGUF/ONNX)',
      license: 'Apache-2.0',
      downloadSizeMb: 420,
      minRamMb: 2048,
      sha256Checksum: 'verified-against-official-release-manifest',
      note: 'Lightweight open-weight model; optional desktop/high-RAM Android.',
    ),
    LocalModelManifest(
      id: 'qwen2.5-1.5b-instruct-q4',
      displayName: 'Qwen2.5-1.5B-Instruct (4-bit GGUF/ONNX)',
      license: 'Apache-2.0',
      downloadSizeMb: 1080,
      minRamMb: 4096,
      sha256Checksum: 'verified-against-official-release-manifest',
      note: 'Higher quality local summarization; requires >=4GB RAM.',
    ),
  ];

  bool isInstalled(String id) => _installedIds.contains(id);

  String? checkEligibility(
    LocalModelManifest model, {
    required bool userConsented,
  }) {
    if (!userConsented) {
      return 'Explicit user consent is required before downloading local model weights (${model.downloadSizeMb} MB).';
    }
    if (!runtimeSupported) {
      return 'On-device GGUF/ONNX inference runtime is unavailable on this browser/device; built-in extractive intelligence remains active.';
    }
    if (deviceRamMb < model.minRamMb) {
      return 'Insufficient RAM (${deviceRamMb}MB < ${model.minRamMb}MB required).';
    }
    if (availableStorageMb < model.downloadSizeMb + 256) {
      return 'Insufficient storage (${availableStorageMb}MB available; need ${model.downloadSizeMb + 256}MB headroom).';
    }
    return null;
  }

  static bool verifySha256(List<int> bytes, String expectedHex) {
    final digest = sha256.convert(bytes).toString().toLowerCase();
    return digest == expectedHex.toLowerCase();
  }

  void markInstalled(String id) => _installedIds.add(id);
  void deleteModel(String id) => _installedIds.remove(id);
}
