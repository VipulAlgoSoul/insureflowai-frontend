import 'package:flutter/material.dart';

import '../../../../core/theme/app_colors.dart';
import 'lashwana_brand.dart';

/// "How to use LashwanaAI": what it does and what to ask, opened from the
/// help button in the chat's header. Tapping an example asks it ([onAsk]);
/// null while the chat cannot take a message (no access yet).
Future<void> showLashwanaHelp(
  BuildContext context, {
  ValueChanged<String>? onAsk,
}) => showModalBottomSheet<void>(
  context: context,
  isScrollControlled: true,
  showDragHandle: true,
  backgroundColor: LashwanaBrand.panel(context),
  builder:
      (sheet) => DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.75,
        minChildSize: 0.4,
        maxChildSize: 0.95,
        builder:
            (_, scroll) => LashwanaHelp(
              scroll: scroll,
              onAsk:
                  onAsk == null
                      ? null
                      : (text) {
                        Navigator.of(sheet).pop();
                        onAsk(text);
                      },
            ),
      ),
);

class LashwanaHelp extends StatelessWidget {
  const LashwanaHelp({super.key, this.scroll, this.onAsk});

  final ScrollController? scroll;
  final ValueChanged<String>? onAsk;

  static const sections = <_Section>[
    _Section(
      icon: Icons.document_scanner_outlined,
      title: 'Read a document',
      body:
          'Tap the paperclip, then scan with the camera or upload a PDF, '
          'photo or screenshot: an old policy, an RC, a renewal notice or '
          "another insurer's quote. LashwanaAI says what it is and what to do "
          'next.',
      examples: [
        'When does this policy expire?',
        'Renew this policy',
        'Explain what this policy covers',
      ],
    ),
    _Section(
      icon: Icons.calculate_outlined,
      title: 'Calculate a premium',
      body:
          'Ask for any product. LashwanaAI opens the same calculator as the '
          'app, fills in what you already said, and can save the result as a '
          'quote.',
      examples: [
        'Calculate premium',
        'Private car premium, 1200 cc petrol, IDV 6 lakh',
        'Two wheeler premium for a 150 cc bike',
        'Health insurance for a family of four',
      ],
    ),
    _Section(
      icon: Icons.lightbulb_outline,
      title: 'Ask about insurance',
      body:
          'Covers, add-ons, claims and rules, answered from the InsureFlowAI '
          'knowledge hub.',
      examples: [
        'What does Zero Dep cover?',
        'How does NCB work when I change insurer?',
        'What is the difference between OD and TP?',
      ],
    ),
  ];

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return ListView(
      controller: scroll,
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 28),
      children: [
        Row(
          children: [
            const LashwanaMark(size: 36),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                'How to use LashwanaAI',
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                  color: colors.textMain,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Text(
          'Type a question, tap one of the examples below, or attach a '
          'document.',
          style: TextStyle(fontSize: 13, color: colors.textMuted, height: 1.4),
        ),
        for (final s in sections) ...[
          const SizedBox(height: 20),
          _SectionView(section: s, onAsk: onAsk),
        ],
        const SizedBox(height: 20),
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: LashwanaBrand.inset(context),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: colors.border),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(
                Icons.verified_user_outlined,
                size: 18,
                color: colors.textSecondary,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  "Your client's privacy: documents are read on this phone. "
                  'Names, addresses, phone numbers, emails, PAN and Aadhaar '
                  'are taken out before anything is sent. The chat is not '
                  'stored; closing it deletes it.',
                  style: TextStyle(
                    fontSize: 12,
                    height: 1.45,
                    color: colors.textSecondary,
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _Section {
  const _Section({
    required this.icon,
    required this.title,
    required this.body,
    required this.examples,
  });

  final IconData icon;
  final String title;
  final String body;
  final List<String> examples;
}

class _SectionView extends StatelessWidget {
  const _SectionView({required this.section, this.onAsk});

  final _Section section;
  final ValueChanged<String>? onAsk;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Container(
              width: 32,
              height: 32,
              decoration: BoxDecoration(
                color: LashwanaBrand.soft(context),
                borderRadius: BorderRadius.circular(9),
              ),
              child: Icon(
                section.icon,
                size: 18,
                color: LashwanaBrand.softInk(context),
              ),
            ),
            const SizedBox(width: 10),
            Text(
              section.title,
              style: TextStyle(
                fontSize: 14.5,
                fontWeight: FontWeight.w700,
                color: colors.textMain,
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Text(
          section.body,
          style: TextStyle(
            fontSize: 12.8,
            height: 1.45,
            color: colors.textSecondary,
          ),
        ),
        const SizedBox(height: 10),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final e in section.examples)
              ActionChip(
                label: Text('“$e”'),
                onPressed: onAsk == null ? null : () => onAsk!(e),
                labelStyle: TextStyle(
                  fontSize: 12,
                  color: LashwanaBrand.softInk(context),
                ),
                backgroundColor: LashwanaBrand.soft(context),
                side: BorderSide(color: LashwanaBrand.softBorder(context)),
                shape: const StadiumBorder(),
              ),
          ],
        ),
      ],
    );
  }
}
