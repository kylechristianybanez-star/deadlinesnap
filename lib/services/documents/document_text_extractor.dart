import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:xml/xml.dart';

/// Result of extracting plain study text from a user-selected document.
class DocumentExtractionResult {
  const DocumentExtractionResult({
    required this.ok,
    this.text = '',
    this.errorMessage,
    this.sourceFormat = '',
    this.charCount = 0,
    this.wasTruncated = false,
  });

  final bool ok;
  final String text;
  final String? errorMessage;
  final String sourceFormat;
  final int charCount;
  final bool wasTruncated;
}

/// Pure-Dart document text extractor supporting PDF, DOCX, PPTX, TXT, MD & CSV
/// on both Web and Android without native plugins or network calls.
class DocumentTextExtractor {
  const DocumentTextExtractor._();

  static const int maxFileBytes = 25 * 1024 * 1024;
  static const int maxExtractedChars = 60000;
  static const List<String> supportedExtensions = [
    'pdf',
    'docx',
    'pptx',
    'txt',
    'md',
    'csv',
  ];

  /// Suggests a clean reviewer title from a file name (e.g. `IT315_Mod-1.pdf` -> `IT315 Mod 1`).
  static String suggestedTitleFromFileName(String fileName) {
    final base = fileName.split(RegExp(r'[\\/]')).last;
    final dotIdx = base.lastIndexOf('.');
    final noExt = dotIdx > 0 ? base.substring(0, dotIdx) : base;
    return noExt
        .replaceAll(RegExp(r'[_-]+'), ' ')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
  }

  /// Extracts readable text from [bytes] based on [fileName] extension.
  static DocumentExtractionResult extract({
    required String fileName,
    required Uint8List bytes,
  }) {
    if (bytes.isEmpty) {
      return const DocumentExtractionResult(
        ok: false,
        errorMessage: 'Selected file is empty.',
      );
    }
    if (bytes.length > maxFileBytes) {
      return const DocumentExtractionResult(
        ok: false,
        errorMessage: 'File exceeds the 25 MB limit.',
      );
    }

    final ext = fileName.contains('.')
        ? fileName.split('.').last.toLowerCase().trim()
        : '';

    switch (ext) {
      case 'txt':
      case 'md':
      case 'csv':
        return _extractPlainText(bytes, format: ext.toUpperCase());
      case 'docx':
        return _extractDocx(bytes);
      case 'pptx':
        return _extractPptx(bytes);
      case 'pdf':
        return _extractPdf(bytes);
      default:
        return DocumentExtractionResult(
          ok: false,
          errorMessage:
              'Unsupported file type ".$ext". Use PDF, DOCX, PPTX, TXT, MD, or CSV.',
        );
    }
  }

  static DocumentExtractionResult _finishText(
    String rawText, {
    required String format,
    String emptyMessage = 'No readable text found in this file.',
  }) {
    var normalized = _normalizeWhitespace(rawText);
    if (normalized.replaceAll(RegExp(r'\s+'), '').isEmpty) {
      return DocumentExtractionResult(
        ok: false,
        sourceFormat: format,
        errorMessage: emptyMessage,
      );
    }

    var truncated = false;
    if (normalized.length > maxExtractedChars) {
      normalized = normalized.substring(0, maxExtractedChars).trimRight();
      truncated = true;
    }

    return DocumentExtractionResult(
      ok: true,
      text: normalized,
      sourceFormat: format,
      charCount: normalized.length,
      wasTruncated: truncated,
    );
  }

  static String _normalizeWhitespace(String input, {bool isPdf = false}) {
    final cleaned = isPdf ? _repairSpacedPdfGlyphs(input) : input;
    return cleaned
        .replaceAll('\r\n', '\n')
        .replaceAll('\r', '\n')
        .replaceAll(RegExp(r'[ \t\u00A0]+'), ' ')
        .replaceAll(RegExp(r' *\n *'), '\n')
        .replaceAll(RegExp(r'\n{3,}'), '\n\n')
        .trim();
  }

  /// Repairs PDFs that position individual characters with single spaces
  /// (e.g. `I L O 1 .   B l a d e` -> `ILO1. Blade`).
  static String _repairSpacedPdfGlyphs(String input) {
    final lines = input.replaceAll('\r\n', '\n').replaceAll('\r', '\n').split('\n');
    final out = <String>[];
    for (final line in lines) {
      final tokens = line.trim().split(RegExp(r'\s+'));
      if (tokens.length >= 6) {
        final singleChars = tokens.where((t) => t.length == 1).length;
        if (singleChars / tokens.length >= 0.65) {
          // Preserve double+ spaces as word separators; collapse single spaces
          // between adjacent glyphs.
          var fixed = line.replaceAll(RegExp(r' {2,}'), '\u0000');
          fixed = fixed.replaceAllMapped(
            RegExp(r'(?<=\S) (?=\S)'),
            (_) => '',
          );
          out.add(fixed.replaceAll('\u0000', ' ').trim());
          continue;
        }
      }
      out.add(line);
    }
    return out.join('\n');
  }

  static DocumentExtractionResult _extractPlainText(
    Uint8List bytes, {
    required String format,
  }) {
    String decoded;
    try {
      decoded = utf8.decode(bytes);
    } catch (_) {
      decoded = latin1.decode(bytes);
    }
    if (decoded.startsWith('\uFEFF')) {
      decoded = decoded.substring(1);
    }
    return _finishText(decoded, format: format);
  }

  static DocumentExtractionResult _extractDocx(Uint8List bytes) {
    final Archive archive;
    try {
      archive = ZipDecoder().decodeBytes(bytes);
    } catch (_) {
      return const DocumentExtractionResult(
        ok: false,
        sourceFormat: 'DOCX',
        errorMessage: 'Unable to open DOCX archive (invalid or corrupted ZIP).',
      );
    }

    ArchiveFile? docXmlFile;
    for (final f in archive) {
      if (f.isFile && f.name.toLowerCase() == 'word/document.xml') {
        docXmlFile = f;
        break;
      }
    }
    if (docXmlFile == null) {
      return const DocumentExtractionResult(
        ok: false,
        sourceFormat: 'DOCX',
        errorMessage: 'No word/document.xml found inside DOCX file.',
      );
    }

    try {
      final xmlString = utf8.decode(
        docXmlFile.content,
        allowMalformed: true,
      );
      final doc = XmlDocument.parse(xmlString);
      final paragraphs = <String>[];

      for (final p in doc.descendants.whereType<XmlElement>()) {
        if (p.name.local != 'p') continue;
        final buf = StringBuffer();
        _collectDocxInline(p, buf);
        final line = buf.toString().trim();
        if (line.isNotEmpty) {
          paragraphs.add(line);
        }
      }

      return _finishText(
        paragraphs.join('\n'),
        format: 'DOCX',
        emptyMessage: 'No readable text found inside this DOCX document.',
      );
    } catch (_) {
      return const DocumentExtractionResult(
        ok: false,
        sourceFormat: 'DOCX',
        errorMessage: 'Failed to parse DOCX XML content.',
      );
    }
  }

  static void _collectDocxInline(XmlElement element, StringBuffer buf) {
    for (final node in element.children) {
      if (node is! XmlElement) continue;
      final local = node.name.local;
      if (local == 'p') continue; // Nested paragraphs handled in outer loop.
      if (local == 't') {
        buf.write(node.innerText);
      } else if (local == 'tab') {
        buf.write('\t');
      } else if (local == 'br' || local == 'cr') {
        buf.write('\n');
      } else {
        _collectDocxInline(node, buf);
      }
    }
  }

  static DocumentExtractionResult _extractPptx(Uint8List bytes) {
    final Archive archive;
    try {
      archive = ZipDecoder().decodeBytes(bytes);
    } catch (_) {
      return const DocumentExtractionResult(
        ok: false,
        sourceFormat: 'PPTX',
        errorMessage: 'Unable to open PPTX archive (invalid or corrupted ZIP).',
      );
    }

    final slidePattern = RegExp(
      r'^ppt/slides/slide(\d+)\.xml$',
      caseSensitive: false,
    );
    final slides = <({int number, ArchiveFile file})>[];
    for (final f in archive) {
      if (!f.isFile) continue;
      final m = slidePattern.firstMatch(f.name);
      if (m != null) {
        slides.add((number: int.parse(m.group(1)!), file: f));
      }
    }
    if (slides.isEmpty) {
      return const DocumentExtractionResult(
        ok: false,
        sourceFormat: 'PPTX',
        errorMessage: 'No slide XML files found inside PPTX deck.',
      );
    }
    slides.sort((a, b) => a.number.compareTo(b.number));

    final slideBlocks = <String>[];
    for (final slide in slides) {
      try {
        final xmlString = utf8.decode(
          slide.file.content,
          allowMalformed: true,
        );
        final doc = XmlDocument.parse(xmlString);
        final lines = <String>[];
        for (final p in doc.descendants.whereType<XmlElement>()) {
          if (p.name.local != 'p') continue;
          final buf = StringBuffer();
          for (final t in p.descendants.whereType<XmlElement>()) {
            if (t.name.local == 't') {
              buf.write(t.innerText);
            } else if (t.name.local == 'br') {
              buf.write('\n');
            }
          }
          final line = buf.toString().trim();
          if (line.isNotEmpty) lines.add(line);
        }
        if (lines.isNotEmpty) {
          slideBlocks.add('Slide ${slide.number}:\n${lines.join('\n')}');
        }
      } catch (_) {
        // Skip malformed slide XML cleanly and continue reading other slides.
      }
    }

    return _finishText(
      slideBlocks.join('\n\n'),
      format: 'PPTX',
      emptyMessage: 'No readable text found on PPTX slides.',
    );
  }

  static DocumentExtractionResult _extractPdf(Uint8List bytes) {
    final raw = latin1.decode(bytes);
    if (!raw.contains('%PDF-')) {
      return const DocumentExtractionResult(
        ok: false,
        sourceFormat: 'PDF',
        errorMessage: 'File does not have a valid %PDF header.',
      );
    }

    final indirectObjects = _parsePdfIndirectObjects(bytes, raw);
    final toUnicodeMaps = <int, _PdfCMap>{};
    final mergedFallbackCMap = _PdfCMap();
    final contentStreams = <String>[];

    // Collect /ToUnicode CMaps and decode streams.
    for (final entry in indirectObjects.entries) {
      final objId = entry.key;
      final obj = entry.value;
      if (obj.streamBytes == null) continue;

      final decodedStreamBytes = _decodePdfStreamBytes(
        obj.streamBytes!,
        obj.dictText,
      );
      if (decodedStreamBytes == null || decodedStreamBytes.isEmpty) continue;

      final decodedText = latin1.decode(decodedStreamBytes);
      if (decodedText.contains('begincmap') &&
          (decodedText.contains('beginbfchar') ||
              decodedText.contains('beginbfrange'))) {
        final cmap = _PdfCMap.parse(decodedText);
        if (cmap.isNotEmpty) {
          toUnicodeMaps[objId] = cmap;
          mergedFallbackCMap.mergeFrom(cmap);
        }
      } else if (_looksLikeContentStream(obj.dictText, decodedText)) {
        contentStreams.add(decodedText);
      }
    }

    // Fallback scan across top-level streams if any wasn't wrapped in obj..endobj cleanly.
    if (contentStreams.isEmpty) {
      for (final m in RegExp(
        r'stream\r?\n([\s\S]*?)\r?\n?endstream',
      ).allMatches(raw)) {
        final dictStart = (m.start - 512).clamp(0, m.start);
        final dictHint = raw.substring(dictStart, m.start);
        final streamSlice = bytes.sublist(
          raw.indexOf(m.group(1)!, m.start),
          raw.indexOf(m.group(1)!, m.start) + m.group(1)!.length,
        );
        final decodedBytes = _decodePdfStreamBytes(streamSlice, dictHint);
        if (decodedBytes == null) continue;
        final text = latin1.decode(decodedBytes);
        if (text.contains('begincmap') &&
            (text.contains('beginbfchar') || text.contains('beginbfrange'))) {
          final cmap = _PdfCMap.parse(text);
          mergedFallbackCMap.mergeFrom(cmap);
        } else if (text.contains('BT') && text.contains('ET')) {
          contentStreams.add(text);
        }
      }
    }

    // Map PDF font resource names (/F1, /TT0, etc.) -> ToUnicode CMap.
    final fontObjToUnicode = <int, _PdfCMap>{};
    for (final entry in indirectObjects.entries) {
      final m = RegExp(r'/ToUnicode\s+(\d+)\s+\d+\s+R').firstMatch(
        entry.value.dictText,
      );
      if (m != null) {
        final targetId = int.tryParse(m.group(1)!);
        if (targetId != null && toUnicodeMaps.containsKey(targetId)) {
          fontObjToUnicode[entry.key] = toUnicodeMaps[targetId]!;
        }
      }
    }

    final fontNameToCMap = <String, _PdfCMap>{};
    final fontRefPattern = RegExp(r'/([A-Za-z0-9_+.-]+)\s+(\d+)\s+\d+\s+R');
    for (final entry in indirectObjects.entries) {
      if (!entry.value.dictText.contains('/Font')) continue;
      for (final m in fontRefPattern.allMatches(entry.value.dictText)) {
        final fontName = m.group(1)!;
        final fontObjId = int.tryParse(m.group(2)!);
        if (fontObjId != null && fontObjToUnicode.containsKey(fontObjId)) {
          fontNameToCMap.putIfAbsent(
            fontName,
            () => fontObjToUnicode[fontObjId]!,
          );
        }
      }
    }

    final buffer = StringBuffer();
    for (final stream in contentStreams) {
      _extractTextFromContentStream(
        stream,
        fontNameToCMap: fontNameToCMap,
        fallbackCMap: mergedFallbackCMap,
        out: buffer,
      );
      buffer.write('\n');
    }

    final normalized = _normalizeWhitespace(buffer.toString(), isPdf: true);
    final nonSpaceLen = normalized.replaceAll(RegExp(r'\s+'), '').length;
    if (nonSpaceLen < 15) {
      final encrypted = raw.contains('/Encrypt');
      return DocumentExtractionResult(
        ok: false,
        sourceFormat: 'PDF',
        errorMessage: encrypted
            ? 'This PDF appears password-protected or encrypted. Copy-paste the text or screenshot pages for Snap OCR.'
            : 'No selectable text found in this PDF (it may be scanned images). Copy-paste text or use Snap OCR on screenshots.',
      );
    }

    return _finishText(normalized, format: 'PDF');
  }

  static bool _looksLikeContentStream(String dictText, String decodedText) {
    if (dictText.contains('/ObjStm')) return false;
    return decodedText.contains('BT') && decodedText.contains('ET');
  }

  static Map<int, _PdfObject> _parsePdfIndirectObjects(
    Uint8List bytes,
    String raw,
  ) {
    final objects = <int, _PdfObject>{};
    final objHeaderPattern = RegExp(r'(\d+)\s+\d+\s+obj\b');
    final matches = objHeaderPattern.allMatches(raw).toList();

    for (final m in matches) {
      final objId = int.tryParse(m.group(1)!);
      if (objId == null) continue;
      final endObjIdx = raw.indexOf('endobj', m.end);
      if (endObjIdx < 0) continue;

      final bodySlice = raw.substring(m.end, endObjIdx);
      final streamKeywordMatch = RegExp(
        r'\bstream\r?\n',
      ).firstMatch(bodySlice);
      if (streamKeywordMatch == null) {
        objects[objId] = _PdfObject(dictText: bodySlice.trim());
        continue;
      }

      final dictText = bodySlice.substring(0, streamKeywordMatch.start).trim();
      final absStreamStart = m.end + streamKeywordMatch.end;
      final endStreamRel = bodySlice.indexOf(
        'endstream',
        streamKeywordMatch.end,
      );
      if (endStreamRel < 0) {
        objects[objId] = _PdfObject(dictText: dictText);
        continue;
      }
      var absStreamEnd = m.end + endStreamRel;
      while (absStreamEnd > absStreamStart &&
          (bytes[absStreamEnd - 1] == 0x0A || bytes[absStreamEnd - 1] == 0x0D)) {
        absStreamEnd--;
      }
      objects[objId] = _PdfObject(
        dictText: dictText,
        streamBytes: bytes.sublist(absStreamStart, absStreamEnd),
      );
    }

    // Expand /ObjStm compressed object streams (PDF 1.5+).
    final expanded = <int, _PdfObject>{};
    for (final obj in objects.values) {
      if (!obj.dictText.contains('/ObjStm') || obj.streamBytes == null) {
        continue;
      }
      final decoded = _decodePdfStreamBytes(obj.streamBytes!, obj.dictText);
      if (decoded == null) continue;
      final firstMatch = RegExp(r'/First\s+(\d+)').firstMatch(obj.dictText);
      if (firstMatch == null) continue;
      final firstOffset = int.tryParse(firstMatch.group(1)!) ?? 0;
      if (firstOffset <= 0 || firstOffset >= decoded.length) continue;

      final header = latin1.decode(decoded.sublist(0, firstOffset)).trim();
      final body = latin1.decode(decoded.sublist(firstOffset));
      final tokens = header
          .split(RegExp(r'\s+'))
          .where((t) => t.isNotEmpty)
          .toList();
      final pairs = <({int id, int offset})>[];
      for (int i = 0; i + 1 < tokens.length; i += 2) {
        final id = int.tryParse(tokens[i]);
        final off = int.tryParse(tokens[i + 1]);
        if (id != null && off != null) {
          pairs.add((id: id, offset: off));
        }
      }
      for (int i = 0; i < pairs.length; i++) {
        final start = pairs[i].offset.clamp(0, body.length);
        final end = (i + 1 < pairs.length ? pairs[i + 1].offset : body.length)
            .clamp(start, body.length);
        expanded[pairs[i].id] = _PdfObject(
          dictText: body.substring(start, end).trim(),
        );
      }
    }
    objects.addAll(expanded);
    return objects;
  }

  static Uint8List? _decodePdfStreamBytes(Uint8List rawBytes, String dictText) {
    final usesFlate = dictText.contains('/FlateDecode');
    if (!usesFlate && !dictText.contains('/Filter')) {
      return rawBytes;
    }
    if (!usesFlate) {
      return null;
    }
    try {
      return const ZLibDecoder().decodeBytes(rawBytes);
    } catch (_) {
      try {
        return Inflate(rawBytes).getBytes();
      } catch (_) {
        return null;
      }
    }
  }

  static void _extractTextFromContentStream(
    String stream, {
    required Map<String, _PdfCMap> fontNameToCMap,
    required _PdfCMap fallbackCMap,
    required StringBuffer out,
  }) {
    var i = 0;
    final len = stream.length;
    var inTextObject = false;
    var activeFont = '';
    var currentFontSize = 12.0;
    double? lastY;
    var currentX = 0.0;
    var currentY = 0.0;
    var lastEndX = 0.0;
    var lastCharCount = 0;
    final operands = <_PdfToken>[];

    bool isWhitespace(int c) =>
        c == 0x20 || c == 0x09 || c == 0x0A || c == 0x0D || c == 0x0C || c == 0x00;
    bool isDelimiter(int c) =>
        c == 0x28 || // (
        c == 0x29 || // )
        c == 0x3C || // <
        c == 0x3E || // >
        c == 0x5B || // [
        c == 0x5D || // ]
        c == 0x7B || // {
        c == 0x7D || // }
        c == 0x2F || // /
        c == 0x25; // %

    while (i < len) {
      final c = stream.codeUnitAt(i);
      if (isWhitespace(c)) {
        i++;
        continue;
      }
      if (c == 0x25) {
        // % comment until newline
        while (i < len &&
            stream.codeUnitAt(i) != 0x0A &&
            stream.codeUnitAt(i) != 0x0D) {
          i++;
        }
        continue;
      }

      if (c == 0x28) {
        // Literal string (...)
        final parsed = _readLiteralString(stream, i);
        i = parsed.nextIndex;
        if (inTextObject) {
          operands.add(_PdfToken.bytes(parsed.bytes));
        }
        continue;
      }

      if (c == 0x3C) {
        if (i + 1 < len && stream.codeUnitAt(i + 1) == 0x3C) {
          i += 2; // << dictionary marker
          continue;
        }
        final closeIdx = stream.indexOf('>', i + 1);
        if (closeIdx < 0) break;
        final hexStr = stream.substring(i + 1, closeIdx);
        i = closeIdx + 1;
        if (inTextObject) {
          operands.add(_PdfToken.bytes(_decodeHexBytes(hexStr)));
        }
        continue;
      }

      if (c == 0x3E) {
        i += (i + 1 < len && stream.codeUnitAt(i + 1) == 0x3E) ? 2 : 1;
        continue;
      }

      if (c == 0x5B) {
        // Array [...] used by TJ
        if (!inTextObject) {
          i++;
          continue;
        }
        final arrParsed = _readPdfArray(stream, i);
        i = arrParsed.nextIndex;
        operands.add(_PdfToken.array(arrParsed.items));
        continue;
      }

      if (c == 0x5D || c == 0x7B || c == 0x7D) {
        i++;
        continue;
      }

      if (c == 0x2F) {
        // /Name
        i++;
        final start = i;
        while (i < len &&
            !isWhitespace(stream.codeUnitAt(i)) &&
            !isDelimiter(stream.codeUnitAt(i))) {
          i++;
        }
        if (inTextObject) {
          operands.add(_PdfToken.name(stream.substring(start, i)));
        }
        continue;
      }

      // Word / number / operator
      final start = i;
      while (i < len &&
          !isWhitespace(stream.codeUnitAt(i)) &&
          !isDelimiter(stream.codeUnitAt(i))) {
        i++;
      }
      final word = stream.substring(start, i);

      if (word == 'BT') {
        inTextObject = true;
        currentX = 0.0;
        currentY = 0.0;
        operands.clear();
        continue;
      }
      if (word == 'ET') {
        inTextObject = false;
        operands.clear();
        continue;
      }
      if (!inTextObject) continue;

      final numVal = double.tryParse(word);
      if (numVal != null) {
        operands.add(_PdfToken.number(numVal));
        continue;
      }

      final activeMap = fontNameToCMap[activeFont];

      void appendRendered(String s) {
        if (s.isEmpty) return;
        out.write(s);
        lastEndX = currentX;
        lastCharCount = s.length;
      }

      switch (word) {
        case 'Tf':
          for (int k = operands.length - 1; k >= 0; k--) {
            if (operands[k].numVal != null && operands[k].numVal! > 0) {
              currentFontSize = operands[k].numVal!.clamp(4.0, 72.0);
            }
            if (operands[k].nameVal != null) {
              activeFont = operands[k].nameVal!;
              break;
            }
          }
          operands.clear();
        case 'Tj':
          if (operands.isNotEmpty && operands.last.rawBytes != null) {
            appendRendered(
              _decodePdfBytes(
                operands.last.rawBytes!,
                activeMap: activeMap,
                fallbackCMap: fallbackCMap,
              ),
            );
          }
          operands.clear();
        case "'":
          out.write('\n');
          if (operands.isNotEmpty && operands.last.rawBytes != null) {
            appendRendered(
              _decodePdfBytes(
                operands.last.rawBytes!,
                activeMap: activeMap,
                fallbackCMap: fallbackCMap,
              ),
            );
          }
          operands.clear();
        case '"':
          out.write('\n');
          if (operands.isNotEmpty && operands.last.rawBytes != null) {
            appendRendered(
              _decodePdfBytes(
                operands.last.rawBytes!,
                activeMap: activeMap,
                fallbackCMap: fallbackCMap,
              ),
            );
          }
          operands.clear();
        case 'TJ':
          if (operands.isNotEmpty && operands.last.arrayItems != null) {
            final tjBuf = StringBuffer();
            for (final item in operands.last.arrayItems!) {
              if (item.rawBytes != null) {
                tjBuf.write(
                  _decodePdfBytes(
                    item.rawBytes!,
                    activeMap: activeMap,
                    fallbackCMap: fallbackCMap,
                  ),
                );
              } else if (item.numVal != null && item.numVal! < -180) {
                tjBuf.write(' ');
              }
            }
            appendRendered(tjBuf.toString());
          }
          operands.clear();
        case 'Td':
        case 'TD':
        case 'Tm':
          final numOps = operands
              .where((o) => o.numVal != null)
              .map((o) => o.numVal!)
              .toList();
          final double txOrX = numOps.length >= 2
              ? numOps[numOps.length - 2]
              : 0.0;
          final double tyOrY = numOps.isNotEmpty ? numOps.last : 0.0;
          final double nextX = word == 'Tm' ? txOrX : currentX + txOrX;
          final double nextY = word == 'Tm' ? tyOrY : currentY + tyOrY;
          final lineThreshold = (currentFontSize * 0.45).clamp(2.0, 20.0);

          if (lastY != null && (nextY - lastY).abs() > lineThreshold) {
            out.write('\n');
            lastCharCount = 0;
          } else if (lastY != null && out.isNotEmpty && lastCharCount > 0) {
            if (lastCharCount <= 1) {
              if ((nextX - lastEndX) > (currentFontSize * 0.72) ||
                  nextX < lastEndX - currentFontSize) {
                out.write(' ');
              }
            } else {
              final estEnd =
                  lastEndX + (lastCharCount * currentFontSize * 0.36);
              if (nextX > estEnd || nextX < lastEndX - currentFontSize) {
                out.write(' ');
              }
            }
          }
          currentX = nextX;
          currentY = nextY;
          lastY = nextY;
          operands.clear();
        case 'T*':
          out.write('\n');
          lastCharCount = 0;
          operands.clear();
        default:
          operands.clear();
      }
    }
  }

  static ({List<int> bytes, int nextIndex}) _readLiteralString(
    String s,
    int openParenIdx,
  ) {
    final result = <int>[];
    var depth = 1;
    var i = openParenIdx + 1;
    final len = s.length;

    while (i < len && depth > 0) {
      final c = s.codeUnitAt(i);
      if (c == 0x5C) {
        // Backslash escape
        i++;
        if (i >= len) break;
        final esc = s.codeUnitAt(i);
        switch (esc) {
          case 0x6E: // n
            result.add(0x0A);
            i++;
          case 0x72: // r
            result.add(0x0D);
            i++;
          case 0x74: // t
            result.add(0x09);
            i++;
          case 0x62: // b
            result.add(0x08);
            i++;
          case 0x66: // f
            result.add(0x0C);
            i++;
          case 0x28: // (
          case 0x29: // )
          case 0x5C: // \
            result.add(esc);
            i++;
          case 0x0D: // \r or \r\n line continuation
            i++;
            if (i < len && s.codeUnitAt(i) == 0x0A) i++;
          case 0x0A: // \n line continuation
            i++;
          default:
            if (esc >= 0x30 && esc <= 0x37) {
              var octStr = String.fromCharCode(esc);
              i++;
              for (int k = 0; k < 2 && i < len; k++) {
                final d = s.codeUnitAt(i);
                if (d >= 0x30 && d <= 0x37) {
                  octStr += String.fromCharCode(d);
                  i++;
                } else {
                  break;
                }
              }
              result.add(int.parse(octStr, radix: 8) & 0xFF);
            } else {
              result.add(esc);
              i++;
            }
        }
        continue;
      }
      if (c == 0x28) {
        depth++;
        result.add(c);
        i++;
        continue;
      }
      if (c == 0x29) {
        depth--;
        if (depth > 0) result.add(c);
        i++;
        continue;
      }
      result.add(c & 0xFF);
      i++;
    }
    return (bytes: result, nextIndex: i);
  }

  static ({List<_PdfToken> items, int nextIndex}) _readPdfArray(
    String s,
    int openBracketIdx,
  ) {
    final items = <_PdfToken>[];
    var i = openBracketIdx + 1;
    final len = s.length;

    while (i < len) {
      final c = s.codeUnitAt(i);
      if (c == 0x5D) {
        i++;
        break;
      }
      if (c == 0x20 || c == 0x09 || c == 0x0A || c == 0x0D) {
        i++;
        continue;
      }
      if (c == 0x28) {
        final lit = _readLiteralString(s, i);
        items.add(_PdfToken.bytes(lit.bytes));
        i = lit.nextIndex;
        continue;
      }
      if (c == 0x3C) {
        final close = s.indexOf('>', i + 1);
        if (close < 0) break;
        items.add(_PdfToken.bytes(_decodeHexBytes(s.substring(i + 1, close))));
        i = close + 1;
        continue;
      }
      final start = i;
      while (i < len &&
          s.codeUnitAt(i) != 0x5D &&
          s.codeUnitAt(i) != 0x28 &&
          s.codeUnitAt(i) != 0x3C &&
          s.codeUnitAt(i) != 0x20 &&
          s.codeUnitAt(i) != 0x09 &&
          s.codeUnitAt(i) != 0x0A &&
          s.codeUnitAt(i) != 0x0D) {
        i++;
      }
      final numVal = double.tryParse(s.substring(start, i));
      if (numVal != null) {
        items.add(_PdfToken.number(numVal));
      }
    }
    return (items: items, nextIndex: i);
  }

  static List<int> _decodeHexBytes(String hexRaw) {
    final clean = hexRaw.replaceAll(RegExp(r'\s+'), '');
    if (clean.isEmpty) return const [];
    final padded = clean.length.isOdd ? '${clean}0' : clean;
    final out = <int>[];
    for (int i = 0; i + 1 < padded.length; i += 2) {
      final v = int.tryParse(padded.substring(i, i + 2), radix: 16);
      if (v != null) out.add(v);
    }
    return out;
  }

  static String _decodePdfBytes(
    List<int> bytes, {
    required _PdfCMap? activeMap,
    required _PdfCMap fallbackCMap,
  }) {
    if (bytes.isEmpty) return '';

    final cmap = (activeMap != null && activeMap.isNotEmpty)
        ? activeMap
        : (fallbackCMap.isNotEmpty ? fallbackCMap : null);

    if (cmap != null) {
      final mapped = cmap.decode(bytes);
      if (mapped != null) return mapped;
    }

    // UTF-16BE with BOM
    if (bytes.length >= 2 && bytes[0] == 0xFE && bytes[1] == 0xFF) {
      final codeUnits = <int>[];
      for (int i = 2; i + 1 < bytes.length; i += 2) {
        codeUnits.add((bytes[i] << 8) | bytes[i + 1]);
      }
      return String.fromCharCodes(codeUnits);
    }

    // Heuristic UTF-16BE without BOM (e.g. [0x00, 'A', 0x00, 'B'])
    if (bytes.length >= 4 &&
        bytes.length.isEven &&
        bytes[0] == 0 &&
        bytes[2] == 0 &&
        bytes[1] >= 0x20 &&
        bytes[3] >= 0x20) {
      final codeUnits = <int>[];
      for (int i = 0; i + 1 < bytes.length; i += 2) {
        codeUnits.add((bytes[i] << 8) | bytes[i + 1]);
      }
      return String.fromCharCodes(codeUnits);
    }

    // WinAnsiEncoding + Latin-1 printable characters
    final buf = StringBuffer();
    for (final b in bytes) {
      if (b >= 0x80 && b <= 0x9F) {
        buf.write(_winAnsi80To9F[b - 0x80]);
      } else if (b == 0x09 || b == 0x0A || b == 0x0D || b >= 0x20) {
        buf.writeCharCode(b);
      }
    }
    return buf.toString();
  }

  static const List<String> _winAnsi80To9F = [
    '€', '', '‚', 'ƒ', '„', '…', '†', '‡',
    'ˆ', '‰', 'Š', '‹', 'Œ', '', 'Ž', '',
    '', '‘', '’', '“', '”', '•', '–', '—',
    '˜', '™', 'š', '›', 'œ', '', 'ž', 'Ÿ',
  ];
}

class _PdfObject {
  const _PdfObject({required this.dictText, this.streamBytes});

  final String dictText;
  final Uint8List? streamBytes;
}

class _PdfToken {
  const _PdfToken._({
    this.rawBytes,
    this.numVal,
    this.nameVal,
    this.arrayItems,
  });

  factory _PdfToken.bytes(List<int> b) => _PdfToken._(rawBytes: b);
  factory _PdfToken.number(double n) => _PdfToken._(numVal: n);
  factory _PdfToken.name(String s) => _PdfToken._(nameVal: s);
  factory _PdfToken.array(List<_PdfToken> a) => _PdfToken._(arrayItems: a);

  final List<int>? rawBytes;
  final double? numVal;
  final String? nameVal;
  final List<_PdfToken>? arrayItems;
}

class _PdfCMap {
  final Map<int, String> oneByte = {};
  final Map<int, String> twoByte = {};

  bool get isNotEmpty => oneByte.isNotEmpty || twoByte.isNotEmpty;

  void mergeFrom(_PdfCMap other) {
    for (final e in other.oneByte.entries) {
      oneByte.putIfAbsent(e.key, () => e.value);
    }
    for (final e in other.twoByte.entries) {
      twoByte.putIfAbsent(e.key, () => e.value);
    }
  }

  static _PdfCMap parse(String cmapText) {
    final cmap = _PdfCMap();

    // Parse beginbfchar .. endbfchar
    for (final block in RegExp(
      r'beginbfchar([\s\S]*?)endbfchar',
    ).allMatches(cmapText)) {
      for (final line in RegExp(
        r'<([0-9A-Fa-f]+)>\s*<([0-9A-Fa-f]+)>',
      ).allMatches(block.group(1)!)) {
        final srcHex = line.group(1)!;
        final dstStr = _utf16HexToString(line.group(2)!);
        final code = int.tryParse(srcHex, radix: 16);
        if (code == null || dstStr.isEmpty) continue;
        if (srcHex.length <= 2) {
          cmap.oneByte[code] = dstStr;
        } else {
          cmap.twoByte[code] = dstStr;
        }
      }
    }

    // Parse beginbfrange .. endbfrange
    for (final block in RegExp(
      r'beginbfrange([\s\S]*?)endbfrange',
    ).allMatches(cmapText)) {
      final body = block.group(1)!;
      // Form 1: <start> <end> <dstStart>
      for (final m in RegExp(
        r'<([0-9A-Fa-f]+)>\s*<([0-9A-Fa-f]+)>\s*<([0-9A-Fa-f]+)>',
      ).allMatches(body)) {
        final startHex = m.group(1)!;
        final startCode = int.tryParse(startHex, radix: 16);
        final endCode = int.tryParse(m.group(2)!, radix: 16);
        final dstStart = int.tryParse(m.group(3)!, radix: 16);
        if (startCode == null || endCode == null || dstStart == null) continue;
        final isOneByte = startHex.length <= 2;
        final limit = (endCode - startCode).clamp(0, 512);
        for (int offset = 0; offset <= limit; offset++) {
          final ch = String.fromCharCode(dstStart + offset);
          if (isOneByte) {
            cmap.oneByte[startCode + offset] = ch;
          } else {
            cmap.twoByte[startCode + offset] = ch;
          }
        }
      }

      // Form 2: <start> <end> [<d1> <d2> ...]
      for (final m in RegExp(
        r'<([0-9A-Fa-f]+)>\s*<([0-9A-Fa-f]+)>\s*\[([\s\S]*?)\]',
      ).allMatches(body)) {
        final startHex = m.group(1)!;
        final startCode = int.tryParse(startHex, radix: 16);
        final endCode = int.tryParse(m.group(2)!, radix: 16);
        if (startCode == null || endCode == null) continue;
        final isOneByte = startHex.length <= 2;
        final items = RegExp(
          r'<([0-9A-Fa-f]+)>',
        ).allMatches(m.group(3)!).map((x) => x.group(1)!).toList();
        for (int offset = 0;
            offset < items.length && startCode + offset <= endCode;
            offset++) {
          final ch = _utf16HexToString(items[offset]);
          if (ch.isEmpty) continue;
          if (isOneByte) {
            cmap.oneByte[startCode + offset] = ch;
          } else {
            cmap.twoByte[startCode + offset] = ch;
          }
        }
      }
    }

    return cmap;
  }

  String? decode(List<int> bytes) {
    if (twoByte.isNotEmpty && bytes.length.isEven) {
      final buf = StringBuffer();
      var hits = 0;
      for (int i = 0; i + 1 < bytes.length; i += 2) {
        final code = (bytes[i] << 8) | bytes[i + 1];
        final mapped = twoByte[code];
        if (mapped != null) {
          buf.write(mapped);
          hits++;
        } else if (code >= 0x20 && code <= 0x7E) {
          buf.writeCharCode(code);
        }
      }
      if (hits > 0) {
        return buf.toString();
      }
    }

    if (oneByte.isNotEmpty) {
      final buf = StringBuffer();
      var hits = 0;
      for (final b in bytes) {
        final mapped = oneByte[b];
        if (mapped != null) {
          buf.write(mapped);
          hits++;
        } else if (b == 0x09 || b == 0x0A || b == 0x0D || (b >= 0x20 && b <= 0x7E)) {
          buf.writeCharCode(b);
        }
      }
      if (hits > 0) {
        return buf.toString();
      }
    }

    return null;
  }

  static String _utf16HexToString(String hex) {
    final clean = hex.trim();
    if (clean.isEmpty) return '';
    if (clean.length <= 4) {
      final v = int.tryParse(clean, radix: 16);
      return v == null ? '' : String.fromCharCode(v);
    }
    final units = <int>[];
    for (int i = 0; i + 3 < clean.length; i += 4) {
      final v = int.tryParse(clean.substring(i, i + 4), radix: 16);
      if (v != null) units.add(v);
    }
    return String.fromCharCodes(units);
  }
}
