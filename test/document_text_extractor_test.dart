import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:deadlinesnap/domain/ai/ai_engine.dart';
import 'package:deadlinesnap/services/documents/document_text_extractor.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pdf/widgets.dart' as pw;

import 'test_helpers.dart';

Uint8List _buildMinimalZip(Map<String, String> entries) {
  final archive = Archive();
  for (final e in entries.entries) {
    final data = utf8.encode(e.value);
    archive.addFile(ArchiveFile(e.key, data.length, data));
  }
  return Uint8List.fromList(ZipEncoder().encode(archive));
}

Uint8List _buildFlateToUnicodePdf() {
  const cmap = '''
/CIDInit /ProcSet findresource begin
12 dict begin
begincmap
/CIDSystemInfo << /Registry (Adobe) /Ordering (UCS) /Supplement 0 >> def
/CMapName /Adobe-Identity-UCS def
/CMapType 2 def
1 begincodespacerange
<0001> <00FF>
endcodespacerange
2 beginbfchar
<0001> <0049>
<0002> <0054>
endbfchar
1 beginbfrange
<0003> <0006> <0033>
endbfrange
endcmap
CMapName currentdict /CMap defineresource pop
end
end
''';
  const content = 'BT /F1 12 Tf 72 720 Td [<00010002> -250 <0003000400050006>] TJ ( Study Guide Notes) Tj ET';

  final cmapCompressed = const ZLibEncoder().encode(utf8.encode(cmap));
  final contentCompressed = const ZLibEncoder().encode(utf8.encode(content));

  final buf = BytesBuilder();
  void writeAscii(String s) => buf.add(latin1.encode(s));

  writeAscii('%PDF-1.4\n');
  writeAscii('1 0 obj << /Type /Catalog /Pages 2 0 R >> endobj\n');
  writeAscii('2 0 obj << /Type /Pages /Kids [3 0 R] /Count 1 >> endobj\n');
  writeAscii(
    '3 0 obj << /Type /Page /Parent 2 0 R /Resources << /Font << /F1 4 0 R >> >> /Contents 6 0 R >> endobj\n',
  );
  writeAscii(
    '4 0 obj << /Type /Font /Subtype /Type0 /ToUnicode 5 0 R >> endobj\n',
  );
  writeAscii('5 0 obj << /Length ${cmapCompressed.length} /Filter /FlateDecode >> stream\n');
  buf.add(cmapCompressed);
  writeAscii('\nendstream endobj\n');
  writeAscii('6 0 obj << /Length ${contentCompressed.length} /Filter /FlateDecode >> stream\n');
  buf.add(contentCompressed);
  writeAscii('\nendstream endobj\n%%EOF\n');

  return buf.toBytes();
}

void main() {
  group('DocumentTextExtractor', () {
    test('extracts TXT and MD files stripping UTF-8 BOM', () {
      final raw = utf8.encode('\uFEFFNetworking OSI Model notes\nLayer 7 is Application.');
      final res = DocumentTextExtractor.extract(
        fileName: 'IT315_Mod-1.md',
        bytes: Uint8List.fromList(raw),
      );
      expect(res.ok, isTrue);
      expect(res.sourceFormat, 'MD');
      expect(res.text, contains('Networking OSI Model notes'));
      expect(res.text.startsWith('\uFEFF'), isFalse);
      expect(
        DocumentTextExtractor.suggestedTitleFromFileName('IT315_Mod-1.md'),
        'IT315 Mod 1',
      );
    });

    test('extracts paragraphs from DOCX zip word/document.xml', () {
      final bytes = _buildMinimalZip({
        'word/document.xml': '''<?xml version="1.0" encoding="UTF-8"?>
<w:document xmlns:w="http://schemas.openxmlformats.org/wordprocessingml/2006/main">
  <w:body>
    <w:p><w:r><w:t>Database Normalization</w:t></w:r></w:p>
    <w:p><w:r><w:t>First Normal Form eliminates repeating groups.</w:t></w:r></w:p>
  </w:body>
</w:document>''',
      });
      final res = DocumentTextExtractor.extract(
        fileName: 'db_lecture.docx',
        bytes: bytes,
      );
      expect(res.ok, isTrue);
      expect(res.sourceFormat, 'DOCX');
      expect(res.text, contains('Database Normalization'));
      expect(res.text, contains('First Normal Form eliminates repeating groups.'));
    });

    test('extracts ordered slides from PPTX zip archive', () {
      final bytes = _buildMinimalZip({
        'ppt/slides/slide2.xml':
            '<p:sld xmlns:p="urn:p" xmlns:a="urn:a"><p:cSld><p:spTree><p:sp><p:txBody><a:p><a:r><a:t>Second Slide Content</a:t></a:r></a:p></p:txBody></p:sp></p:spTree></p:cSld></p:sld>',
        'ppt/slides/slide1.xml':
            '<p:sld xmlns:p="urn:p" xmlns:a="urn:a"><p:cSld><p:spTree><p:sp><p:txBody><a:p><a:r><a:t>First Slide Title</a:t></a:r></a:p></p:txBody></p:sp></p:spTree></p:cSld></p:sld>',
      });
      final res = DocumentTextExtractor.extract(
        fileName: 'slides.pptx',
        bytes: bytes,
      );
      expect(res.ok, isTrue);
      expect(res.sourceFormat, 'PPTX');
      final firstIdx = res.text.indexOf('Slide 1:');
      final secondIdx = res.text.indexOf('Slide 2:');
      expect(firstIdx, greaterThanOrEqualTo(0));
      expect(secondIdx, greaterThan(firstIdx));
      expect(res.text, contains('First Slide Title'));
      expect(res.text, contains('Second Slide Content'));
    });

    test('extracts text from PDF created with package:pdf', () async {
      final doc = pw.Document();
      doc.addPage(
        pw.Page(
          build: (_) => pw.Column(
            children: [
              pw.Text('IT315 Integrative Programming Module 6'),
              pw.Text('REST APIs exchange structured JSON payloads over HTTPS.'),
            ],
          ),
        ),
      );
      final bytes = await doc.save();
      final res = DocumentTextExtractor.extract(
        fileName: 'IT315_IM_Module6.pdf',
        bytes: bytes,
      );
      expect(res.ok, isTrue);
      expect(res.sourceFormat, 'PDF');
      expect(res.text, contains('IT315 Integrative Programming Module 6'));
      expect(res.text, contains('REST APIs exchange structured JSON payloads'));
    });

    test('extracts FlateDecode PDF with ToUnicode bfchar and bfrange CMaps', () {
      final bytes = _buildFlateToUnicodePdf();
      final res = DocumentTextExtractor.extract(
        fileName: 'module_cmap.pdf',
        bytes: bytes,
      );
      expect(res.ok, isTrue);
      expect(res.text, contains('IT'));
      expect(res.text, contains('3456'));
      expect(res.text, contains('Study Guide Notes'));
    });

    test('extracts per-character positioned PDF text without letter spaces', () {
      const stream = '''
BT /F1 12 Tf
1 0 0 1 72 720 Tm (I) Tj
1 0 0 1 76 720 Tm (L) Tj
1 0 0 1 82 720 Tm (O) Tj
1 0 0 1 89 720 Tm (1) Tj
1 0 0 1 95 720 Tm (.) Tj
1 0 0 1 106 720 Tm (B) Tj
1 0 0 1 113 720 Tm (l) Tj
1 0 0 1 116 720 Tm (a) Tj
1 0 0 1 122 720 Tm (d) Tj
1 0 0 1 129 720 Tm (e) Tj
1 0 0 1 72 702 Tm (Laravel views use components.) Tj
ET
''';
      final compressed = const ZLibEncoder().encode(utf8.encode(stream));
      final buf = BytesBuilder()
        ..add(latin1.encode('%PDF-1.4\n1 0 obj << /Length ${compressed.length} /Filter /FlateDecode >> stream\n'))
        ..add(compressed)
        ..add(latin1.encode('\nendstream endobj\n%%EOF\n'));

      final res = DocumentTextExtractor.extract(
        fileName: 'per_char.pdf',
        bytes: buf.toBytes(),
      );
      expect(res.ok, isTrue);
      expect(res.text, contains('ILO1. Blade'));
      expect(res.text, isNot(contains('I L O 1')));
    });

    test('returns friendly error for scanned/textless PDF and oversized files', () {
      final emptyPdf = Uint8List.fromList(
        latin1.encode('%PDF-1.4\n1 0 obj << /Type /Catalog >> endobj\n%%EOF'),
      );
      final pdfRes = DocumentTextExtractor.extract(
        fileName: 'scan.pdf',
        bytes: emptyPdf,
      );
      expect(pdfRes.ok, isFalse);
      expect(pdfRes.errorMessage, contains('No selectable text found'));

      final bigBytes = Uint8List(DocumentTextExtractor.maxFileBytes + 1);
      final bigRes = DocumentTextExtractor.extract(
        fileName: 'huge.txt',
        bytes: bigBytes,
      );
      expect(bigRes.ok, isFalse);
      expect(bigRes.errorMessage, contains('25 MB'));
    });
  });

  group('AccountIsolatedAiCache engineKey isolation', () {
    test('separates local fallback cache from cloud provider cache', () async {
      final db = InMemoryAppDatabase();
      await db.init();
      final cache = AccountIsolatedAiCache(db);
      const req = AiRequest(
        requestId: 'r1',
        accountId: 'guest',
        taskKind: AiTaskKind.reviewerSummary,
        sourceText: 'Photosynthesis occurs in chloroplasts.',
      );

      await cache.putCached(
        req,
        const AiResponse(ok: true, summaryPoints: ['Offline point']),
        engineKey: 'local',
      );
      await cache.putCached(
        req,
        const AiResponse(ok: true, summaryPoints: ['Cloud Gemini point']),
        engineKey: 'cloud:gemini',
      );

      final localHit = await cache.getCached(req, engineKey: 'local');
      final cloudHit = await cache.getCached(req, engineKey: 'cloud:gemini');
      expect(localHit?.summaryPoints, ['Offline point']);
      expect(cloudHit?.summaryPoints, ['Cloud Gemini point']);
    });
  });
}
