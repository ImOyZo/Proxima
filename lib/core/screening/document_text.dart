import 'dart:convert';
import 'dart:math';

import 'package:archive/archive.dart';
import 'package:flutter/foundation.dart';
import 'package:syncfusion_flutter_pdf/pdf.dart';

/// A problem with an uploaded document that the user can fix. The message is
/// safe to show as is.
class DocumentException implements Exception {
  final String message;
  const DocumentException(this.message);
  @override
  String toString() => message;
}

/// Reads the text of an uploaded CV or transcript on the device, so the file
/// itself never has to leave the phone (only the extracted, trimmed text is
/// sent to the AI, and it is not stored).
///
/// Security: uploaded files are untrusted input.
/// - The format is checked from the file's first bytes, not its name.
/// - Size, page and character limits stop huge or malicious files from
///   exhausting memory; the PDF parser is pure Dart (no native code that a
///   crafted PDF could corrupt), and DOCX is read with the same zip-bomb
///   limits as DevHub submissions.
/// - Parsing runs in a background isolate so a slow file can't freeze the UI.
/// - Email addresses and phone numbers are masked before the text goes to the
///   AI: the review doesn't need them (data minimisation).
class DocumentText {
  DocumentText._();

  static const int maxFileBytes = 10 * 1024 * 1024;
  static const int maxPages = 15;
  static const int maxChars = 15000;
  static const int _maxDocxXmlBytes = 8 * 1024 * 1024;
  static const int _minUsefulChars = 40;

  static Future<String> extract(Uint8List bytes, String fileName) async {
    if (bytes.length > maxFileBytes) {
      throw const DocumentException('The file is larger than 10 MB.');
    }
    final kind = _sniff(bytes);
    if (kind == null) {
      throw const DocumentException('Only PDF and Word (.docx) files are supported.');
    }
    final text = await compute(_extractIsolate, (bytes: bytes, kind: kind));
    final cleaned = redactContacts(normalize(text));
    if (cleaned.length < _minUsefulChars) {
      throw const DocumentException(
          'No readable text was found. If this is a scanned document, export '
          'it as a text PDF or Word file and try again.');
    }
    return cleaned.length <= maxChars ? cleaned : '${cleaned.substring(0, maxChars)}\n… (truncated)';
  }

  /// 'pdf' or 'docx' from the file's magic bytes, or null.
  static String? _sniff(Uint8List b) {
    if (b.length >= 5 && ascii.decode(b.sublist(0, 5), allowInvalid: true) == '%PDF-') return 'pdf';
    if (b.length >= 4 && b[0] == 0x50 && b[1] == 0x4B && b[2] == 3 && b[3] == 4) return 'docx';
    return null;
  }

  static String _extractIsolate(({Uint8List bytes, String kind}) input) =>
      input.kind == 'pdf' ? _pdfText(input.bytes) : _docxText(input.bytes);

  static String _pdfText(Uint8List bytes) {
    PdfDocument? doc;
    try {
      doc = PdfDocument(inputBytes: bytes);
      final pages = doc.pages.count;
      if (pages == 0) return '';
      return PdfTextExtractor(doc).extractText(
        startPageIndex: 0,
        endPageIndex: min(pages, maxPages) - 1,
      );
    } on DocumentException {
      rethrow;
    } catch (e) {
      final msg = e.toString().toLowerCase();
      if (msg.contains('password') || msg.contains('encrypt')) {
        throw const DocumentException('This PDF is password-protected. Remove the password and try again.');
      }
      throw const DocumentException('This PDF could not be read. Try exporting it again.');
    } finally {
      doc?.dispose();
    }
  }

  static String _docxText(Uint8List bytes) {
    final Archive archive;
    try {
      archive = ZipDecoder().decodeBytes(bytes);
    } catch (_) {
      throw const DocumentException('This Word file could not be read.');
    }
    final entry = archive.findFile('word/document.xml');
    if (entry == null || !entry.isFile) {
      throw const DocumentException('This is not a Word (.docx) document.');
    }
    // The archive library caps inflation at the declared size, so checking
    // it here bounds memory use.
    if (entry.size > _maxDocxXmlBytes) {
      throw const DocumentException('This Word file is too large.');
    }
    final data = entry.readBytes();
    if (data == null) throw const DocumentException('This Word file could not be read.');
    return docxXmlToText(utf8.decode(data, allowMalformed: true));
  }

  /// Text from a DOCX word/document.xml: runs (`<w:t>`), tabs, line breaks and
  /// paragraph ends. Public for tests.
  static String docxXmlToText(String xml) {
    final b = StringBuffer();
    final pattern = RegExp(r'<w:t(?:\s[^>]*)?>([^<]*)</w:t>|<w:tab\s*/>|<w:br\s*/>|</w:p>');
    for (final m in pattern.allMatches(xml)) {
      final run = m.group(1);
      if (run != null) {
        b.write(_unescapeXml(run));
      } else if (m.group(0)!.startsWith('<w:tab')) {
        b.write('\t');
      } else {
        b.write('\n');
      }
    }
    return b.toString();
  }

  static String _unescapeXml(String s) => s
      .replaceAllMapped(RegExp(r'&#(x[0-9a-fA-F]+|[0-9]+);'), (m) {
        final v = m.group(1)!;
        final code = v.startsWith('x') ? int.tryParse(v.substring(1), radix: 16) : int.tryParse(v);
        return code == null || code > 0x10FFFF ? '' : String.fromCharCode(code);
      })
      .replaceAll('&lt;', '<')
      .replaceAll('&gt;', '>')
      .replaceAll('&quot;', '"')
      .replaceAll('&apos;', "'")
      .replaceAll('&amp;', '&');

  /// Drops control characters and collapses runs of blank space.
  static String normalize(String text) => text
      .replaceAll(RegExp(r'[\x00-\x08\x0B\x0C\x0E-\x1F\x7F]'), ' ')
      .replaceAll(RegExp(r'[ \t]+'), ' ')
      .replaceAll(RegExp(r' *\r?\n *'), '\n')
      .replaceAll(RegExp(r'\n{3,}'), '\n\n')
      .trim();

  /// Masks email addresses and phone numbers (9+ digits, so year ranges such
  /// as "2019 - 2023" and grades are left alone). A number may end a
  /// sentence ("call 0812 3456 7890."), but one that is part of a decimal or
  /// version ("3.85", "1.2.3") is not a phone number. Public for tests.
  static String redactContacts(String text) => text
      .replaceAll(RegExp(r'[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}'), '[email]')
      .replaceAllMapped(RegExp(r'(?<![\w/-])(?<!\d\.)\+?\d[\d \t().-]{7,}\d(?![\w/-])(?!\.\d)'), (m) {
        final digits = m.group(0)!.replaceAll(RegExp(r'\D'), '').length;
        return digits >= 9 ? '[phone]' : m.group(0)!;
      });
}
