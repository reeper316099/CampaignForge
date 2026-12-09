/// The Export dialog and the steps after it.
library;

import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/campaign_export.dart';
import '../../domain/export/export_core.dart';
import '../../domain/export/pdf_writer.dart';
import '../../domain/format/entity_ref.dart';
import '../campaign/campaign_controller.dart';

/// Reads the four Roboto files the PDF embeds.
Future<PdfFonts> loadPdfFonts() async {
  Future<Uint8List> load(String name) async {
    final data = await rootBundle.load('assets/fonts/Roboto-$name.ttf');
    return data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes);
  }

  return PdfFonts(
    regular: await load('Regular'),
    bold: await load('Bold'),
    italic: await load('Italic'),
    boldItalic: await load('BoldItalic'),
  );
}

/// Asks what to export and then does it.
///
/// [only] limits the export to one entry.
Future<void> startExport(
  BuildContext context,
  CampaignController campaign, {
  EntityRef? only,
}) async {
  final entry = only == null ? null : campaign.repo.index[only];
  final request = await showDialog<ExportRequest>(
    context: context,
    builder: (_) => _ExportDialog(
      title: entry == null ? 'Export campaign' : 'Export "${entry.name}"',
      only: only,
      canShare: entry == null || entry.playersCanSee,
    ),
  );
  if (request == null) return;
  await campaign.runExport(
    request,
    fonts: request.format == ExportFormat.pdf ? await loadPdfFonts() : null,
  );
}

class _ExportDialog extends StatefulWidget {
  const _ExportDialog({
    required this.title,
    required this.only,
    required this.canShare,
  });

  final String title;
  final EntityRef? only;
  final bool canShare;

  @override
  State<_ExportDialog> createState() => _ExportDialogState();
}

class _ExportDialogState extends State<_ExportDialog> {
  late ExportAudience _audience = widget.canShare
      ? ExportAudience.players
      : ExportAudience.dm;
  ExportFormat _format = ExportFormat.markdown;

  String get _formatHelp {
    final one = widget.only != null;
    return switch (_format) {
      ExportFormat.markdown =>
        one
            ? 'One Markdown file.'
            : 'A new folder of Markdown files you can open in any editor.',
      ExportFormat.html =>
        'One web page with the pictures inside it. Opens in any browser.',
      ExportFormat.pdf => 'A PDF for printing or sending.',
    };
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return AlertDialog(
      title: Text(widget.title),
      content: SizedBox(
        width: 460,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Who is it for?', style: text.titleSmall),
              const SizedBox(height: 8),
              SegmentedButton<ExportAudience>(
                segments: [
                  ButtonSegment(
                    value: ExportAudience.players,
                    label: const Text('Players'),
                    icon: const Icon(Icons.visibility_outlined),
                    enabled: widget.canShare,
                  ),
                  const ButtonSegment(
                    value: ExportAudience.dm,
                    label: Text('Me (GM)'),
                    icon: Icon(Icons.lock_outline),
                  ),
                ],
                selected: {_audience},
                onSelectionChanged: (s) => setState(() => _audience = s.first),
              ),
              const SizedBox(height: 8),
              Text(
                !widget.canShare
                    ? 'This entry is not shared with players yet, so only the GM copy is available.'
                    : _audience == ExportAudience.players
                    ? 'Only entries marked Players. DM notes, DM-only fields, DM-only pins and tags are removed, and links to anything else turn into "(hidden)".'
                    : 'Everything, including DM notes and DM-only entries.',
              ),
              const SizedBox(height: 16),
              Text('Format', style: text.titleSmall),
              const SizedBox(height: 8),
              SegmentedButton<ExportFormat>(
                segments: const [
                  ButtonSegment(
                    value: ExportFormat.markdown,
                    label: Text('Markdown'),
                  ),
                  ButtonSegment(
                    value: ExportFormat.html,
                    label: Text('Web page'),
                  ),
                  ButtonSegment(value: ExportFormat.pdf, label: Text('PDF')),
                ],
                selected: {_format},
                onSelectionChanged: (s) => setState(() => _format = s.first),
              ),
              const SizedBox(height: 8),
              Text(_formatHelp),
              const SizedBox(height: 8),
              const Text(
                'The rules attribution is added to every export. '
                'Nothing already on disk is replaced.',
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () => Navigator.of(context).pop(
            ExportRequest(
              audience: _audience,
              format: _format,
              only: widget.only,
            ),
          ),
          child: const Text('Export…'),
        ),
      ],
    );
  }
}
