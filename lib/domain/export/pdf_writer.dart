/// A PDF for a set of sections, with Roboto embedded so accents and Greek or
/// Cyrillic letters come out right.
library;

import 'dart:typed_data';

import 'package:image/image.dart' as img;
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../format/entity_ref.dart';
import '../format/markdown/model.dart';
import 'export_core.dart';

/// The four Roboto files, as read from the app's assets.
class PdfFonts {
  /// Creates the set.
  const PdfFonts({
    required this.regular,
    required this.bold,
    required this.italic,
    required this.boldItalic,
  });

  /// Regular.
  final Uint8List regular;

  /// Bold.
  final Uint8List bold;

  /// Italic.
  final Uint8List italic;

  /// Bold italic.
  final Uint8List boldItalic;
}

ByteData _data(Uint8List bytes) =>
    ByteData.view(bytes.buffer, bytes.offsetInBytes, bytes.lengthInBytes);

/// Shrinks big pictures so the PDF stays a sensible size; null if unreadable.
Uint8List? _prepare(Uint8List bytes) {
  try {
    final decoded = img.decodeImage(bytes);
    if (decoded == null) return null;
    final fitted = decoded.width > 1400
        ? img.copyResize(decoded, width: 1400)
        : decoded;
    return fitted.hasAlpha
        ? Uint8List.fromList(img.encodePng(fitted))
        : Uint8List.fromList(img.encodeJpg(fitted, quality: 85));
  } on Object {
    return null;
  }
}

/// Builds the PDF.
///
/// [compress] is on in the app. Tests turn it off so they can read the text
/// back out of the file.
Future<Uint8List> buildPdf({
  required String title,
  required String attribution,
  required List<ExportSection> sections,
  required PdfFonts fonts,
  required Uint8List? Function(String path) readAsset,
  required String? Function(EntityRef ref) nameOf,
  bool compress = true,
}) async {
  for (final decorate in [true, false]) {
    try {
      return await _build(
        title: title,
        attribution: attribution,
        sections: sections,
        fonts: fonts,
        readAsset: readAsset,
        nameOf: nameOf,
        compress: compress,
        decorate: decorate,
      );
    } on PdfTooBigPageException {
      // A boxed paragraph taller than a page cannot be split. Try again
      // without boxes.
      if (!decorate) rethrow;
    }
  }
  throw StateError('unreachable');
}

Future<Uint8List> _build({
  required String title,
  required String attribution,
  required List<ExportSection> sections,
  required PdfFonts fonts,
  required Uint8List? Function(String path) readAsset,
  required String? Function(EntityRef ref) nameOf,
  required bool compress,
  required bool decorate,
}) async {
  final regular = pw.Font.ttf(_data(fonts.regular));
  final theme = pw.ThemeData.withFont(
    base: regular,
    bold: pw.Font.ttf(_data(fonts.bold)),
    italic: pw.Font.ttf(_data(fonts.italic)),
    boldItalic: pw.Font.ttf(_data(fonts.boldItalic)),
  );
  final doc = pw.Document(
    compress: compress,
    title: title,
    author: '',
    creator: 'Campaign Forge',
    producer: 'Campaign Forge',
    theme: theme,
  );

  pw.TextSpan span(Inline i) {
    if (i is HardBreak) return const pw.TextSpan(text: '\n');
    final m = i.marks;
    final text = switch (i) {
      TextRun(:final text) => text,
      WikiLink() => linkLabel(i, nameOf),
      HardBreak() => '\n',
    };
    return pw.TextSpan(
      text: text,
      style: pw.TextStyle(
        fontWeight: m.bold ? pw.FontWeight.bold : null,
        fontStyle: m.italic ? pw.FontStyle.italic : null,
        decoration: m.strike ? pw.TextDecoration.lineThrough : null,
        color: m.href != null ? PdfColors.blue800 : null,
      ),
    );
  }

  pw.Widget rich(
    List<Inline> inlines, {
    double size = 11,
    bool bold = false,
    double? gap,
  }) => pw.Padding(
    padding: pw.EdgeInsets.only(bottom: gap ?? 6),
    child: pw.RichText(
      text: pw.TextSpan(
        style: pw.TextStyle(
          fontSize: size,
          lineSpacing: 2,
          fontWeight: bold ? pw.FontWeight.bold : null,
        ),
        children: [for (final i in inlines) span(i)],
      ),
    ),
  );

  // Boxes go on each piece separately so long content can still split.
  pw.Widget boxed(pw.Widget child, PdfColor bar, PdfColor? fill) => decorate
      ? pw.Container(
          padding: const pw.EdgeInsets.only(left: 10, top: 2, bottom: 2),
          decoration: pw.BoxDecoration(
            color: fill,
            border: pw.Border(left: pw.BorderSide(color: bar, width: 3)),
          ),
          child: child,
        )
      : child;

  List<pw.Widget> blockWidgets(Block b, {int indent = 0}) {
    switch (b) {
      case Paragraph(:final inlines):
        return [
          pw.Padding(
            padding: pw.EdgeInsets.only(left: indent * 14.0),
            child: rich(inlines),
          ),
        ];
      case Heading(:final level, :final inlines):
        // Section titles are the largest; Markdown headings sit below them.
        final size = switch (level) {
          1 => 16.0,
          2 => 14.0,
          _ => 12.0,
        };
        return [pw.SizedBox(height: 4), rich(inlines, size: size, bold: true)];
      case ListBlock(:final items, :final ordered, :final start):
        final out = <pw.Widget>[];
        for (var n = 0; n < items.length; n++) {
          final item = items[n];
          final marker = ordered
              ? '${start + n}.'
              : switch (item.checked) {
                  true => '[x]',
                  false => '[ ]',
                  null => '-',
                };
          out.add(
            pw.Padding(
              padding: pw.EdgeInsets.only(left: indent * 14.0 + 8),
              child: pw.Row(
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: [
                  pw.SizedBox(
                    width: 18,
                    child: pw.Text(
                      marker,
                      style: const pw.TextStyle(fontSize: 11),
                    ),
                  ),
                  pw.Expanded(child: rich(item.inlines, gap: 3)),
                ],
              ),
            ),
          );
          for (final child in item.children) {
            out.addAll(blockWidgets(child, indent: indent + 1));
          }
        }
        return out;
      case Quote(:final children):
        return [
          for (final c in children)
            for (final w in blockWidgets(c, indent: indent))
              boxed(w, PdfColors.deepPurple200, null),
        ];
      case DmBlock(:final children):
        return [
          boxed(
            rich(
              [const TextRun('DM only', Marks(bold: true))],
              size: 9,
              gap: 2,
            ),
            PdfColors.orange800,
            PdfColors.orange50,
          ),
          for (final c in children)
            for (final w in blockWidgets(c, indent: indent))
              boxed(w, PdfColors.orange800, PdfColors.orange50),
        ];
      case CodeBlock(:final code):
        return [
          pw.Container(
            color: PdfColors.grey200,
            padding: const pw.EdgeInsets.all(6),
            margin: const pw.EdgeInsets.only(bottom: 6),
            child: pw.Text(code, style: const pw.TextStyle(fontSize: 9)),
          ),
        ];
      case Divider():
        return [pw.Divider()];
      case ImageBlock(:final path):
        final raw = readAsset(path);
        final bytes = raw == null ? null : _prepare(raw);
        if (bytes == null) {
          return [
            rich([
              const TextRun('[picture not available]', Marks(italic: true)),
            ]),
          ];
        }
        return [
          pw.Padding(
            padding: const pw.EdgeInsets.only(bottom: 6),
            child: pw.Image(
              pw.MemoryImage(bytes),
              height: 260,
              fit: pw.BoxFit.contain,
              alignment: pw.Alignment.centerLeft,
              dpi: 144,
            ),
          ),
        ];
    }
  }

  doc.addPage(
    pw.MultiPage(
      pageFormat: PdfPageFormat.a4,
      margin: const pw.EdgeInsets.all(48),
      footer: (context) => pw.Align(
        alignment: pw.Alignment.centerRight,
        child: pw.Text(
          '${context.pageNumber}',
          style: const pw.TextStyle(fontSize: 9, color: PdfColors.grey700),
        ),
      ),
      build: (context) => [
        // One entry needs no cover page: its own heading is the title.
        if (sections.length != 1) ...[
          rich([TextRun(title)], size: 24, bold: true, gap: 14),
          rich([const TextRun('Contents', Marks(bold: true))], size: 13),
          for (final s in sections) rich([TextRun(s.title)], gap: 2),
        ],
        for (final s in sections) ...[
          if (sections.length != 1) pw.NewPage(),
          pw.NewPage(),
          rich([TextRun(s.title)], size: 20, bold: true, gap: 10),
          for (final b in s.blocks) ...blockWidgets(b),
        ],
        if (attribution.trim().isNotEmpty) ...[
          pw.SizedBox(height: 24),
          pw.Divider(),
          pw.Paragraph(
            text: attribution.trim(),
            style: const pw.TextStyle(fontSize: 9),
          ),
        ],
      ],
    ),
  );
  return doc.save();
}
