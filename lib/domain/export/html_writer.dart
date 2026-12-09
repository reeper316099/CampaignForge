/// One self-contained HTML page for a set of sections.
///
/// No scripts and no outside requests: the page's security policy forbids both.
/// Pictures are embedded, so the file can be sent on its own.
library;

import 'dart:convert';
import 'dart:typed_data';

import '../format/entity_ref.dart';
import '../format/markdown/model.dart';
import 'export_core.dart';

/// Escapes text for HTML content and attribute values.
String escapeHtml(String text) => text
    .replaceAll('&', '&amp;')
    .replaceAll('<', '&lt;')
    .replaceAll('>', '&gt;')
    .replaceAll('"', '&quot;')
    .replaceAll("'", '&#39;');

String? _mime(Uint8List bytes) {
  if (bytes.length > 8 && bytes[0] == 0x89 && bytes[1] == 0x50) {
    return 'image/png';
  }
  if (bytes.length > 3 && bytes[0] == 0xFF && bytes[1] == 0xD8) {
    return 'image/jpeg';
  }
  if (bytes.length > 6 && bytes[0] == 0x47 && bytes[1] == 0x49) {
    return 'image/gif';
  }
  if (bytes.length > 12 &&
      bytes[0] == 0x52 &&
      bytes[8] == 0x57 &&
      bytes[9] == 0x45) {
    return 'image/webp';
  }
  return null;
}

const String _style = '''
body{font-family:system-ui,-apple-system,"Segoe UI",Roboto,sans-serif;line-height:1.55;max-width:46rem;margin:2rem auto;padding:0 1rem;color:#1d1b20;background:#fff}
h1{margin-top:2.5rem}h1,h2,h3,h4{line-height:1.25}
blockquote{margin:1rem 0;padding:.1rem 1rem;border-left:4px solid #8a7fb5;background:#f3f0fa}
blockquote.dm{border-left-color:#b3541e;background:#fbf0e8}
blockquote.dm::before{content:"DM only";font-weight:700;font-size:.8rem;text-transform:uppercase}
img{max-width:100%;height:auto}code,pre{font-family:ui-monospace,Menlo,Consolas,monospace;background:#f2f2f2}
pre{padding:.75rem;overflow:auto}nav ul{columns:2}footer{margin-top:3rem;border-top:1px solid #aaa;padding-top:1rem;font-size:.85rem}
@media (prefers-color-scheme:dark){body{background:#17151c;color:#ece8f2}blockquote{background:#25212e}blockquote.dm{background:#33241b}code,pre{background:#26232d}a{color:#b9a8ff}}
@media print{section{page-break-before:always}nav{page-break-after:always}}
''';

/// Renders [sections] as one page.
String renderHtml({
  required String title,
  required String attribution,
  required List<ExportSection> sections,
  required Uint8List? Function(String path) readAsset,
  required String? Function(EntityRef ref) nameOf,
  required Set<EntityRef> linkable,
  Map<EntityRef, String> anchors = const {},
}) {
  final out = StringBuffer()
    ..writeln('<!DOCTYPE html>')
    ..writeln('<html lang="en"><head><meta charset="utf-8">')
    ..writeln(
      '<meta http-equiv="Content-Security-Policy" '
      'content="default-src \'none\'; img-src data:; style-src \'unsafe-inline\'">',
    )
    ..writeln(
      '<meta name="viewport" content="width=device-width, initial-scale=1">',
    )
    ..writeln('<title>${escapeHtml(title)}</title>')
    ..writeln('<style>$_style</style></head><body>')
    ..writeln('<h1>${escapeHtml(title)}</h1>');

  String inline(Inline i) {
    var text = switch (i) {
      TextRun(:final text) => escapeHtml(text),
      HardBreak() => '<br>',
      WikiLink() => () {
        final label = escapeHtml(linkLabel(i, nameOf));
        final anchor = anchors[i.ref];
        return linkable.contains(i.ref) && anchor != null
            ? '<a href="#${escapeHtml(anchor)}">$label</a>'
            : label;
      }(),
    };
    final m = i.marks;
    if (i is HardBreak) return text;
    if (m.code) text = '<code>$text</code>';
    if (m.bold) text = '<strong>$text</strong>';
    if (m.italic) text = '<em>$text</em>';
    if (m.strike) text = '<s>$text</s>';
    final href = m.href;
    if (href != null && _safeHref(href)) {
      text =
          '<a href="${escapeHtml(href)}" rel="noopener noreferrer">$text</a>';
    }
    return text;
  }

  String inlines(List<Inline> list) => list.map(inline).join();

  void block(Block b, int depth) {
    switch (b) {
      case Paragraph(:final inlines):
        out.writeln('<p>${_inlineList(inlines, inline)}</p>');
      case Heading(:final level, :final inlines):
        // The section title is h2, so Markdown headings start at h3.
        final n = (level + 2).clamp(3, 6);
        out.writeln('<h$n>${_inlineList(inlines, inline)}</h$n>');
      case ListBlock(:final items, :final ordered, :final start):
        final tag = ordered ? 'ol' : 'ul';
        out.writeln('<$tag${ordered && start != 1 ? ' start="$start"' : ''}>');
        for (final item in items) {
          final box = switch (item.checked) {
            true => '&#9745; ',
            false => '&#9744; ',
            null => '',
          };
          out.write('<li>$box${inlines(item.inlines)}');
          for (final child in item.children) {
            block(child, depth + 1);
          }
          out.writeln('</li>');
        }
        out.writeln('</$tag>');
      case Quote(:final children):
        out.writeln('<blockquote>');
        for (final c in children) {
          block(c, depth + 1);
        }
        out.writeln('</blockquote>');
      case DmBlock(:final children):
        out.writeln('<blockquote class="dm">');
        for (final c in children) {
          block(c, depth + 1);
        }
        out.writeln('</blockquote>');
      case CodeBlock(:final code):
        out.writeln('<pre><code>${escapeHtml(code)}</code></pre>');
      case Divider():
        out.writeln('<hr>');
      case ImageBlock(:final path, :final alt):
        final bytes = readAsset(path);
        final mime = bytes == null ? null : _mime(bytes);
        if (bytes == null || mime == null) {
          out.writeln('<p><em>[picture not available]</em></p>');
        } else {
          out.writeln(
            '<p><img alt="${escapeHtml(alt)}" '
            'src="data:$mime;base64,${base64.encode(bytes)}"></p>',
          );
        }
    }
  }

  if (sections.length > 1) {
    out.writeln('<nav><h2>Contents</h2><ul>');
    for (final s in sections) {
      out.writeln(
        '<li><a href="#${escapeHtml(s.anchor)}">${escapeHtml(s.title)}</a></li>',
      );
    }
    out.writeln('</ul></nav>');
  }
  for (final s in sections) {
    out
      ..writeln('<section id="${escapeHtml(s.anchor)}">')
      ..writeln('<h2>${escapeHtml(s.title)}</h2>');
    for (final b in s.blocks) {
      block(b, 0);
    }
    out.writeln('</section>');
  }
  if (attribution.trim().isNotEmpty) {
    out.writeln('<footer><p>${escapeHtml(attribution.trim())}</p></footer>');
  }
  out.writeln('</body></html>');
  return out.toString();
}

String _inlineList(List<Inline> list, String Function(Inline) render) =>
    list.map(render).join();

bool _safeHref(String href) {
  final uri = Uri.tryParse(href);
  return uri != null &&
      const {'http', 'https', 'mailto'}.contains(uri.scheme.toLowerCase());
}
