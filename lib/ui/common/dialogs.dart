/// Small dialogs used in several places.
library;

import 'package:material_ui/material_ui.dart';

/// Asks for one line of text. Returns null if cancelled.
Future<String?> askText(
  BuildContext context, {
  required String title,
  required String label,
  required String confirm,
  String? Function(String value)? validate,
}) => showDialog<String>(
  context: context,
  builder: (context) => _TextDialog(title, label, confirm, validate),
);

class _TextDialog extends StatefulWidget {
  const _TextDialog(this.title, this.label, this.confirm, this.validate);

  final String title;
  final String label;
  final String confirm;
  final String? Function(String value)? validate;

  @override
  State<_TextDialog> createState() => _TextDialogState();
}

class _TextDialogState extends State<_TextDialog> {
  final _text = TextEditingController();
  String? _error;

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  void _submit() {
    final value = _text.text.trim();
    final error = value.isEmpty
        ? 'Type something first'
        : widget.validate?.call(value);
    if (error != null) {
      setState(() => _error = error);
      return;
    }
    Navigator.of(context).pop(value);
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(widget.title),
    content: SizedBox(
      width: 360,
      child: TextField(
        controller: _text,
        autofocus: true,
        decoration: InputDecoration(labelText: widget.label, errorText: _error),
        onSubmitted: (_) => _submit(),
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.of(context).pop(),
        child: const Text('Cancel'),
      ),
      FilledButton(onPressed: _submit, child: Text(widget.confirm)),
    ],
  );
}

/// Asks a yes/no question. With [typeToConfirm], the button stays disabled
/// until that exact text is typed.
Future<bool> askConfirm(
  BuildContext context, {
  required String title,
  required String message,
  required String confirm,
  String? typeToConfirm,
}) async =>
    await showDialog<bool>(
      context: context,
      builder: (context) =>
          _ConfirmDialog(title, message, confirm, typeToConfirm),
    ) ??
    false;

class _ConfirmDialog extends StatefulWidget {
  const _ConfirmDialog(
    this.title,
    this.message,
    this.confirm,
    this.typeToConfirm,
  );

  final String title;
  final String message;
  final String confirm;
  final String? typeToConfirm;

  @override
  State<_ConfirmDialog> createState() => _ConfirmDialogState();
}

class _ConfirmDialogState extends State<_ConfirmDialog> {
  String _typed = '';

  @override
  Widget build(BuildContext context) {
    final required = widget.typeToConfirm;
    final ready = required == null || _typed.trim() == required;
    return AlertDialog(
      title: Text(widget.title),
      content: SizedBox(
        width: 420,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(widget.message),
            if (required != null)
              Padding(
                padding: const EdgeInsets.only(top: 12),
                child: TextField(
                  autofocus: true,
                  decoration: InputDecoration(
                    labelText: 'Type "$required" to confirm',
                  ),
                  onChanged: (value) => setState(() => _typed = value),
                ),
              ),
          ],
        ),
      ),
      actions: [
        // Cancel gets focus, so Enter never destroys anything by accident.
        TextButton(
          autofocus: required == null,
          onPressed: () => Navigator.of(context).pop(false),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: ready ? () => Navigator.of(context).pop(true) : null,
          child: Text(widget.confirm),
        ),
      ],
    );
  }
}
