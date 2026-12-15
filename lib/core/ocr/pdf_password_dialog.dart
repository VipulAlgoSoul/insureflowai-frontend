import 'package:flutter/material.dart';

/// Asks for a locked PDF's password. Null when cancelled.
Future<String?> askPdfPassword(
  BuildContext context, {
  required String fileName,
  required String message,
  String fieldLabel = 'PDF password',
  String cancelLabel = 'Cancel',
  String openLabel = 'Open',
}) => showDialog<String>(
  context: context,
  builder:
      (_) => _PdfPasswordDialog(
        fileName: fileName,
        message: message,
        fieldLabel: fieldLabel,
        cancelLabel: cancelLabel,
        openLabel: openLabel,
      ),
);

class _PdfPasswordDialog extends StatefulWidget {
  const _PdfPasswordDialog({
    required this.fileName,
    required this.message,
    required this.fieldLabel,
    required this.cancelLabel,
    required this.openLabel,
  });
  final String fileName;
  final String message;
  final String fieldLabel;
  final String cancelLabel;
  final String openLabel;

  @override
  State<_PdfPasswordDialog> createState() => _PdfPasswordDialogState();
}

class _PdfPasswordDialogState extends State<_PdfPasswordDialog> {
  final _text = TextEditingController();

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(widget.fileName, overflow: TextOverflow.ellipsis),
    content: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(widget.message),
        const SizedBox(height: 12),
        TextField(
          controller: _text,
          autofocus: true,
          obscureText: true,
          decoration: InputDecoration(labelText: widget.fieldLabel),
          onSubmitted: (v) => Navigator.pop(context, v),
        ),
      ],
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: Text(widget.cancelLabel),
      ),
      TextButton(
        onPressed: () => Navigator.pop(context, _text.text),
        child: Text(widget.openLabel),
      ),
    ],
  );
}
