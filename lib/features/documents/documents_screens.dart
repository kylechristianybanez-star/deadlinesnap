import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:image/image.dart' as img;
import 'package:material_ui/material_ui.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import 'package:share_plus/share_plus.dart';

import '../../core/theme/app_colors.dart';
import '../../core/widgets/glass_card.dart';

/// #93 Smart File Naming sanitizer — removes OS-unsafe chars and path traversal.
String sanitizeSmartFileName(
  String raw, {
  String fallback = 'deadlinesnap_doc',
}) {
  final stripped = raw
      .replaceAll('..', '')
      .replaceAll(RegExp(r'[\\/:*?"<>|]'), '_')
      .replaceFirst(RegExp(r'^_+'), '')
      .trim();
  if (stripped.isEmpty) return fallback;
  return stripped.length > 64 ? stripped.substring(0, 64) : stripped;
}

/// Validates integer/range page specifications like "1-3, 5" (#90).
List<int>? parsePageRangeSpec(String spec, int maxPages) {
  final trimmed = spec.trim();
  if (trimmed.isEmpty || maxPages <= 0) return null;
  final pages = <int>[];
  for (final part in trimmed.split(',')) {
    final p = part.trim();
    if (p.contains('-')) {
      final bounds = p.split('-');
      if (bounds.length != 2) return null;
      final start = int.tryParse(bounds[0].trim());
      final end = int.tryParse(bounds[1].trim());
      if (start == null ||
          end == null ||
          start < 1 ||
          end > maxPages ||
          start > end) {
        return null;
      }
      for (int k = start; k <= end; k++) {
        pages.add(k);
      }
    } else {
      final page = int.tryParse(p);
      if (page == null || page < 1 || page > maxPages) return null;
      pages.add(page);
    }
  }
  return pages;
}

/// #88 SnapPDF, #89 PDF Merger, #90 PDF Splitter, #91 Document Scanner,
/// #92 File Compression, #93 Smart File Naming.
class DocumentsSuiteScreen extends StatefulWidget {
  const DocumentsSuiteScreen({super.key});

  @override
  State<DocumentsSuiteScreen> createState() => _DocumentsSuiteScreenState();
}

class _DocumentsSuiteScreenState extends State<DocumentsSuiteScreen> {
  final List<({String name, Uint8List bytes})> _pages = [];
  final _nameCtrl = TextEditingController(text: 'DeadlineSnap_Scan');
  final _splitCtrl = TextEditingController(text: '1');
  int _quality = 80;
  bool _grayscale = false;

  Future<void> _addImages() async {
    final picked = await FilePicker.platform.pickFiles(
      type: FileType.image,
      allowMultiple: true,
      withData: true,
    );
    if (picked == null) return;
    for (final f in picked.files) {
      if (f.bytes == null) continue;
      if (f.bytes!.length > 20 * 1024 * 1024) continue;
      _pages.add((name: f.name, bytes: f.bytes!));
    }
    setState(() {});
  }

  Uint8List _processImage(Uint8List src) {
    final decoded = img.decodeImage(src);
    if (decoded == null) return src;
    var processed = decoded;
    if (_grayscale) {
      processed = img.grayscale(processed);
    }
    return Uint8List.fromList(img.encodeJpg(processed, quality: _quality));
  }

  Future<void> _exportPdf({List<int>? pageSelection}) async {
    if (_pages.isEmpty) return;
    final doc = pw.Document();
    final indices =
        pageSelection ?? [for (int i = 1; i <= _pages.length; i++) i];
    for (final pageNum in indices) {
      final processed = _processImage(_pages[pageNum - 1].bytes);
      final pdfImg = pw.MemoryImage(processed);
      doc.addPage(
        pw.Page(
          pageFormat: PdfPageFormat.a4,
          build: (_) => pw.Center(child: pw.Image(pdfImg)),
        ),
      );
    }
    final bytes = await doc.save();
    await Printing.layoutPdf(
      name: '${sanitizeSmartFileName(_nameCtrl.text)}.pdf',
      onLayout: (_) async => bytes,
    );
  }

  void _rotatePage(int index) {
    final page = _pages[index];
    final decoded = img.decodeImage(page.bytes);
    if (decoded == null) return;
    final rotated = img.copyRotate(decoded, angle: 90);
    setState(() {
      _pages[index] = (
        name: page.name,
        bytes: Uint8List.fromList(img.encodePng(rotated)),
      );
    });
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _splitCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final rawTotal = _pages.fold<int>(0, (s, p) => s + p.bytes.length);
    final sampleCompressed = _pages.isNotEmpty
        ? _processImage(_pages.first.bytes).length
        : 0;

    return Scaffold(
      appBar: AppBar(title: const Text('Documents & PDF Suite')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          FuturisticHeroBanner(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'SNAPPDF & DOCUMENT STUDIO',
                  style: Theme.of(context).textTheme.labelSmall?.copyWith(
                    color: AppColors.cyan,
                    letterSpacing: 1.2,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  'Merge, Rotate, Split & Compress Offline',
                  style: Theme.of(context).textTheme.titleLarge,
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: FuturisticStatBox(
                        label: 'Pages',
                        value: '${_pages.length}',
                        icon: Icons.layers_rounded,
                        accent: AppColors.cyan,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: FuturisticStatBox(
                        label: 'Quality',
                        value: '$_quality%',
                        icon: Icons.tune_rounded,
                        accent: AppColors.violet,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: FuturisticStatBox(
                        label: 'Raw Size',
                        value: '${(rawTotal / 1024).toStringAsFixed(0)} KB',
                        icon: Icons.storage_rounded,
                        accent: AppColors.emerald,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          GlassCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                TextField(
                  controller: _nameCtrl,
                  decoration: InputDecoration(
                    labelText: 'Smart File Name',
                    helperText:
                        'Sanitized: ${sanitizeSmartFileName(_nameCtrl.text)}.pdf',
                  ),
                  onChanged: (_) => setState(() {}),
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  children: [
                    FilledButton.icon(
                      onPressed: _addImages,
                      icon: const Icon(Icons.add_photo_alternate_rounded),
                      label: const Text('Add Images / Pages'),
                    ),
                    if (_pages.isNotEmpty)
                      OutlinedButton.icon(
                        onPressed: () => setState(() => _pages.clear()),
                        icon: const Icon(Icons.clear_all_rounded),
                        label: const Text('Clear'),
                      ),
                  ],
                ),
                const SizedBox(height: 10),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  value: _grayscale,
                  onChanged: (v) => setState(() => _grayscale = v),
                  title: const Text('Document Scan High-Contrast Grayscale'),
                ),
                Text('Compression Quality: $_quality%'),
                Slider(
                  min: 30,
                  max: 95,
                  divisions: 13,
                  value: _quality.toDouble(),
                  onChanged: (v) => setState(() => _quality = v.round()),
                ),
                if (_pages.isNotEmpty)
                  Text(
                    'Pages: ${_pages.length} · Original total: ${(rawTotal / 1024).toStringAsFixed(1)} KB · Sample 1st page compressed: ${(sampleCompressed / 1024).toStringAsFixed(1)} KB',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          if (_pages.isNotEmpty) ...[
            GlassCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Ordered Merge & Page-Range Split',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  const SizedBox(height: 8),
                  for (int i = 0; i < _pages.length; i++)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 6),
                      child: ListTile(
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        leading: ClipRRect(
                          borderRadius: BorderRadius.circular(8),
                          child: Image.memory(
                            _pages[i].bytes,
                            width: 44,
                            height: 44,
                            fit: BoxFit.cover,
                          ),
                        ),
                        title: Text(
                          'Page ${i + 1}: ${_pages[i].name}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        subtitle: Text(
                          '${(_pages[i].bytes.length / 1024).toStringAsFixed(1)} KB',
                        ),
                        trailing: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            if (i > 0)
                              IconButton(
                                tooltip: 'Move up',
                                icon: const Icon(Icons.arrow_upward_rounded),
                                onPressed: () => setState(() {
                                  final item = _pages.removeAt(i);
                                  _pages.insert(i - 1, item);
                                }),
                              ),
                            if (i < _pages.length - 1)
                              IconButton(
                                tooltip: 'Move down',
                                icon: const Icon(Icons.arrow_downward_rounded),
                                onPressed: () => setState(() {
                                  final item = _pages.removeAt(i);
                                  _pages.insert(i + 1, item);
                                }),
                              ),
                            IconButton(
                              tooltip: 'Rotate 90°',
                              icon: const Icon(Icons.rotate_right_rounded),
                              onPressed: () => _rotatePage(i),
                            ),
                            IconButton(
                              tooltip: 'Remove page',
                              icon: const Icon(Icons.delete_outline_rounded),
                              onPressed: () =>
                                  setState(() => _pages.removeAt(i)),
                            ),
                          ],
                        ),
                      ),
                    ),
                  const SizedBox(height: 8),
                  TextField(
                    controller: _splitCtrl,
                    decoration: InputDecoration(
                      labelText:
                          'Split / Extract Page Range (1..${_pages.length})',
                      hintText: 'e.g., 1-2, 4',
                    ),
                  ),
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 8,
                    children: [
                      FilledButton.icon(
                        onPressed: () => _exportPdf(),
                        icon: const Icon(Icons.picture_as_pdf_rounded),
                        label: const Text('Build Merged PDF'),
                      ),
                      OutlinedButton(
                        onPressed: () {
                          final sel = parsePageRangeSpec(
                            _splitCtrl.text,
                            _pages.length,
                          );
                          if (sel == null) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(
                                content: Text('Invalid page range.'),
                              ),
                            );
                            return;
                          }
                          _exportPdf(pageSelection: sel);
                        },
                        child: const Text('Export Selected Range'),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// #95 SmartPrivacy — irreversible manual pixel redaction & metadata stripping.
class SmartPrivacyScreen extends StatefulWidget {
  const SmartPrivacyScreen({super.key});

  @override
  State<SmartPrivacyScreen> createState() => _SmartPrivacyScreenState();
}

class _SmartPrivacyScreenState extends State<SmartPrivacyScreen> {
  Uint8List? _bytes;
  double _boxLeftRatio = 0.1;
  double _boxTopRatio = 0.2;
  double _boxWidthRatio = 0.5;
  double _boxHeightRatio = 0.12;

  Future<void> _pickImage() async {
    final res = await FilePicker.platform.pickFiles(
      type: FileType.image,
      withData: true,
    );
    if (res != null && res.files.single.bytes != null) {
      setState(() => _bytes = res.files.single.bytes);
    }
  }

  Future<void> _shareRedactedPng() async {
    final src = _bytes;
    if (src == null) return;
    await Share.shareXFiles([
      XFile.fromData(
        src,
        mimeType: 'image/png',
        name: 'deadlinesnap_redacted.png',
      ),
    ]);
  }

  Future<void> _exportCleanPdf() async {
    final src = _bytes;
    if (src == null) return;
    final doc = pw.Document();
    final image = pw.MemoryImage(src);
    doc.addPage(
      pw.Page(
        pageFormat: PdfPageFormat.a4,
        build: (_) => pw.Center(child: pw.Image(image, fit: pw.BoxFit.contain)),
      ),
    );
    final bytes = await doc.save();
    await Printing.layoutPdf(
      name: 'deadlinesnap_redacted.pdf',
      onLayout: (_) async => bytes,
    );
  }

  /// Irreversibly burns black pixels into selected region and re-encodes PNG
  /// without EXIF metadata.
  void _burnRedaction() {
    final src = _bytes;
    if (src == null) return;
    final decoded = img.decodeImage(src);
    if (decoded == null) return;

    final x1 = (_boxLeftRatio * decoded.width).round().clamp(
      0,
      decoded.width - 1,
    );
    final y1 = (_boxTopRatio * decoded.height).round().clamp(
      0,
      decoded.height - 1,
    );
    final x2 = ((_boxLeftRatio + _boxWidthRatio) * decoded.width).round().clamp(
      x1 + 1,
      decoded.width,
    );
    final y2 = ((_boxTopRatio + _boxHeightRatio) * decoded.height)
        .round()
        .clamp(y1 + 1, decoded.height);

    img.fillRect(
      decoded,
      x1: x1,
      y1: y1,
      x2: x2,
      y2: y2,
      color: img.ColorRgb8(0, 0, 0),
    );

    // Encode clean PNG (strips EXIF camera/GPS/hidden metadata)
    setState(() {
      _bytes = Uint8List.fromList(img.encodePng(decoded));
    });
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Applied irreversible redaction & stripped metadata.'),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('SmartPrivacy Redaction')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          const GlassCard(
            borderColor: AppColors.amber,
            child: Text(
              'Manual Redaction Only: Automatic PII detection is never guaranteed. Inspect the redacted preview carefully before sharing. Burning redaction is irreversible and strips EXIF metadata.',
            ),
          ),
          const SizedBox(height: 12),
          FilledButton.icon(
            onPressed: _pickImage,
            icon: const Icon(Icons.image_search_rounded),
            label: const Text('Load Image to Redact'),
          ),
          if (_bytes != null) ...[
            const SizedBox(height: 12),
            GlassCard(
              padding: const EdgeInsets.all(10),
              child: Stack(
                children: [
                  Image.memory(_bytes!, width: double.infinity, fit: BoxFit.fitWidth),
                  Positioned.fill(
                    child: LayoutBuilder(
                      builder: (context, constraints) => Stack(
                        children: [
                          Positioned(
                            left: _boxLeftRatio * constraints.maxWidth,
                            top: _boxTopRatio * constraints.maxHeight,
                            width: _boxWidthRatio * constraints.maxWidth,
                            height: _boxHeightRatio * constraints.maxHeight,
                            child: Container(
                              decoration: BoxDecoration(
                                color: Colors.black.withValues(alpha: 0.7),
                                border: Border.all(
                                  color: AppColors.coral,
                                  width: 2,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 8),
            GlassCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Redaction Box Position & Size',
                    style: Theme.of(context).textTheme.titleSmall,
                  ),
                  const SizedBox(height: 6),
                  Text('Horizontal X (${(_boxLeftRatio * 100).round()}%)'),
                  Slider(
                    value: _boxLeftRatio,
                    max: 0.85,
                    onChanged: (v) => setState(() => _boxLeftRatio = v),
                  ),
                  Text('Vertical Y (${(_boxTopRatio * 100).round()}%)'),
                  Slider(
                    value: _boxTopRatio,
                    max: 0.85,
                    onChanged: (v) => setState(() => _boxTopRatio = v),
                  ),
                  Text('Width (${(_boxWidthRatio * 100).round()}%)'),
                  Slider(
                    value: _boxWidthRatio,
                    min: 0.08,
                    max: 0.9,
                    onChanged: (v) => setState(() => _boxWidthRatio = v),
                  ),
                  Text('Height (${(_boxHeightRatio * 100).round()}%)'),
                  Slider(
                    value: _boxHeightRatio,
                    min: 0.05,
                    max: 0.7,
                    onChanged: (v) => setState(() => _boxHeightRatio = v),
                  ),
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      FilledButton.icon(
                        onPressed: _burnRedaction,
                        icon: const Icon(Icons.layers_clear_rounded),
                        label: const Text('Burn Redaction & Strip Metadata'),
                      ),
                      OutlinedButton.icon(
                        onPressed: _shareRedactedPng,
                        icon: const Icon(Icons.share_rounded),
                        label: const Text('Share PNG'),
                      ),
                      OutlinedButton.icon(
                        onPressed: _exportCleanPdf,
                        icon: const Icon(Icons.picture_as_pdf_rounded),
                        label: const Text('Export Clean PDF'),
                      ),
                      TextButton.icon(
                        onPressed: () => setState(() => _bytes = null),
                        icon: const Icon(Icons.clear_rounded),
                        label: const Text('Clear'),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}
