import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../../core/ocr/pdf_password_dialog.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/work_ui.dart';
import '../../subscriptions/presentation/subscription_screen.dart';
import '../data/ocr_repository.dart';
import 'ocr_scan_controller.dart';

/// OCR Scan: a document's text, read on this phone. The document and its text
/// never leave the device.
class OcrScanScreen extends StatelessWidget {
  const OcrScanScreen({super.key});

  @override
  Widget build(BuildContext context) => ChangeNotifierProvider(
    create:
        (c) => OcrScanController(repository: c.read<OcrRepository>())..load(),
    child: const _OcrScanView(),
  );
}

class _OcrScanView extends StatefulWidget {
  const _OcrScanView();

  @override
  State<_OcrScanView> createState() => _OcrScanViewState();
}

class _OcrScanViewState extends State<_OcrScanView> {
  bool _asking = false;

  void _maybeAskPassword(OcrScanController c) {
    final needed = c.passwordNeeded;
    final doc = c.document;
    if (needed == null || doc == null || _asking) return;
    _asking = true;
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      final password = await askPdfPassword(
        context,
        fileName: doc.name,
        message: needed.message,
      );
      _asking = false;
      if (!mounted) return;
      if (password == null || password.isEmpty) {
        c.cancelPassword();
      } else {
        await c.submitPassword(password);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final c = context.watch<OcrScanController>();
    _maybeAskPassword(c);
    final access = c.access;

    return WorkScaffold(
      asTab: false,
      title: 'OCR Scan',
      onRefresh: c.load,
      children: [
        const PageHeading(
          eyebrow: 'Tools',
          title: 'OCR Scan',
          subtitle:
              'Read the text of a policy, RC or any document. It is read on '
              'this phone: nothing is uploaded or stored.',
        ),
        const SizedBox(height: 18),
        if (c.isLoading && access == null)
          const Padding(
            padding: EdgeInsets.all(40),
            child: Center(child: CircularProgressIndicator()),
          )
        else if (access == null)
          EmptyStateCard(
            icon: Icons.cloud_off_outlined,
            title: 'Could not check access',
            message: c.error ?? 'Pull down to try again.',
            action: CoralButton(label: 'Try again', onPressed: c.load),
          )
        else if (!access.allowed)
          EmptyStateCard(
            icon: Icons.lock_outline,
            title:
                access.upgradeRequired
                    ? 'OCR is a premium feature'
                    : 'OCR is not available',
            message: access.message,
            action:
                access.upgradeRequired
                    ? CoralButton(
                      label: 'See plans',
                      onPressed:
                          () => Navigator.of(context).push(
                            MaterialPageRoute<void>(
                              builder: (_) => const SubscriptionScreen(),
                            ),
                          ),
                    )
                    : null,
          )
        else ...[
          _Actions(controller: c),
          if (!c.canRecogniseText) ...[
            const SizedBox(height: 12),
            const _Note(
              icon: Icons.info_outline,
              text:
                  'Photos and scanned PDFs are read in the Android and iOS '
                  'app. Here only PDFs with their own text can be read.',
            ),
          ],
          const SizedBox(height: 16),
          if (c.isReading)
            const WorkCard(
              child: Row(
                children: [
                  SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(strokeWidth: 2.4),
                  ),
                  SizedBox(width: 14),
                  Expanded(child: Text('Reading it on this phone…')),
                ],
              ),
            ),
          if (c.error case final error? when !c.isReading) ...[
            _Note(icon: Icons.error_outline, text: error, danger: true),
            const SizedBox(height: 12),
          ],
          if (c.result case final result? when !c.isReading)
            if (result.text.trim().isNotEmpty) _Result(controller: c),
        ],
      ],
    );
  }
}

class _Actions extends StatelessWidget {
  const _Actions({required this.controller});
  final OcrScanController controller;

  @override
  Widget build(BuildContext context) {
    final busy = controller.isReading;
    return Row(
      children: [
        Expanded(
          child: CoralButton(
            label: 'Scan with camera',
            icon: Icons.photo_camera_outlined,
            expand: true,
            onPressed: busy ? null : controller.scanWithCamera,
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: OutlinedButton.icon(
            onPressed: busy ? null : controller.pickFile,
            icon: const Icon(Icons.folder_outlined),
            label: const Text('Choose file'),
            style: OutlinedButton.styleFrom(
              minimumSize: const Size.fromHeight(48),
            ),
          ),
        ),
      ],
    );
  }
}

class _Result extends StatelessWidget {
  const _Result({required this.controller});
  final OcrScanController controller;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final result = controller.result!;
    final doc = controller.document;
    final how = switch (result.source) {
      'pdf_text' => "the PDF's own text",
      _ => 'text recognition',
    };
    final pages =
        result.truncated
            ? 'First ${result.pagesRead} of ${result.pageCount} pages'
            : '${result.pageCount} page${result.pageCount == 1 ? '' : 's'}';

    return WorkCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.description_outlined, color: colors.textMuted),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      doc?.name ?? 'Document',
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: colors.textMain,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    Text(
                      '$pages · $how',
                      style: TextStyle(color: colors.textMuted, fontSize: 12.5),
                    ),
                  ],
                ),
              ),
              IconButton(
                tooltip: 'Copy text',
                icon: const Icon(Icons.copy_rounded),
                onPressed: () async {
                  await Clipboard.setData(ClipboardData(text: result.text));
                  if (!context.mounted) return;
                  ScaffoldMessenger.of(
                    context,
                  ).showSnackBar(const SnackBar(content: Text('Text copied')));
                },
              ),
              IconButton(
                tooltip: 'Clear',
                icon: const Icon(Icons.close_rounded),
                onPressed: controller.clear,
              ),
            ],
          ),
          const Divider(height: 24),
          SelectableText(
            result.text,
            style: TextStyle(color: colors.textMain, height: 1.45),
          ),
        ],
      ),
    );
  }
}

class _Note extends StatelessWidget {
  const _Note({required this.icon, required this.text, this.danger = false});
  final IconData icon;
  final String text;
  final bool danger;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final tone = danger ? colors.danger : colors.textMuted;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: 18, color: tone),
        const SizedBox(width: 8),
        Expanded(child: Text(text, style: TextStyle(color: tone, height: 1.4))),
      ],
    );
  }
}
