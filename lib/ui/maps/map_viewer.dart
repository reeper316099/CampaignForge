/// The map screen: pan and zoom the picture, see pins, and (when editing) add,
/// drag, relabel, link, hide and delete them.
library;

import 'dart:async';
import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';

import '../../data/campaign_files.dart';
import '../../data/campaign_images.dart';
import '../../domain/format/entity_ref.dart';
import '../../domain/maps/pins.dart';
import '../common/empty_state.dart';
import '../theme/tokens.dart';
import 'pin_layer.dart';
import 'pin_tray.dart';

/// A choice in the "linked entry" list.
typedef LinkChoice = ({EntityRef ref, String name});

/// What a pin's card shows about the entry it links to.
typedef LinkSummary = ({String name, String summary})?;

/// The viewer. Pins come in and go out through [onPinsChanged]; this widget
/// never writes files itself.
class MapPane extends StatefulWidget {
  /// Creates the viewer.
  const MapPane({
    required this.files,
    required this.imagePath,
    required this.pins,
    required this.summaryOf,
    required this.choices,
    required this.onOpen,
    this.onCreateStub,
    this.onPinsChanged,
    this.onChooseImage,
    super.key,
  });

  /// The campaign folder.
  final CampaignFiles files;

  /// Path of the picture under `assets/`, if the map has one.
  final String? imagePath;

  /// Pins to show, in file order.
  final List<MapPin> pins;

  /// Name and summary of the entry a pin links to.
  final LinkSummary Function(String ref) summaryOf;

  /// Entries a pin can be linked to.
  final List<LinkChoice> Function() choices;

  /// Opens an entry.
  final void Function(EntityRef ref) onOpen;

  /// Makes the placeholder entry for a pin whose target is missing. Null
  /// hides the button (read-only views).
  final void Function(EntityRef ref)? onCreateStub;

  /// Called with the new pin list after every change. Null means read only
  /// (the players' preview).
  final void Function(List<MapPin> pins)? onPinsChanged;

  /// Lets the user pick the picture. Null hides the button.
  final VoidCallback? onChooseImage;

  @override
  State<MapPane> createState() => _MapPaneState();
}

class _MapPaneState extends State<MapPane> {
  final _transform = TransformationController();
  final _sceneKey = GlobalKey();
  late Future<Size?> _size = _load();
  Size? _view;
  Size? _picture;
  bool _fitted = false;
  bool _editing = false;
  int? _selected;
  int? _dragging;
  Pt? _dragAt;

  bool get _editable => widget.onPinsChanged != null;

  Future<Size?> _load() async {
    final path = widget.imagePath;
    if (path == null) return null;
    final Uint8List? bytes;
    try {
      bytes = readImage(widget.files, path);
    } on Object {
      return null;
    }
    if (bytes == null) return null;
    try {
      final image = await decodeImageFromList(bytes);
      final size = Size(image.width.toDouble(), image.height.toDouble());
      image.dispose();
      return size;
    } on Object {
      return null;
    }
  }

  @override
  void didUpdateWidget(MapPane old) {
    super.didUpdateWidget(old);
    if (old.imagePath != widget.imagePath) {
      _fitted = false;
      _size = _load();
    }
  }

  @override
  void dispose() {
    _transform.dispose();
    super.dispose();
  }

  MapTransform get _t {
    final m = _transform.value;
    return MapTransform(
      // Not getMaxScaleOnAxis: the z axis stays 1 and would hide any zoom
      // below 1.
      scale: m.storage[0],
      dx: m.storage[12],
      dy: m.storage[13],
    );
  }

  void _apply(MapTransform t) {
    _transform.value = Matrix4.identity()
      ..translateByDouble(t.dx, t.dy, 0, 1)
      ..scaleByDouble(t.scale, t.scale, 1, 1);
  }

  void _fit() {
    final v = _view;
    final p = _picture;
    if (v == null || p == null) return;
    _apply(fitTransform(v.width, v.height, p.width, p.height));
  }

  void _zoom(double factor) {
    final v = _view;
    if (v == null) return;
    _apply(zoomAbout(_t, (x: v.width / 2, y: v.height / 2), factor));
  }

  void _change(List<MapPin> pins) => widget.onPinsChanged?.call(pins);

  void _replace(int index, MapPin pin) {
    final next = [...widget.pins];
    next[index] = pin;
    _change(next);
  }

  /// Adds a pin where the user clicked and opens its editor.
  Future<void> _addAt(Offset scene) async {
    final p = _picture;
    if (p == null || !_editing) return;
    final at = const MapTransform().screenToPin(
      (x: scene.dx, y: scene.dy),
      p.width,
      p.height,
    );
    if (at == null) return;
    final index = widget.pins.length;
    final pin = MapPin(label: 'New pin', x: at.x, y: at.y);
    _change([...widget.pins, pin]);
    setState(() => _selected = index);
    await _openEditor(index, isNew: true, pin: pin);
  }

  Future<void> _openEditor(int index, {bool isNew = false, MapPin? pin}) async {
    final editing =
        pin ?? (index < widget.pins.length ? widget.pins[index] : null);
    if (editing == null) return;
    final result = await showDialog<_EditResult>(
      context: context,
      builder: (_) =>
          _PinDialog(pin: editing, choices: widget.choices(), isNew: isNew),
    );
    if (!mounted) return;
    setState(() => _selected = null);
    if (index >= widget.pins.length) return;
    switch (result) {
      case _Save(:final pin):
        _replace(index, pin);
      case _Delete():
        _change([...widget.pins]..removeAt(index));
      case null:
        // Cancelling a brand new pin takes it away again.
        if (isNew) _change([...widget.pins]..removeAt(index));
    }
  }

  Future<void> _showCard(int index) async {
    final pin = widget.pins[index];
    final linked = pin.ref == null ? null : widget.summaryOf(pin.ref!);
    final target = pin.ref == null ? null : EntityRef.tryParse(pin.ref!);
    final choice = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(pin.label),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (pin.note.isNotEmpty) Text(pin.note),
            if (linked != null) ...[
              const SizedBox(height: 8),
              Text(linked.name, style: Theme.of(context).textTheme.titleSmall),
              if (linked.summary.isNotEmpty) Text(linked.summary),
            ] else if (pin.ref != null) ...[
              const SizedBox(height: 8),
              Text('${pin.ref} (missing)'),
            ],
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop('close'),
            child: const Text('Close'),
          ),
          if (linked == null && target != null && widget.onCreateStub != null)
            FilledButton(
              onPressed: () => Navigator.of(context).pop('stub'),
              child: const Text('Create stub'),
            ),
          if (linked != null && target != null)
            FilledButton(
              onPressed: () => Navigator.of(context).pop('open'),
              child: const Text('Open'),
            ),
        ],
      ),
    );
    if (target == null) return;
    if (choice == 'open') widget.onOpen(target);
    if (choice == 'stub') widget.onCreateStub?.call(target);
  }

  void _onPinTap(int i) {
    if (_editing) {
      setState(() => _selected = i);
      unawaited(_openEditor(i));
    } else {
      unawaited(_showCard(i));
    }
  }

  void _dragUpdate(int i, Offset delta, Size picture) {
    final pin = widget.pins[i];
    final from = _dragAt ?? (x: pin.x!, y: pin.y!);
    setState(() {
      _dragging = i;
      _dragAt = dragPin(
        from,
        delta.dx,
        delta.dy,
        _t.scale,
        picture.width,
        picture.height,
      );
    });
  }

  void _dragEnd(int i) {
    final at = _dragAt;
    setState(() {
      _dragging = null;
      _dragAt = null;
    });
    if (at != null && i < widget.pins.length) {
      _replace(i, widget.pins[i].copyWith(x: at.x, y: at.y));
    }
  }

  /// Puts a tray pin where it was dropped.
  void _drop(int index, Offset global) {
    final box = _sceneKey.currentContext?.findRenderObject();
    final p = _picture;
    if (box is! RenderBox || p == null || index >= widget.pins.length) return;
    final local = box.globalToLocal(global);
    final at = const MapTransform().screenToPin(
      (x: local.dx, y: local.dy),
      p.width,
      p.height,
    );
    if (at != null) {
      _replace(index, widget.pins[index].copyWith(x: at.x, y: at.y));
    }
  }

  void _placeCentre(int index) =>
      _replace(index, widget.pins[index].copyWith(x: 0.5, y: 0.5));

  Widget _toolbar() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 4),
      child: Wrap(
        spacing: 8,
        runSpacing: 4,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          IconButton(
            tooltip: 'Zoom in',
            icon: const Icon(Icons.zoom_in),
            onPressed: () => _zoom(1.5),
          ),
          IconButton(
            tooltip: 'Zoom out',
            icon: const Icon(Icons.zoom_out),
            onPressed: () => _zoom(1 / 1.5),
          ),
          IconButton(
            tooltip: 'Fit the whole map',
            icon: const Icon(Icons.fit_screen),
            onPressed: _fit,
          ),
          if (_editable) ...[
            FilterChip(
              avatar: const Icon(Icons.edit_location_alt, size: 18),
              label: const Text('Edit pins'),
              selected: _editing,
              onSelected: (on) => setState(() => _editing = on),
            ),
            if (widget.onChooseImage != null)
              TextButton.icon(
                icon: const Icon(Icons.image_outlined),
                label: Text(
                  widget.imagePath == null
                      ? 'Choose picture…'
                      : 'Change picture…',
                ),
                onPressed: widget.onChooseImage,
              ),
            if (_editing)
              Text(
                'Click the picture to add a pin. Drag a pin to move it.',
                style: Theme.of(context).textTheme.bodySmall,
              ),
          ],
        ],
      ),
    );
  }

  Widget _scene(Size picture) {
    final bytes = readImage(widget.files, widget.imagePath!);
    return ListenableBuilder(
      listenable: _transform,
      builder: (context, _) {
        final scale = _t.scale;
        final marks = <(MapPin, Widget)>[
          for (final (i, pin) in widget.pins.indexed)
            if (pin.placed)
              (
                _dragging == i && _dragAt != null
                    ? pin.copyWith(x: _dragAt!.x, y: _dragAt!.y)
                    : pin,
                PinMarker(
                  key: ValueKey('pin-$i'),
                  pin: pin,
                  selected: _selected == i || _dragging == i,
                  onTap: () => _onPinTap(i),
                  onPanUpdate: _editing
                      ? (d) => _dragUpdate(i, d, picture)
                      : null,
                  onPanEnd: _editing ? () => _dragEnd(i) : null,
                ),
              ),
        ];
        return GestureDetector(
          key: _sceneKey,
          onTapUp: _editing ? (d) => unawaited(_addAt(d.localPosition)) : null,
          child: SizedBox(
            width: picture.width,
            height: picture.height,
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                Positioned.fill(
                  child: bytes == null
                      ? const SizedBox.shrink()
                      : Image.memory(
                          bytes,
                          fit: BoxFit.fill,
                          gaplessPlayback: true,
                          filterQuality: FilterQuality.medium,
                          semanticLabel: 'Map picture',
                        ),
                ),
                Positioned.fill(
                  child: PinLayer(
                    width: picture.width,
                    height: picture.height,
                    scale: scale,
                    pins: marks,
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _picturePane() => FutureBuilder<Size?>(
    future: _size,
    builder: (context, snapshot) {
      if (snapshot.connectionState != ConnectionState.done) {
        return const Center(child: CircularProgressIndicator());
      }
      final picture = snapshot.data;
      if (picture == null) {
        return EmptyState(
          icon: Icons.map_outlined,
          title: widget.imagePath == null
              ? 'No picture for this map yet'
              : 'The map picture is missing or not allowed',
          message: _editable
              ? 'Pins can still be listed and edited on the right.'
              : null,
          action: widget.onChooseImage == null
              ? null
              : FilledButton.icon(
                  icon: const Icon(Icons.image_outlined),
                  label: const Text('Choose picture…'),
                  onPressed: widget.onChooseImage,
                ),
        );
      }
      _picture = picture;
      return DragTarget<int>(
        onAcceptWithDetails: (d) => _drop(d.data, d.offset),
        builder: (context, _, _) => LayoutBuilder(
          builder: (context, box) {
            _view = Size(box.maxWidth, box.maxHeight);
            if (!_fitted) {
              _fitted = true;
              WidgetsBinding.instance.addPostFrameCallback((_) {
                if (mounted) _fit();
              });
            }
            return ClipRect(
              child: InteractiveViewer(
                transformationController: _transform,
                constrained: false,
                minScale: 0.05,
                maxScale: 16,
                boundaryMargin: EdgeInsets.all(
                  (picture.width > picture.height
                      ? picture.width
                      : picture.height),
                ),
                child: _scene(picture),
              ),
            );
          },
        ),
      );
    },
  );

  @override
  Widget build(BuildContext context) {
    final t = ForgeTokens.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _toolbar(),
        Expanded(
          child: LayoutBuilder(
            builder: (context, box) {
              final picture = Container(
                margin: const EdgeInsets.fromLTRB(12, 0, 12, 8),
                decoration: BoxDecoration(
                  color: t.surface2,
                  border: Border.all(color: t.border),
                ),
                child: _picturePane(),
              );
              final tray = PinTray(
                pins: widget.pins,
                editing: _editing,
                nameOf: (ref) => widget.summaryOf(ref)?.name,
                onSelect: (i) => _editing
                    ? unawaited(_openEditor(i))
                    : unawaited(_showCard(i)),
                onPlaceCentre: _placeCentre,
              );
              // On a narrow window the pin list goes under the picture, so
              // the picture keeps most of the room.
              return box.maxWidth >= 720
                  ? Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Expanded(child: picture),
                        SizedBox(width: 260, child: tray),
                      ],
                    )
                  : Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Expanded(flex: 3, child: picture),
                        Expanded(child: tray),
                      ],
                    );
            },
          ),
        ),
      ],
    );
  }
}

sealed class _EditResult {
  const _EditResult();
}

final class _Save extends _EditResult {
  const _Save(this.pin);

  final MapPin pin;
}

final class _Delete extends _EditResult {
  const _Delete();
}

class _PinDialog extends StatefulWidget {
  const _PinDialog({
    required this.pin,
    required this.choices,
    required this.isNew,
  });

  final MapPin pin;
  final List<LinkChoice> choices;
  final bool isNew;

  @override
  State<_PinDialog> createState() => _PinDialogState();
}

class _PinDialogState extends State<_PinDialog> {
  late final _label = TextEditingController(text: widget.pin.label);
  late final _note = TextEditingController(text: widget.pin.note);
  late String? _ref = widget.pin.ref;
  late String _visibility = widget.pin.visibility;

  @override
  void dispose() {
    _label.dispose();
    _note.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final empty = _label.text.trim().isEmpty;
    return AlertDialog(
      title: Text(widget.isNew ? 'New pin' : 'Edit pin'),
      content: SizedBox(
        width: 380,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              TextField(
                controller: _label,
                autofocus: true,
                decoration: InputDecoration(
                  labelText: 'Label',
                  errorText: empty ? 'A pin needs a label' : null,
                ),
                onChanged: (_) => setState(() {}),
              ),
              const SizedBox(height: 12),
              DropdownMenu<String?>(
                key: const ValueKey('pin-link'),
                label: const Text('Linked entry'),
                expandedInsets: EdgeInsets.zero,
                enableFilter: true,
                requestFocusOnTap: true,
                initialSelection: _ref,
                dropdownMenuEntries: [
                  const DropdownMenuEntry(value: null, label: 'No link'),
                  for (final c in widget.choices)
                    DropdownMenuEntry(value: '${c.ref}', label: c.name),
                ],
                onSelected: (v) => _ref = v,
              ),
              const SizedBox(height: 12),
              SegmentedButton<String>(
                segments: const [
                  ButtonSegment(
                    value: pinDm,
                    icon: Icon(Icons.visibility_off),
                    label: Text('DM only'),
                  ),
                  ButtonSegment(
                    value: pinPlayers,
                    icon: Icon(Icons.visibility),
                    label: Text('Players'),
                  ),
                ],
                selected: {_visibility},
                onSelectionChanged: (v) =>
                    setState(() => _visibility = v.first),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _note,
                decoration: const InputDecoration(labelText: 'Note'),
              ),
            ],
          ),
        ),
      ),
      actions: [
        if (!widget.isNew)
          TextButton(
            onPressed: () => Navigator.of(context).pop(const _Delete()),
            child: const Text('Delete pin'),
          ),
        if (!widget.isNew && widget.pin.placed)
          TextButton(
            onPressed: () => Navigator.of(context).pop(
              _Save(
                widget.pin.copyWith(
                  label: _label.text.trim().isEmpty
                      ? widget.pin.label
                      : _label.text.trim(),
                  unplace: true,
                ),
              ),
            ),
            child: const Text('Take off map'),
          ),
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: empty
              ? null
              : () => Navigator.of(context).pop(
                  _Save(
                    widget.pin.copyWith(
                      label: _label.text.trim(),
                      ref: _ref,
                      clearRef: _ref == null,
                      visibility: _visibility,
                      note: _note.text.trim(),
                    ),
                  ),
                ),
          child: const Text('Save pin'),
        ),
      ],
    );
  }
}
