import 'package:flutter/material.dart';

/// Asks for a locked PDF's password. Null when cancelled.
Future<String?> askPdfPassword(
  BuildContext context, {
  required String fileName,
  required String message,
}) => showDialog<String>(
  context: context,
  builder: (_) => _PdfPasswordDialog(fileName: fileName, message: message),
);

class _PdfPasswordDialog extends StatefulWidget {
  const _PdfPasswordDialog({required this.fileName, required this.message});
  final String fileName;
  final String message;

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
          decoration: const InputDecoration(labelText: 'PDF password'),
          onSubmitted: (v) => Navigator.pop(context, v),
        ),
      ],
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Cancel'),
      ),
      TextButton(
        onPressed: () => Navigator.pop(context, _text.text),
        child: const Text('Open'),
      ),
    ],
  );
}
