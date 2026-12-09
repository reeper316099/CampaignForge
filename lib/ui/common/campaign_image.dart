/// Shows a picture from the campaign folder, after the safety checks. It is the
/// only way the app draws user images, so nothing can come from the network.
library;

import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';

import '../../data/campaign_files.dart';
import '../../data/campaign_images.dart';
import '../theme/tokens.dart';

/// A picture at [path], or a labelled placeholder.
class CampaignImage extends StatefulWidget {
  /// Creates the widget.
  const CampaignImage({
    required this.files,
    required this.path,
    this.thumbnail = true,
    this.fit = BoxFit.cover,
    this.label = '',
    super.key,
  });

  /// The campaign folder.
  final CampaignFiles files;

  /// Path under `assets/`.
  final String path;

  /// Use the small cached copy.
  final bool thumbnail;

  /// How to fill the space.
  final BoxFit fit;

  /// Description for screen readers.
  final String label;

  @override
  State<CampaignImage> createState() => _CampaignImageState();
}

class _CampaignImageState extends State<CampaignImage> {
  late Future<Uint8List?> _bytes = _load();

  Future<Uint8List?> _load() async => widget.thumbnail
      ? readThumbnail(widget.files, widget.path)
      : readImage(widget.files, widget.path);

  @override
  void didUpdateWidget(CampaignImage old) {
    super.didUpdateWidget(old);
    if (old.path != widget.path ||
        old.thumbnail != widget.thumbnail ||
        old.files.root != widget.files.root) {
      _bytes = _load();
    }
  }

  Widget _placeholder(BuildContext context, IconData icon, String meaning) =>
      ColoredBox(
        color: ForgeTokens.of(context).surface2,
        child: Center(child: Icon(icon, semanticLabel: meaning)),
      );

  @override
  Widget build(BuildContext context) => FutureBuilder<Uint8List?>(
    future: _bytes,
    builder: (context, snapshot) {
      final bytes = snapshot.data;
      if (snapshot.connectionState != ConnectionState.done) {
        return _placeholder(context, Icons.image_outlined, 'Loading image');
      }
      if (bytes == null) {
        return _placeholder(
          context,
          Icons.broken_image_outlined,
          'Image missing or not allowed: ${widget.path}',
        );
      }
      return Image.memory(
        bytes,
        fit: widget.fit,
        semanticLabel: widget.label.isEmpty ? widget.path : widget.label,
        gaplessPlayback: true,
        errorBuilder: (context, _, _) => _placeholder(
          context,
          Icons.broken_image_outlined,
          'Image could not be shown',
        ),
      );
    },
  );
}
